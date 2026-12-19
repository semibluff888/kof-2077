extends RefCounted
## Own the session from hand-off to teardown. Rendering a result stops model
## ticks, but leaves the session polling until both peers leave this match.
const Session = preload("res://scripts/net/online_session.gd")
const Flow = preload("res://scripts/net/online_flow.gd")
const Ranked = preload("res://scripts/net/ranked_client.gd")
const EventLog = preload("res://scripts/net/event_log.gd")

var session: Session
var flow: Flow
var ranked := Ranked.new()
var last_moved_ms := 0.0
var _events: EventLog
var _physics_steps := 0
## -1 outside a match, 0 for the queue (registered before selection), or
## the room's match_id. Never report a later fight against an earlier ticket.
var _entered_match := -1
var _app: Node

func _init(owner: Node) -> void:
	_app = owner

func begin(next: Session) -> void:
	leave()
	session = next
	session.name = "Online"
	_app.add_child(session)
	flow = Flow.new(_app, session)
	# A queued callback can outlive the socket it came from.
	var source := session.get_instance_id()
	session.message.connect(_message.bind(source), CONNECT_DEFERRED)
	session.joined.connect(_joined.bind(source), CONNECT_DEFERRED)
	session.lost.connect(_closed.bind(source), CONNECT_DEFERRED)
	session.refused.connect(_closed.bind(source), CONNECT_DEFERRED)
	session.desynced.connect(_desynced.bind(source), CONNECT_DEFERRED)

func _current(source: int) -> bool:
	return is_instance_valid(session) and session.get_instance_id() == source

func _message(data: Dictionary, source: int) -> void:
	if _current(source):
		_app._on_online_message(data)

func _joined(source: int) -> void:
	if _current(source):
		_app._on_online_joined()

func _closed(reason: String, source: int) -> void:
	if not _current(source):
		return
	cancel(Ranked.LOST_PEER if reason in ["left", "timeout"] else Ranked.DESYNC)
	_app._on_online_closed(reason)

func _desynced(frame: int, source: int) -> void:
	if _current(source):
		cancel(Ranked.DESYNC)
		_app._on_online_desync(frame)

## Re-selecting a team stays in this game, even if the server has already
## voided its ticket. An agreed rematch enters once, at the order screen.
## A custom room's match is entered only as its `fight` starts: until then
## either player goes back to the room page at no cost.
func enter_ranked(fight := false) -> void:
	if session == null or fight != (session.kind == "room"):
		return
	var match_number := session.match_id if fight else 0
	if _entered_match == match_number:
		return
	if _entered_match >= 0:
		cancel(Ranked.DESYNC)
	ranked.bind(_app.profile, _app.relay_server())
	ranked.enter(session)
	_entered_match = match_number

func finish(winner: int) -> void:
	if _entered_match < 0:
		return
	var same_match := session.kind == "random" or _entered_match == session.match_id
	_entered_match = -1
	if same_match and session.rollback != null and session.rollback.confirmed_phase() == "match_end" \
			and session.desync_frame < 0 and winner in [0, 1]:
		ranked.finish(_app.player_id(winner))
	else:
		ranked.leave(Ranked.DESYNC)

func cancel(reason: int) -> void:
	_entered_match = -1
	ranked.leave(reason)

func ready_match(model: RefCounted, config: Dictionary) -> void:
	last_moved_ms = session.now()
	_events = EventLog.new()
	if _physics_steps == 0:
		_physics_steps = Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = _app.ONLINE_PHYSICS_STEPS
	session.ready_match(model, config)

func battle_tick(command: Dictionary) -> Dictionary:
	var shown := _events.process(session.battle_tick(command))
	if not shown.frames.is_empty():
		last_moved_ms = session.now()
	return shown

func end_match() -> void:
	if session != null:
		# An older peer can switch screens before this end reaches its result.
		if session.kind == "room" and _entered_match >= 0:
			cancel(Ranked.DESYNC)
		session.end_match()
	_release_battle()

func _release_battle() -> void:
	_events = null
	if _physics_steps > 0:
		Engine.max_physics_steps_per_frame = _physics_steps
		_physics_steps = 0

func leave() -> void:
	if session == null:
		return
	if _entered_match >= 0:
		cancel(Ranked.DESYNC)
	session.leave()
	session.queue_free()
	session = null
	flow = null
	_release_battle()

func shutdown() -> void:
	_release_battle()
	ranked.close()
