extends RefCounted
## One joined session, across the pre-fight screens of either online mode.
## A marker on the same reliable channel as the picks is an ordered fence:
## receipt proves that every preceding operation has arrived, even if it
## crossed the outage. Pings by themselves cannot release either player.
var room: Node
var previous_match := 0
var round_id := 0
var since := -1.0
var pending: Array[Dictionary] = []
var _first := -1
var _waiting_since := -1.0
var _ready_seq := -1
var _peer_ready := false
var _path_since := -1.0
var _pong_at := -1.0

func _init(session: Node) -> void:
	room = session

func frozen() -> bool:
	return since >= 0.0

func _begin(time: float) -> void:
	round_id += 1
	if not frozen():
		since = time
	_ready_seq = -1
	_peer_ready = false
	path_changed()
	room.begin_room_recovery(time)
	room.send_message({"t": "room_sync", "round": round_id, "previous": previous_match})

func receive(data: Dictionary) -> void:
	if not room.preparing() or room.room_recovery != self or not data.get("round") is int or data.get("previous") != previous_match:
		return
	# If the last acknowledgement was lost, a new ordered marker can
	# arrive while we still wait. Keep the backlog and original deadline.
	if data.t == "room_sync" and data.round == round_id + 1 and (not frozen() or _peer_ready):
		_begin(room.now())
	if not frozen() or data.round != round_id:
		return
	if data.t == "room_sync" and _ready_seq < 0:
		_ready_seq = room.channel.next_seq
		room.send_message({"t": "room_ready", "round": round_id, "previous": previous_match})
	elif data.t == "room_ready" and _ready_seq >= 0:
		_peer_ready = true

func path_changed() -> void:
	_path_since = floorf(room.now())
	_pong_at = -1.0

func pong(sent: float) -> void:
	if frozen() and sent >= _path_since:
		_pong_at = room.now()

func reset() -> void:
	since = -1.0
	_first = -1
	_waiting_since = -1.0
	pending.clear()

func tick(time: float) -> void:
	# A stream of PINGs can hide a one-way outage or lost DATA. Track
	# progress on the oldest outstanding message, independent of retries.
	var outgoing: Dictionary = room.channel.outgoing
	var first: int = -1 if outgoing.is_empty() else outgoing.keys()[0]
	if first != _first:
		_first = first
		_waiting_since = time
	if not frozen():
		if room.quiet_ms() > room.RECOVER_MS or (_first >= 0 and time - _waiting_since > room.RECOVER_MS):
			_begin(time)
		return
	if time - since > room.BATTLE_LOST_MS:
		room._lose("timeout")
		return
	if _peer_ready and _pong_at >= 0.0 and not outgoing.has(_ready_seq) and time - _pong_at <= room.RECOVER_MS:
		var backlog := pending
		pending = []
		reset()
		room.finish_room_recovery(backlog)
