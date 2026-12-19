extends Node

signal invited(opponent_id: int, opponent_name: String, seconds: int)
signal requeued(reason: String)
signal stopped(reason: String)
signal matched

const UdpLink = preload("res://scripts/net/udp_link.gd")
const RelayClient = preload("res://scripts/net/relay_client.gd")
## How long the queue waits for the player's number before it gives up ("server").
const IDENTITY_WAIT_MS := 10000.0
## How many times a number the server does not know is brought in line before matching stops.
const AUTH_RETRIES := 2

## "idle", "queueing" (waiting for a match, or for the player's number), "invited", "matched"
## (until main takes the socket and the relay client).
var state := "idle"
var failure_stage := ""
var link: RefCounted = null
var relay: RelayClient = null
var server := ""
var since_ms := 0.0
var clock: Callable = func() -> float: return float(Time.get_ticks_msec())
## The player (profile.gd) the queue asks as, whether its number is ready (main: no sign-up runs),
## what to call when the server does not know it, and whether every step goes to the log.
var identity: RefCounted = null
var identity_ready: Callable = func() -> bool: return identity != null and int(identity.id) > 0
var on_bad_auth := Callable()
var verbose := false
## This game's round trip to the relay server as timed elsewhere (ms, -1 not known): the queue's own
## relay client starts from it, so its first QUEUE already says how far this game is.
var rtt_hint := -1.0
## The invitation last told, when the queue started waiting for the number, the numbers refused.
var _invite := 0
var _waiting_ms := 0.0
var _retries := 0

func _init() -> void:
	name = "Matchmaker"
	# Matching goes on behind the pause menu and every page.
	process_mode = Node.PROCESS_MODE_ALWAYS

func now() -> float:
	return float(clock.call())

## Whether this game is matching (waiting, or invited).
func queued() -> bool:
	return state in ["queueing", "invited"]

## Milliseconds since matching started (0 when it is not).
func elapsed_ms() -> float:
	return maxf(0.0, now() - since_ms) if queued() else 0.0

## Starts matching through `address` ("host:port"); false, nothing changed, without a server or a
## socket, or while matching already.
func start(address: String) -> bool:
	if state != "idle" or address.is_empty():
		return false
	var socket := UdpLink.new()
	if socket.open() < 0:
		return false
	link = socket
	server = address
	failure_stage = ""
	since_ms = now()
	_retries = 0
	state = "queueing"
	_note("matching on port %d" % link.local_port())
	_fresh_relay()
	return true

func _fresh_relay() -> void:
	var known := relay.server_rtt_ms if relay != null and relay.server_rtt_ms >= 0.0 else rtt_hint
	relay = RelayClient.new(link, server)
	relay.server_rtt_ms = known
	relay.identity = identity
	relay.on_bad_auth = on_bad_auth
	if verbose:
		relay.on_note = _note
	_invite = 0
	_waiting_ms = now()

## Stops matching: the server hears at once (sent three times) and the socket closes. No signal.
func stop() -> void:
	if not queued():
		return
	_note("stopped matching")
	_close()

## The player accepted the invitation.
func accept() -> void:
	if state == "invited":
		relay.accept_match(now())

## The player declined the invitation, or let its time run out ("timeout"): out of the queue. No
## signal.
func decline(why: String = "declined") -> void:
	if state != "invited":
		return
	relay.decline_match(why)
	_note("out of the queue (%s)" % why)
	_close()

## Whether the player has accepted the invitation on the table.
func accepted() -> bool:
	return state == "invited" and relay.accepted

## About how far the invited match's two games are from each other (ms): this game's round trip to
## the server plus the other player's, as the room list adds a host's (main.room_rtt()); -1 while
## either is not known (a server or a game from before the round trips came into the queue).
func estimate_ms() -> float:
	if state != "invited" or relay == null or relay.opponent_rtt_ms <= 0 or relay.server_rtt_ms < 0.0:
		return -1.0
	return relay.server_rtt_ms + relay.opponent_rtt_ms

## The match made: main takes the socket and the relay client ([link, relay]); the matchmaker is
## idle again.
func take() -> Array:
	var handed: Array = [link, relay]
	link = null
	relay = null
	state = "idle"
	_invite = 0
	return handed

func _physics_process(_delta: float) -> void:
	if queued():
		poll()

func poll() -> void:
	var time := now()
	link.poll()
	if relay.role.is_empty():
		# The queue takes players only: it waits for the player's number.
		link.take_strangers()
		link.take_relayed()
		if identity_ready.call():
			relay.queue(time)
		elif time - _waiting_ms > IDENTITY_WAIT_MS:
			_end("server")
		return
	relay.tick(time, link.take_relayed())
	if relay.matched:
		# The other player's first probes may be among the strangers already: the session reads them.
		state = "matched"
		_note("matched")
		matched.emit()
		return
	# Nobody but the server has anything to say to a game in the queue.
	link.take_strangers()
	match relay.phase:
		"invited":
			if relay.invite != _invite:
				_invite = relay.invite
				state = "invited"
				invited.emit(relay.opponent_id, relay.opponent_name, relay.invite_seconds)
		"queueing":
			if state == "invited":
				state = "queueing"
				requeued.emit(relay.off_reason)
		"off":
			_end(relay.error)
		"failed":
			if relay.error == "bad_auth" and _retries < AUTH_RETRIES:
				# main brings the profile in line (on_bad_auth); the queue asks again once it is.
				_retries += 1
				_fresh_relay()
			else:
				_end(relay.error)

func _end(why: String) -> void:
	if why == "server":
		failure_stage = relay.queue_failure_stage()
		_note("connection failed at " + failure_stage)
	_note("matching ended (%s)" % why)
	_close()
	stopped.emit(why)

func _close() -> void:
	if relay != null:
		relay.leave()
	if link != null:
		link.close()
	relay = null
	link = null
	state = "idle"
	_invite = 0

## The game closing: a game in the queue leaves it (QUEUE_LEAVE), so nobody is matched with it.
func _exit_tree() -> void:
	stop()

func _note(text: String) -> void:
	if verbose:
		print("ONLINE: matching +%d ms %s" % [roundi(now() - since_ms), text])
