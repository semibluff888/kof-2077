extends RefCounted

## What the room page says when the peer took both machines back to it, by why ("back" from a
## menu, "quit" out of a match, "desync" when the two matches parted).
const ROOM_NOTICES := {"back": "对手返回了房间", "quit": "对手离开了对战", "desync": "双方对局不一致，已中止"}

var app: Node
var session: Node
## Select screen: how many actions of ours went out, how many of the peer's were applied.
var sent: int = 0
var seen: int = 0
## Result screen: who wants 再来一场, by slot.
var votes: Array[bool] = [false, false]
## One side can reach the result while the other still needs the final inputs.
var pending_return := ""
var _peer_result := false
## Host, order screen: the reveal went out.
var revealed: bool = false
var _quit_requested := false

func _init(owner: Node, online: Node) -> void:
	app = owner
	session = online
	session.offers_result_sync = session.kind == "room"

func host() -> bool:
	return session.is_host()

func local() -> int:
	return session.local_slot

func remote() -> int:
	return 1 - session.local_slot

## A new screen: nothing of the last one counts any more.
func fresh() -> void:
	sent = 0
	seen = 0
	votes.assign([false, false])
	pending_return = ""
	_peer_result = false
	revealed = false
	_quit_requested = false

## Host: a screen change, told to the guest with a new flow number.
func _commit(data: Dictionary) -> void:
	session.flow += 1
	data.flow = session.flow
	session.send_message(data)
	fresh()

## A message about the current screen.
func _send(data: Dictionary) -> void:
	data.flow = session.flow
	session.send_message(data)

## Guest: asks the host for a screen change.
func _ask(to: String, why: String = "") -> void:
	_send({"t": "request", "to": to, "why": why})

# --- Screen changes (main's flow functions call these online) --------------------------------

## This endpoint has reported its result and can release the battle. The reliable
## channel orders this notification before any subsequent request by the guest.
func result_ready() -> void:
	if session.result_sync:
		_send({"t": "result_ready", "match": session.match_id})

func _wait_for_result(to: String) -> bool:
	if app.screen != "result" or not session.result_sync or _peer_result:
		return false
	if pending_return.is_empty():
		pending_return = to
		app.gui.refresh_votes()
	return true

## Both to the select screen (the room's 开始对战, the result's 返回选人): the host goes and takes the
## guest along; the guest asks.
func go_select() -> void:
	if _wait_for_result("select"):
		return
	if not host():
		_ask("select")
		return
	_commit({"t": "to_select", "chars": app.characters.duplicate()})
	app.open_setup()

## Both to the room page: the host goes and takes the guest along; the guest asks.
func go_room(why: String) -> void:
	if why == "back" and _wait_for_result("room"):
		return
	if host():
		_to_room(why, local())
	else:
		# One ordered message already retries until the host responds.
		if why == "quit":
			if _quit_requested:
				return
			_quit_requested = true
		_ask("room", why)

func _to_room(why: String, by: int) -> void:
	_commit({"t": "to_room", "why": why, "by": by})
	_open_room(why, by)

func _open_room(why: String, by: int) -> void:
	var text: String = ROOM_NOTICES.get(why, "") if by != local() or why == "desync" else ""
	app.open_room(text, why == "desync", why == "quit" and by != local())

## Host: the order screen (team format). A random stage not kept (a rematch keeps it) is rolled
## here, and the guest plays the same roll.
func go_order(keep_stage: bool) -> void:
	var roll: bool = app.rule("stage_pick") == "random" and not keep_stage
	var from: String = app.stage_id
	var stage := from
	if roll:
		var ids: Array = app.catalog.stages.keys()
		stage = ids[app.selection.rng.randi_range(0, ids.size() - 1)]
	_commit({"t": "advance", "to": "order", "teams": app.teams.duplicate(true), "chars": app.characters.duplicate(),
		"stage": stage, "roll": roll, "from": from})
	app.open_order(roll, from, stage)

## Host: the match, with the line-ups as they stand (match_config is its word to the guest).
func go_match(curtained: bool) -> void:
	var line_ups: Array = [app.teams[0].duplicate(), app.teams[1].duplicate()] if app.team_match() \
		else [[app.characters[0]], [app.characters[1]]]
	app.host_online_match(line_ups, app.stage_id, curtained)

## 再来一场 on the result screen: a vote; the host starts the next match once both have voted.
func vote() -> void:
	if votes[local()] or not pending_return.is_empty():
		return
	votes[local()] = true
	_send({"t": "rematch_vote"})
	_votes_changed()

func _votes_changed() -> void:
	if app.screen == "result" and app.gui.has_method("refresh_votes"):
		app.gui.refresh_votes()
	if host() and votes[0] and votes[1]:
		if app.team_match():
			# A team match orders its line-ups again (the same stage, each side from the order it
			# just fought in), as offline.
			go_order(true)
		else:
			app.host_online_match(session.config.teams, session.config.stage)

# --- On a screen ----------------------------------------------------------------------------

## Our side's action on the select screen ({"op": "point" | "lock" | "cancel", "cell", "id"}).
func sel(action: Dictionary) -> void:
	sent += 1
	action.t = "sel"
	action.n = sent
	_send(action)

## Host: the matchup locks in (both sides ready, as the host has them): the guest holds on it too
## if it has done nothing since (`seen`). With a random stage one on one, the roll goes along.
func lockin(lead: float, roll: bool, from: String) -> void:
	_send({"t": "lockin", "seen": seen, "lead": lead, "teams": app.teams.duplicate(true), "chars": app.characters.duplicate(),
		"roll": roll, "from": from, "stage": app.stage_id})

## Our side's action on the order screen ("place" `id`, "back" to `id` or the last, "all").
func ord(op: String, id: String = "") -> void:
	_send({"t": "ord", "op": op, "id": id})

## Host: the reveal, with both orders.
func reveal(orders: Array) -> void:
	revealed = true
	_send({"t": "order_reveal", "orders": orders.duplicate(true)})

# --- From the peer ---------------------------------------------------------------------------

## A message from the peer about the screens: applied, or dropped when it was made on another
## screen. False if it is no such message.
func receive(data: Dictionary) -> bool:
	var type := str(data.get("t", ""))
	if type in ["to_select", "to_room", "advance"]:
		if not host() and data.get("flow") is int and int(data.flow) > session.flow:
			session.flow = int(data.flow)
			fresh()
			_follow(type, data)
		return true
	if not type in ["sel", "lockin", "ord", "order_reveal", "result_ready", "rematch_vote", "request"]:
		return false
	if not data.get("flow") is int or int(data.flow) != session.flow:
		return true
	match type:
		"result_ready":
			if session.result_sync and data.get("match") == session.match_id and app.screen in ["battle", "result"]:
				_peer_result = true
				var to := pending_return
				pending_return = ""
				if to == "select":
					go_select()
				elif to == "room":
					go_room("back")
		"sel":
			if app.screen == "setup" and data.get("n") is int and int(data.n) == seen + 1:
				seen += 1
				app.selection.apply_peer(data)
		"lockin":
			# Taken only if the host had seen everything we did; otherwise our later action (a
			# take-back) reaches the host, which drops this lock-in too.
			if not host() and app.screen == "setup" and data.get("seen") is int and int(data.seen) == sent:
				app.selection.lockin_from_host(data)
		"ord":
			if app.screen == "order":
				app.selection.order_from_peer(str(data.get("op", "")), str(data.get("id", "")))
		"order_reveal":
			if not host() and app.screen == "order" and data.get("orders") is Array and app.selection.order.reveal_with(data.orders):
				app.sound.ui("ui.lock")
		"rematch_vote":
			if not votes[remote()]:
				votes[remote()] = true
				_votes_changed()
		"request":
			if host():
				_grant(str(data.get("to", "")), str(data.get("why", "")))
	return true

## Guest: the host's screen change.
func _follow(type: String, data: Dictionary) -> void:
	match type:
		"to_select":
			var chars := _ids(data.get("chars"), 2, 2, false)
			if not chars.is_empty():
				app.characters.assign(chars)
			app.open_setup()
		"to_room":
			_open_room(str(data.get("why", "")), int(data.get("by", -1)) if data.get("by") is int else -1)
		"advance":
			var to := str(data.get("to", ""))
			var chars := _ids(data.get("chars"), 2, 2, false)
			var teams: Variant = data.get("teams")
			if chars.is_empty() or not _stage(data.get("stage")) or not teams is Array or teams.size() != 2:
				return
			var line_ups: Array = []
			for team: Variant in teams:
				var ids := _ids(team, 0, app.TEAM_SIZE)
				if ids.is_empty() and not (team is Array and team.is_empty()):
					return
				line_ups.append(ids)
			app.characters.assign(chars)
			for slot in range(2):
				app.teams[slot].assign(line_ups[slot])
			if to == "order" and app.team_match():
				var from: String = data.from if _stage(data.get("from")) else data.stage
				app.open_order(data.get("roll") == true, from, data.stage)

## Host: the guest asked for a screen change.
func _grant(to: String, why: String) -> void:
	# A normal return must never discard a still-running match. Quits and
	# desyncs must still be able to interrupt it.
	if session.result_sync and app.screen == "battle" and not (to == "room" and why in ["quit", "desync"]):
		return
	if to == "room":
		_to_room(why if why in ROOM_NOTICES else "back", remote())
	elif to == "select" and app.screen in ["result", "battle"]:
		go_select()

# --- Checks on what the peer sent --------------------------------------------------------------

## `value` as a list of `least`..`most` characters of this game (each once when `unique`: a line-up;
## the two fighters of a match may be the same one), else [].
func _ids(value: Variant, least: int, most: int, unique: bool = true) -> Array:
	if not value is Array or value.size() < least or value.size() > most:
		return []
	var ids: Array = []
	for id: Variant in value:
		if not id is String or not app.catalog.characters.has(id) or (unique and id in ids):
			return []
		ids.append(id)
	return ids

func _stage(value: Variant) -> bool:
	return value is String and app.catalog.stages.has(value)
