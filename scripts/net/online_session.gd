extends Node

signal joined
signal refused(reason: String)
signal message(data: Dictionary)
signal lost(reason: String)
signal desynced(frame: int)

const Protocol = preload("res://scripts/net/protocol.gd")
const Codec = preload("res://scripts/net/input_codec.gd")
const Channel = preload("res://scripts/net/reliable_channel.gd")
const Session = preload("res://scripts/net/rollback_session.gd")
const Trace = preload("res://scripts/net/match_trace.gd")
const DirectReturn = preload("res://scripts/net/direct_return.gd")
const DirectRecovery = preload("res://scripts/net/direct_recovery.gd")
const RoomRecovery = preload("res://scripts/net/room_recovery.gd")
const Fingerprint = preload("res://scripts/net/fingerprint.gd")
const RoomName = preload("res://scripts/net/room_name.gd")
const Combat = preload("res://scripts/combat.gd")
const Relay = preload("res://scripts/net/relay_client.gd")
const RelayPackets = preload("res://scripts/net/relay_protocol.gd")
const Address = preload("res://scripts/net/address.gd")
const Profile = preload("res://scripts/profile.gd")
const HELLO_EVERY_MS := 300.0
const JOIN_TIMEOUT_MS := 10000.0
const ADDRESS_TIMEOUT_MS := 5000.0
## A guest's hello unanswered this long on the way the probes found goes through the relay instead.
const DIRECT_WAIT_MS := 2500.0
const PING_EVERY_MS := 500.0
const UNSTABLE_MS := 3000.0
const LOST_MS := 10000.0
const BATTLE_LOST_MS := 20000.0
const RECOVER_MS := 1500.0
const RETRY_PATH_MS := 350.0
const COPY_EVERY_MS := 50.0
## Leave space for ordinary INPUT and DATA retries on a rate-limited relay.
const COPY_BYTES_PER_MS := 4.0
const COPY_TAIL_MS := 2000.0
const PROOF_MS := 180.0
const PROOF_GAP_MS := 220.0
## Allow several challenges on the current socket before trying a fresh
## relay port, even if room keepalives are still coming back.
const RETRY_PORT_MS := 4000.0
const BACKUP_KEEP_MS := 10000.0
const TICK_MS := 1000.0 / 60.0
## The most frames of input delay a room plays with (输入延迟's last choice; 自动 picks at most
## this too).
const MAX_DELAY := 4
const LOG_DIR := "user://netlog"
const RANDOM_RULES := {"match_format": "team", "stage_pick": "random", "online_delay": -1}
const MATCH_CONNECT_MS := 10000.0

var role := ""
## "room" (a room a host opened, joined by its address, its code or the list) or "random" (a random
## match's, adopt_match()).
var kind := "room"
## A random match: the other player's number (only its hello is let in), and when the two give up
## if they have not met (-1: no limit).
var match_peer := 0
var connect_by_ms := -1.0
var link: RefCounted
## "idle", "listening" (host, nobody yet), "locating" (a guest joining by code, finding the way
## to the host), "joining" (guest, saying hello), "joined", "closed".
var state := "idle"
## Room codes (relay_client.gd): the host's registration or the guest's way to the host; null when
## the room has no relay server.
var relay: Relay = null
## Guest: the way its hello takes, 0 the first and one more each time it turns to the relay, and
## when it took it. Host: the way its guest's hello came, so the guest's hello on a newer way moves
## the room there and one on an older way changes nothing.
var via := 0
var via_ms := 0.0
var token := 0
var nonce := 0
var clock: Callable = func() -> float: return float(Time.get_ticks_msec())
var channel := Channel.new()
var rtt_ms := -1.0
var last_heard_ms := 0.0
var last_ping_ms := -1.0e12
var _last_pong_ms := -1.0e12
var last_hello_ms := -1.0e12
var started_ms := 0.0
var version := Fingerprint.version()
var fingerprint := ""
var peer_version := ""
var local_slot := 0
## Who plays on each side: this machine's player (set before host() or join()) and the other.
var local_id := 0
var local_name := ""
var local_avatar := 0
var peer_id := 0
var peer_name := ""
var peer_avatar := ""
## The room's name ("": it has none of its own, room_name.gd): the host's, sent in the welcome.
var room_name := ""
## The host's room rules (valid_rules), sent in the welcome and again as they change. Their
## online_delay (-1 自动) sets the input delay of both sides (chosen_delay).
var rules := {}
var flow := 0
## The match: its id, its rollback session once set up, whether frame 0 has started.
var match_id := 0
var rollback: Session = null
var config := {}
var playing := false
var go_at_ms := -1.0
## Whether battle_tick() sent our inputs since the last poll().
var _ticked := false
var loaded: Array[bool] = [false, false]
var close_reason := ""
var desync_frame := -1
## Where the last desync report was written.
var log_path := ""
var log_dir := LOG_DIR
var trace_enabled := bool(ProjectSettings.get_setting("application/config/net_diagnostics", false)) or OS.get_cmdline_user_args().has("--net-trace")
var trace: Trace
var rng := RandomNumberGenerator.new()
var verbose := false
var _born_ms := 0.0
var _quiet_noted := false
var can_recover := false
var room_recovery: RoomRecovery
var room_paired := false
## Only peers with an OnlineFlow can confirm the result screen. Standalone
## sessions (e.g. the simulated opponent) and earlier clients do not offer it.
var offers_result_sync := false
var result_sync := false
var syncing := false
var _stalled_ms := -1.0
var _sync_since := -1.0
var _initial_port_changes := 0
var _retry_port_at := 0.0
var _probe_count := 0
var _verified_count := 0
var _sync_round := 0
var _boundary := -1
var _ours := PackedByteArray()
var _theirs := PackedByteArray()
var _challenge := PackedByteArray()
var _last_probe := -1.0e12
var _backup_ms := -1.0e12
var _switched := false
var can_return := false
var direct_return: DirectReturn
var recovery_v2 := false
var confirm_inputs := false
var can_rescue := false
var rescue: DirectRecovery
var _proof_sent := 0
var _proof_seen := 0
var _proof_echoed := 0
var _proof_first := -1.0
var _proof_last := -1.0
var _proof_port := -1
var _relay_echo := PackedByteArray()
var _next_copy := -1.0
var _copy_until := -1.0
var _sync_stats := {}
var _turned_away := ""

func _init() -> void:
	rng.randomize()

func now() -> float:
	return float(clock.call())

func note(text: String) -> void:
	if verbose:
		print("ONLINE: +%d ms %s" % [roundi(now() - _born_ms), text])

## The first lines of a room's log: who this machine is in it and how it is connected.
func _note_start(what: String) -> void:
	_born_ms = now()
	if not verbose:
		return
	var port: int = link.local_port() if link != null and link.has_method("local_port") else 0
	note("%s, version %s, port %d" % [what, version, port])
	note("adapters: %s" % Address.adapters_text())
	if relay != null:
		relay.on_note = note

## Hosts a room on this link; with a relay client the room also gets a code from its server.
func host(with_link: RefCounted, relay_client: Relay = null) -> void:
	role = "host"
	local_slot = 0
	link = with_link
	state = "listening"
	fingerprint = Fingerprint.compute()
	started_ms = now()
	relay = relay_client
	_note_start("host" if relay == null else "host with room codes")
	if relay != null:
		relay.register(started_ms)

## Joins a host; `address` and `port` only for a UDP link, the address a name or an IP address
## in any notation (a name is looked up here, blocking). Only that address can answer. False,
## with the session closed for "address" (no signal), when it does not resolve.
func join(with_link: RefCounted, address: String = "", port: int = 0) -> bool:
	role = "guest"
	local_slot = 1
	link = with_link
	state = "joining"
	nonce = rng.randi() & 0x7FFFFFFF
	fingerprint = Fingerprint.compute()
	started_ms = now()
	_note_start("guest dialing %s" % (Address.masked(address, port) if not address.is_empty() else "its peer"))
	if not address.is_empty() and link.has_method("set_peer") and not link.set_peer(address, port):
		state = "closed"
		close_reason = "address"
		note("the address does not resolve")
		return false
	return true

## Joins the room with this code through the relay client's server: first the way to the host
## (state "locating"), then the hello on it.
func join_room(with_link: RefCounted, relay_client: Relay, room: int) -> void:
	role = "guest"
	local_slot = 1
	link = with_link
	state = "locating"
	nonce = rng.randi() & 0x7FFFFFFF
	fingerprint = Fingerprint.compute()
	started_ms = now()
	relay = relay_client
	_note_start("guest joining room")
	relay.join(room, started_ms)

func adopt_match(with_link: RefCounted, relay_client: Relay) -> void:
	kind = "random"
	link = with_link
	relay = relay_client
	rules = RANDOM_RULES.duplicate()
	match_peer = relay.opponent_id
	fingerprint = Fingerprint.compute()
	started_ms = now()
	connect_by_ms = started_ms + (Relay.QUEUE_TIMEOUT_MS if relay.can_migrate() else MATCH_CONNECT_MS)
	if relay.role == "host":
		role = "host"
		local_slot = 0
		state = "listening"
	else:
		role = "guest"
		local_slot = 1
		state = "locating"
		nonce = rng.randi() & 0x7FFFFFFF
	_note_start("%s of a random match" % role)

func is_host() -> bool:
	return role == "host"

## How a joined peer's packets come: "relay" through the relay server (中转), "direct" straight
## (直连); "" while nobody is in.
func path() -> String:
	if state != "joined":
		return ""
	if relay != null and "peer_host" in link and relay.is_server(link.peer_host, link.peer_port):
		return "relay"
	return "direct"

## How the other side's packets go, for the log: through the server, or straight to its address.
func _way() -> String:
	if link == null or not "peer_host" in link:
		return "on its link"
	if relay != null and relay.is_server(link.peer_host, link.peer_port):
		return "through the server"
	return "direct to %s" % Address.masked(link.peer_host, link.peer_port)

## Host: the guest has gone (left, or quiet too long); the room waits for the next one on the same
## socket, so the addresses given out still hold.
func reopen() -> void:
	if role != "host":
		return
	_stop_return("reopen")
	direct_return = null
	can_return = false
	recovery_v2 = false
	confirm_inputs = false
	can_rescue = false
	finish_trace("reopen")
	state = "listening"
	token = 0
	nonce = 0
	channel = Channel.new()
	rtt_ms = -1.0
	peer_version = ""
	peer_id = 0
	peer_name = ""
	peer_avatar = ""
	rollback = null
	config = {}
	playing = false
	go_at_ms = -1.0
	loaded.assign([false, false])
	close_reason = ""
	desync_frame = -1
	_ticked = false
	via = 0
	_quiet_noted = false
	can_recover = false
	room_recovery = null
	room_paired = false
	result_sync = false
	_switched = false
	_challenge.clear()
	_reset_sync()
	if link.has_method("clear_peer"):
		link.clear_peer()
	started_ms = now()
	note("the room waits for the next guest")

## Host: the room's rules changed; a guest in the room is told.
func set_rules(value: Dictionary) -> void:
	rules = value.duplicate(true)
	if state == "joined":
		send_message({"t": "rules", "rules": rules})

## Rules as the guest takes them: 对战形式, 场景选择 ("random" or the id of the stage the host set)
## and 输入延迟 (frames, -1 自动) with values this game can read, else {}. The stage itself is
## checked with the match (valid_config()).
static func valid_rules(value: Variant) -> Dictionary:
	if not value is Dictionary or value.size() != 3:
		return {}
	if not value.get("match_format") in ["team", "solo"]:
		return {}
	var stage: Variant = value.get("stage_pick")
	if not stage is String or stage.length() > 40 or not stage.is_valid_ascii_identifier():
		return {}
	var delay: Variant = value.get("online_delay")
	if not delay is int or delay < -1 or delay > MAX_DELAY:
		return {}
	return {"match_format": value.match_format, "stage_pick": stage, "online_delay": delay}

## Milliseconds since the peer was last heard from.
func quiet_ms() -> float:
	return now() - last_heard_ms if state == "joined" else 0.0

## Time in the current recovery, including the digest exchange. Unlike
## quiet_ms(), this clock does not restart when a single ping gets through.
func recovery_ms() -> float:
	if room_frozen():
		return maxf(0.0, now() - room_recovery.since)
	return maxf(0.0, now() - _sync_since) if syncing else 0.0

func preparing() -> bool:
	return room_recovery != null and not playing and state == "joined"

func room_frozen() -> bool:
	return preparing() and room_recovery.frozen()

## The host's previous guest may have played several matches. Use the
## session token and a disjoint round namespace before the first frame.
func route_match() -> int:
	return room_recovery.previous_match if preparing() else match_id

func route_round() -> int:
	return (0x80000000 | room_recovery.round_id) if preparing() else _sync_round

func unstable() -> bool:
	return quiet_ms() > UNSTABLE_MS

func _reset_sync() -> void:
	rescue = null
	syncing = false
	_copy_until = -1.0
	_relay_echo.clear()
	_sync_stats = {}
	_challenge.clear()
	_stalled_ms = -1.0
	_sync_since = -1.0
	_sync_round = 0
	_boundary = -1
	_ours.clear()
	_theirs.clear()

## Both sides keep the current channel (including unacknowledged controls),
## inputs and model. The next round can only start after the previous one.
func _begin_sync(time: float) -> void:
	_stop_return("recovery")
	_relay_echo.clear()
	_next_copy = -1.0
	_copy_until = -1.0
	_sync_stats = {"offer_seq": channel.next_seq, "copies_sent": 0, "copies_received": 0,
		"path_requests": 0, "path_replies": 0, "path_input_echoes": 0, "path_stale": 0, "relay_copies": 0,
		"data_received": 0, "resent_before": channel.resent, "received_before": channel.received,
		"input_proofs": 0, "proof_ms": 0, "proof_resets": 0}
	_proof_sent = 0
	_proof_seen = 0
	_proof_echoed = 0
	_proof_first = -1.0
	_proof_last = -1.0
	syncing = true
	_sync_since = time
	_retry_port_at = time + RETRY_PORT_MS
	_initial_port_changes = relay.port_changes if relay != null else 0
	_proof_port = _initial_port_changes
	_probe_count = 0
	_verified_count = 0
	_sync_round += 1
	_prepare_rescue()
	_boundary = -1
	_ours.clear()
	_theirs.clear()
	note("recovering match %d round %d on %s, frame %d confirmed %d ack %d" % [
		match_id, _sync_round, path(), rollback.frame, rollback.remote_confirmed, rollback.peer_acked])
	if trace != null:
		trace.recoveries.append({"round": _sync_round, "from": path(), "frame": rollback.frame,
			"confirmed": rollback.confirmed_frame(), "quiet_ms": roundi(quiet_ms()), "ack": rollback.peer_acked,
			"before": _path_diagnostics(time)})
	send_message({"t": "recover", "match": match_id, "round": _sync_round, "frame": rollback.frame})

func _prepare_rescue() -> void:
	if can_rescue and _paired():
		var previous := [[link.peer_host, link.peer_port]] if path() == "direct" else []
		if previous.is_empty() and direct_return != null:
			previous = direct_return.recovery_targets()
		if not previous.is_empty():
			rescue = DirectRecovery.new(self, previous)

func begin_room_recovery(time: float) -> void:
	_stop_return("room_recovery")
	_sync_stats = {}
	_sync_since = time
	_retry_port_at = time + RETRY_PORT_MS
	_challenge.clear()
	last_ping_ms = -1.0e12
	_prepare_rescue()
	note("recovering room on %s, flow %d, round %d" % [path(), flow, room_recovery.round_id])

func finish_room_recovery(backlog: Array[Dictionary]) -> void:
	note("room resumed on %s after %d ms, flow %d" % [path(), roundi(now() - _sync_since), flow])
	rescue = null
	_challenge.clear()
	_sync_stats = {}
	_sync_since = -1.0
	for data in backlog:
		_message(data)
	_maybe_go()

func _path_diagnostics(time: float) -> Dictionary:
	var info := relay.diagnostics(time) if relay != null else {}
	if "send_errors" in link:
		info.send_errors = link.send_errors
		info.last_send_error = link.last_send_error
	return info

func _record_recovery(outcome: String) -> void:
	if trace == null or trace.recoveries.is_empty():
		return
	var event: Dictionary = trace.recoveries.back()
	if not event.has("outcome"):
		_sync_stats.merge({"received_after": channel.received, "buffered_out_of_order": channel.early.size(),
			"next_expected": channel.received + 1, "oldest_pending": -1 if channel.idle() else channel.outgoing.keys()[0],
			"pending": channel.outgoing.size(), "resent_after": channel.resent,
			"offer_acked": not channel.outgoing.has(_sync_stats.offer_seq),
			"ready_acked": _sync_stats.has("ready_seq") and not channel.outgoing.has(_sync_stats.get("ready_seq", -1))})
		event.control = _sync_stats.duplicate()
		if rescue != null:
			note("direct recovery probes %d, replies %d, hints %d, copies %d, attempts %d, fallbacks %d" % [
				_sync_stats.direct_probes, _sync_stats.direct_replies, _sync_stats.direct_hints,
				_sync_stats.direct_copies, _sync_stats.direct_attempts, _sync_stats.direct_fallbacks])
		if relay != null:
			note("relay challenges sent %d, received %d, replies %d, INPUT echoes %d, stale %d, port changes %d" % [
				_probe_count, _sync_stats.path_requests, _sync_stats.path_replies, _sync_stats.path_input_echoes,
				_sync_stats.path_stale, relay.port_changes - _initial_port_changes])
		note("recovery %s, relay proof %s, offer %s, digest %s, next seq %d, pending %d" % [
			outcome, _sync_stats.get("relay_via", "-"), _sync_stats.get("offer_via", "-"),
			_sync_stats.get("ready_via", "-"), _sync_stats.next_expected, _sync_stats.pending])
		event.merge({"outcome": outcome, "to": path(), "boundary": _boundary, "duration_ms": roundi(now() - _sync_since),
			"after": _path_diagnostics(now()), "relay_challenges": _probe_count, "verified_path_packets": _verified_count})

func _sync_message(data: Dictionary, copied := false) -> void:
	if not can_recover or not playing or rollback == null or data.get("match") != match_id \
			or not data.get("round") is int or not data.get("frame") is int or data.frame < 0:
		return
	if data.t == "recover":
		if not syncing and data.round == _sync_round + 1:
			_begin_sync(now())
		if syncing and data.round == _sync_round and _boundary < 0:
			_boundary = mini(rollback.frame, data.frame)
			_retry_port_at = now() + RETRY_PORT_MS
			_sync_stats.offer_ms = roundi(recovery_ms())
			_sync_stats.offer_via = "input" if copied else "data"
	elif syncing and data.round == _sync_round and data.frame == _boundary \
			and data.get("digest") is PackedByteArray and data.digest.size() == 32:
		_theirs = data.digest
		_sync_stats.peer_ready_ms = roundi(recovery_ms())
		_sync_stats.ready_via = "input" if copied else "data"

func _recovery_tick(time: float) -> void:
	var quiet := time - last_heard_ms
	if preparing():
		room_recovery.tick(time)
		if state != "joined":
			return
		if room_frozen() and rescue != null:
			rescue.tick(time)
	var stalled := time - _stalled_ms if _stalled_ms >= 0.0 and _ticked else 0.0
	if not syncing and playing and rollback != null and _ticked and maxf(stalled, quiet) > RECOVER_MS:
		_begin_sync(time)
	if relay != null and not relay.token.is_empty() and path() == "direct" and (not preparing() or room_paired):
		# Loading can suspend both polling and pings. Let the first ping
		# after a hitch return before probing from the room or result screen.
		if not playing and time - last_ping_ms > PING_EVERY_MS * 2.0:
			_challenge.clear()
			_last_probe = time
		if syncing or room_frozen() or quiet > (RECOVER_MS if playing else UNSTABLE_MS):
			_probe_relay(time)
		elif not _challenge.is_empty() and time - _last_probe > RECOVER_MS:
			_challenge.clear()
		elif not is_host() and not relay.can_migrate() and time - _backup_ms >= BACKUP_KEEP_MS:
			# The host keeps its NAT mapping to the relay open with KEEPALIVE.
			# The guest's direct traffic would otherwise leave its mapping idle.
			_backup_ms = time
			link.send_to(Protocol.ping_packet(Protocol.PING, token, int(time)), relay.server_host, relay.server_port)
	if not syncing or rollback == null:
		return
	if time - _sync_since > BATTLE_LOST_MS:
		_lose("timeout")
		return
	if _search_direct(time):
		rescue.tick(time)
	if _boundary < 0 or rollback.rollback_from >= 0 or rollback.confirmed_frame() + 1 < _boundary:
		return
	if _ours.is_empty():
		_ours = rollback.recovery_digest(_boundary, config)
		if _ours.is_empty():
			_desync(_boundary)
			return
		_sync_stats.ready_ms = roundi(time - _sync_since)
		_sync_stats.ready_seq = channel.next_seq
		_next_copy = -1.0
		send_message({"t": "ready_again", "match": match_id, "round": _sync_round, "frame": _boundary, "digest": _ours})
	if _theirs.is_empty():
		return
	if _ours != _theirs:
		_desync(_boundary)
		return
	# At frame zero no command may have been sampled yet.
	if confirm_inputs and _boundary > 0:
		if not _sync_stats.has("digest_ms"):
			_sync_stats.digest_ms = roundi(time - _sync_since)
			_retry_port_at = time + RETRY_PORT_MS
			_next_copy = -1.0
			# Give a working direct path time to exchange input proofs.
			_challenge.clear()
			_last_probe = time
		if _proof_port != relay.port_changes or (_proof_last >= 0.0 and time - _proof_last > PROOF_GAP_MS):
			_reset_proof()
		if _sync_stats.input_proofs < 3 or _sync_stats.proof_ms < PROOF_MS:
			return
		note("verified %d bidirectional INPUTs over %d ms, resets %d" % [
			_sync_stats.input_proofs, _sync_stats.proof_ms, _sync_stats.proof_resets])
	note("recovered match %d at boundary %d after %d ms on %s" % [match_id, _boundary, roundi(time - _sync_since), path()])
	if path() == "direct" and _sync_stats.has("direct_ms"):
		if direct_return == null:
			direct_return = DirectReturn.new(self)
		direct_return.returned = true
	_record_recovery("resumed")
	rescue = null
	_copy_until = time + COPY_TAIL_MS
	_next_copy = -1.0
	_challenge.clear()
	syncing = false
	_stalled_ms = -1.0

## Each endpoint verifies a fresh challenge via the relay before accepting
## it as its peer. A later direct trial uses independent challenges.
func _send_path(kind: int, challenge: PackedByteArray) -> void:
	var packet := Protocol._header(kind, token)
	packet.append(local_slot)
	packet.append_array(challenge)
	packet.append_array(RelayPackets.mac_of(relay.token, packet))
	link.send_to(packet, relay.server_host, relay.server_port)

func _probe_relay(time: float) -> void:
	if time - _last_probe < RETRY_PATH_MS:
		return
	if _challenge.is_empty():
		_challenge = Crypto.new().generate_random_bytes(8)
		note("probing relay for an established direct session")
	_last_probe = time
	_probe_count += 1
	_send_path(Protocol.PATH_CHALLENGE, _challenge)

func _path_packet(packet: PackedByteArray, kind: int) -> void:
	var end := Protocol.HEADER + 1 + 8
	if relay.token.is_empty() or packet.size() != end + RelayPackets.MAC or packet[Protocol.HEADER] != 1 - local_slot:
		return
	if packet.slice(end) != RelayPackets.mac_of(relay.token, packet.slice(0, end)):
		return
	_verified_count += 1
	# Probes already in flight can arrive after both players resumed.
	# Off the battle screen a recent pong confirms both directions. A
	# peer's ping alone cannot prove that our replies are reaching it.
	if path() == "direct" and not syncing and not room_frozen():
		if (playing and quiet_ms() <= RECOVER_MS) or (not playing and now() - _last_pong_ms <= UNSTABLE_MS):
			return
	var challenge := packet.slice(Protocol.HEADER + 1, end)
	if kind == Protocol.PATH_CHALLENGE:
		if syncing:
			_sync_stats.path_requests += 1
		if recovery_v2 and syncing:
			_relay_echo = challenge
		_send_path(Protocol.PATH_REPLY, challenge)
		if path() == "direct":
			_probe_relay(now())
	elif challenge == _challenge and path() == "direct":
		_use_verified_relay(false)
	elif syncing:
		_sync_stats.path_stale += 1

func _use_verified_relay(copied: bool) -> bool:
	var address: String = link.peer_host
	var port: int = link.peer_port
	if not link.set_peer(relay.server_host, relay.server_port):
		return false
	_switched = true
	relay.fall_back()
	if rescue != null:
		rescue.fell_back(now())
	path_changed("relay", -1.0)
	_next_copy = -1.0
	if syncing:
		_sync_stats["path_input_echoes" if copied else "path_replies"] += 1
		_retry_port_at = now() + RETRY_PORT_MS
		if confirm_inputs:
			_reset_proof()
		_sync_stats.relay_ms = roundi(recovery_ms())
		_sync_stats.relay_via = "input" if copied else "reply"
	if can_return and ((playing and rollback != null) or preparing()):
		if direct_return == null:
			direct_return = DirectReturn.new(self)
		direct_return.fell_back(address, port)
	note("using relay after two-way probe" + (" (input echo)" if copied else ""))
	return true

func path_changed(route: String, sample: float) -> void:
	if room_frozen():
		room_recovery.path_changed()
		_retry_port_at = now() + RETRY_PORT_MS
	_challenge.clear()
	rtt_ms = sample
	last_ping_ms = -1.0e12
	_last_pong_ms = -1.0e12
	if sample >= 0.0:
		channel.set_rtt(sample)
	if trace != null:
		trace.switched(route)

func _stop_return(reason: String) -> void:
	if direct_return != null:
		direct_return.stop(reason)

func _supports_return() -> bool:
	return _paired() and relay.punch_ms > 0.0

func _paired() -> bool:
	return relay != null and relay.token.size() == RelayPackets.KEY and link.has_method("send_to")

func poll() -> void:
	if state in ["idle", "closed"]:
		return
	var previous_heard := last_heard_ms
	var previous_boundary := _boundary
	var track_source := direct_return != null or rescue != null
	var address: String = link.peer_host if track_source else ""
	var port: int = link.peer_port if track_source else 0
	for packet in link.poll():
		_packet(packet, address, port, port == 0 or (address == link.peer_host and port == link.peer_port))
	if syncing and relay != null and path() == "direct":
		var first_packet := previous_heard < _sync_since and last_heard_ms >= _sync_since
		if first_packet or (previous_boundary < 0 and _boundary >= 0):
			_challenge.clear()
			_last_probe = now()
	if link.has_method("take_strangers"):
		for stranger: Array in link.take_strangers():
			_packet(stranger[0], stranger[1], stranger[2], false)
	var time := now()
	if relay != null:
		if role == "host":
			relay.set_open(state == "listening")
		# A failed local port can take down both direct traffic and the
		# fallback probe. Restore the relay mapping before trying it again.
		relay.battle_stalled = (syncing and playing) or (room_frozen() and room_paired)
		# Signed pairs also keep the backup fresh before battle.
		# Never move sockets during a return trial.
		var maintain := (preparing() and room_paired) or (confirm_inputs and playing and rollback != null \
			and rollback.confirmed_phase() != "match_end")
		relay.maintain_pair = maintain and relay.can_migrate() and (direct_return == null or not direct_return.dual())
		# Keep KR liveness separate from the opponent's progress. A working
		# STATUS must not mask repeated one-way outages on the game path.
		relay.retry_battle_path = relay.battle_stalled and relay.can_migrate() and (time >= _retry_port_at \
			if relay.maintain_pair else time - _sync_since >= RETRY_PORT_MS and relay.port_changes == _initial_port_changes)
		var old_ports := relay.port_changes
		relay.tick(time, link.take_relayed() if link.has_method("take_relayed") else [])
		if relay.maintain_pair and old_ports != relay.port_changes:
			if rescue != null:
				rescue.rebound()
			if room_frozen():
				room_recovery.path_changed()
			_retry_port_at = time + RETRY_PORT_MS
			# Require fresh proof on this binding. Keep the peer's challenge
			# so a peer still waiting for our INPUT echo can finish too.
			_challenge.clear()
			_last_probe = -1.0e12
	elif link.has_method("take_relayed"):
		# A room without a relay server has no use for them.
		link.take_relayed()
	match state:
		"listening":
			# A random match's room is there for one guest: once the server has lost it, nobody comes.
			if kind == "random" and relay != null and relay.phase == "failed":
				_lose(relay.error)
		"locating":
			if relay.phase in ["direct", "relayed"]:
				_head_for(time)
			elif relay.phase == "failed":
				_lose(relay.error)
		"joining":
			# The way the probes found, unanswered: the relay's instead.
			if relay != null and relay.phase == "direct" and time - via_ms > DIRECT_WAIT_MS:
				relay.fall_back()
				via += 1
				_head_for(time)
			if time - last_hello_ms >= HELLO_EVERY_MS:
				last_hello_ms = time
				link.send(Protocol.message_packet(Protocol.HELLO, 0, {"t": "hello", "protocol": Protocol.VERSION,
					"version": version, "fingerprint": fingerprint, "nonce": nonce, "via": via, "id": local_id, "name": local_name, "avatar": local_avatar,
					"recover": true, "direct_return": _supports_return(), "recovery_v2": _paired(), "confirm_inputs": _paired(),
					"direct_recovery": _supports_return(), "room_recovery": true, "room_paired": _paired(),
					"result_sync": offers_result_sync}))
			if connect_by_ms < 0.0 and time - started_ms > (JOIN_TIMEOUT_MS if relay != null else ADDRESS_TIMEOUT_MS):
				_lose("timeout")
		"joined":
			if can_recover:
				_recovery_tick(time)
				if state != "joined":
					return
			if direct_return != null and ((preparing() and not room_frozen() and rollback == null) \
					or (playing and _ticked and not syncing and rollback != null and rollback.confirmed_phase() != "match_end")):
				direct_return.tick(time)
			if time - last_ping_ms >= (PROOF_MS if room_frozen() else PING_EVERY_MS):
				last_ping_ms = time
				link.send(Protocol.ping_packet(Protocol.PING, token, int(time)))
			_flush()
			# Off the battle screen (the result, a menu) our inputs still go out until the peer
			# has them all: its own end may wait on our last frames.
			# An ACK covers the last command, not the recovery proofs. The
			# earlier result must still echo INPUT until both sides can resume.
			if rollback != null and not _ticked:
				var proof_due := confirm_inputs and (syncing or time < _copy_until) and time >= _next_copy
				if rollback.peer_acked < rollback.local_inputs.size() - 1 or proof_due:
					_send_input(time)
			_ticked = false
			if go_at_ms >= 0.0 and time >= go_at_ms:
				go_at_ms = -1.0
				_start_playing()
			# A gap in the peer's packets (连接不稳定 on screen), and its end.
			if not _quiet_noted and time - last_heard_ms > UNSTABLE_MS:
				_quiet_noted = true
				note("nothing from the other side for %d s (%s)" % [roundi(UNSTABLE_MS / 1000.0), _way()])
			elif _quiet_noted and time - last_heard_ms < UNSTABLE_MS:
				_quiet_noted = false
				note("the other side is back")
			var timeout := BATTLE_LOST_MS if (can_recover and playing) or preparing() else LOST_MS
			if time - last_heard_ms > timeout:
				_lose("timeout")
	# A random match whose two players have not met in time: both sides give up alike.
	if connect_by_ms >= 0.0 and state in ["listening", "locating", "joining"] and time > connect_by_ms:
		_lose("timeout")

## Guest: the relay found the way to the host (or turned to the server); the hello goes there
## now, and the join's time runs from here.
func _head_for(time: float) -> void:
	if state == "locating":
		started_ms = time
	state = "joining"
	via_ms = time
	last_hello_ms = -1.0e12
	note("hello %s" % ("through the server" if relay.phase == "relayed" else "direct to " + Address.masked(relay.path_host, relay.path_port)))
	if not link.set_peer(relay.path_host, relay.path_port):
		_lose("server")

func _flush() -> void:
	for body in channel.bodies(now()):
		_send_battle(Protocol.data_packet(token, body))

## Serialize once. Sending a copy must not advance a reliable sequence,
## sample another command or update the rollback clock.
func _send_battle(packet: PackedByteArray) -> void:
	link.send(packet)
	if direct_return != null and direct_return.dual():
		direct_return.send_copy(packet)

## A brief copy on the working INPUT stream also crosses a one-way DATA
## outage. Keep the regular retransmission schedule and the same channel.
func _send_input(time: float) -> void:
	var copy := recovery_v2 and (syncing or time < _copy_until) and time >= _next_copy
	var proving := copy and confirm_inputs and _sync_stats.has("digest_ms")
	var trial := copy and _search_direct(time) and rescue.ready(time)
	var packet := rollback.input_packet(token, match_id, proving or trial)
	if copy:
		var extra := Protocol.INPUT_PROOF if confirm_inputs else 0
		var budget := Protocol.MAX_PACKET - packet.size() - Protocol.RECOVERY_PREFIX - RelayPackets.MAC - extra
		var body := channel.recovery_copy(budget)
		_next_copy = time + maxf(COPY_EVERY_MS, body.size() / COPY_BYTES_PER_MS)
		Protocol.add_recovery(packet, local_slot, _sync_round, _relay_echo, body)
		if confirm_inputs:
			if proving:
				_proof_sent += 1
			var at := packet.size()
			packet.resize(at + Protocol.INPUT_PROOF)
			packet.encode_u16(at, _proof_sent)
			packet.encode_u16(at + 2, _proof_seen)
		if trial:
			rescue.send_copy(packet, time)
		packet.append_array(RelayPackets.mac_of(relay.token, packet))
		if syncing:
			_sync_stats.copies_sent += 1
			# Both PATH_REPLYs may be lost before either peer can switch.
			# Echo an authenticated challenge on the same relay path. The
			# receiver still requires its own outstanding challenge and MAC.
			if confirm_inputs and path() == "direct" and not _challenge.is_empty() and not _relay_echo.is_empty():
				link.send_to(packet, relay.server_host, relay.server_port)
				_sync_stats.relay_copies += 1
	_send_battle(packet)

func send_message(data: Dictionary) -> void:
	channel.send(data)
	if state == "joined":
		_flush()

func _packet(packet: PackedByteArray, address: String, port: int, from_peer: bool) -> void:
	var head := Protocol.header(packet)
	if head.is_empty():
		return
	var kind := int(head.kind)
	if kind in [Protocol.SYNC_CANDIDATES, Protocol.SYNC_CHALLENGE, Protocol.SYNC_REPLY, Protocol.ROOM_PROOF]:
		if state == "joined" and ((playing and syncing) or room_frozen()) and rescue != null and int(head.token) == token:
			rescue.packet(packet, kind, address, port, now())
		return
	if kind in [Protocol.DIRECT_CHALLENGE, Protocol.DIRECT_REPLY, Protocol.ROOM_TRIAL]:
		if state == "joined" and direct_return != null and not syncing and (playing or preparing()) and int(head.token) == token:
			direct_return.probe_packet(packet, kind, address, port, now())
		return
	if kind in [Protocol.PATH_CHALLENGE, Protocol.PATH_REPLY]:
		if state == "joined" and can_recover and relay != null and int(head.token) == token \
				and (path() == "relay" if from_peer else relay.is_server(address, port)):
			_path_packet(packet, kind)
		return
	if kind == Protocol.HELLO:
		if role == "host":
			_hello(Protocol.read_message_packet(packet), address, port, from_peer)
		return
	if kind == Protocol.WELCOME or kind == Protocol.REJECT:
		# Only the address the guest dialed answers it.
		if role == "guest" and state == "joining" and from_peer:
			_answer(int(head.token), Protocol.read_message_packet(packet))
		return
	if state != "joined" or int(head.token) != token:
		return
	if kind == Protocol.INPUT and recovery_v2:
		var end := Protocol.input_end(packet)
		if end > 0 and end < packet.size():
			_recovery_input(packet, end, address, port, from_peer)
			return
	if not from_peer and (direct_return == null or not direct_return.accepts_secondary(kind, address, port)):
		return
	if kind == Protocol.LEAVE:
		if packet.size() == Protocol.HEADER:
			_lose("left")
		return
	match kind:
		Protocol.INPUT:
			var data := Protocol.read_input(packet)
			if rollback != null and direct_return != null and direct_return.dual() and direct_return.candidate(address, port):
				direct_return.input(data, now())
				# During validation copies are evidence only. Neither a bad
				# trial nor an early packet may advance the active simulation.
				if not direct_return.dual() or direct_return.phase in ["offer", "ready"]:
					return
			if rollback != null and rollback.receive_input(data, match_id):
				last_heard_ms = now()
		Protocol.PING:
			var stamp := Protocol.read_stamp(packet)
			if stamp >= 0:
				last_heard_ms = now()
				link.send(Protocol.ping_packet(Protocol.PONG, token, stamp))
		Protocol.PONG:
			var stamp := Protocol.read_stamp(packet)
			if stamp >= 0:
				var sample := float((int(now()) - stamp) & 0xFFFFFFFF)
				if sample < 60000.0:
					last_heard_ms = now()
					_last_pong_ms = last_heard_ms
					if room_frozen():
						room_recovery.pong(last_heard_ms - sample)
					if direct_return != null:
						direct_return.pong(stamp, sample, last_heard_ms)
					if trace != null:
						trace.ping(sample)
					rtt_ms = sample if rtt_ms < 0.0 else rtt_ms * 0.8 + sample * 0.2
					channel.set_rtt(rtt_ms)
		Protocol.DATA:
			_receive_control(packet.slice(Protocol.HEADER), false, from_peer or direct_return.dual())

func _receive_control(body: PackedByteArray, copied: bool, active: bool) -> void:
	if not channel.receive(body):
		return
	if active:
		last_heard_ms = now()
	if syncing:
		if copied:
			_sync_stats.copies_received += 1
		else:
			_sync_stats.data_received += 1
	for data in channel.take():
		_message(data, copied)

func _reset_proof() -> void:
	_proof_port = relay.port_changes
	_proof_echoed = _proof_sent
	_proof_first = -1.0
	_proof_last = -1.0
	if _sync_stats.input_proofs > 0:
		_sync_stats.proof_resets += 1
	_sync_stats.input_proofs = 0
	_sync_stats.proof_ms = 0

## After the digest, require advances in both authenticated INPUT sequence
## numbers. Pings, duplicates or a single burst cannot open the battle.
func _input_proof(data: Dictionary, serial: int, echo: int) -> void:
	var newest: int = data.start + data.inputs.size() - 1
	if serial <= _proof_seen or echo > _proof_sent or data.inputs.is_empty() \
			or newest > rollback.remote_confirmed or newest < _boundary - 1 \
			or rollback.remote_inputs[newest] != data.inputs[-1]:
		return
	_proof_seen = serial
	if not syncing or not _sync_stats.has("digest_ms") or echo <= _proof_echoed \
			or data.ack < rollback.local_inputs.size() - 1 or data.frame < _boundary:
		return
	var time := now()
	if _proof_port != relay.port_changes or (_proof_last >= 0.0 and time - _proof_last > PROOF_GAP_MS):
		_reset_proof()
		return
	_proof_echoed = echo
	if _proof_first < 0.0:
		_proof_first = time
	_proof_last = time
	_retry_port_at = time + RETRY_PORT_MS
	_sync_stats.input_proofs += 1
	_sync_stats.proof_ms = roundi(time - _proof_first)
	if path() == "direct":
		_challenge.clear()
		_last_probe = time

## A peer completing the current path may resume during this packet batch.
## Don't start a competing trial or act on a late copy while the digest
## exchange or fresh bilateral INPUT proofs are already converging.
func _search_direct(time: float) -> bool:
	return syncing and rescue != null and (_proof_last < 0.0 or time - _proof_last > PROOF_GAP_MS) \
		and (not _sync_stats.has("digest_ms") or time - _sync_since - _sync_stats.digest_ms > RETRY_PATH_MS)

## Change the destination only while frozen. An INPUT copy establishes a
## route, never a combat frame. Start the normal bilateral proof afresh
## on the selected destination, even if the relay already had a digest.
func _try_direct(data: Dictionary, address: String, port: int, echo: PackedByteArray) -> void:
	var time := now()
	if not _search_direct(time) or data.inputs.is_empty() or not rescue.accepts(address, port, echo, time):
		return
	if path() == "direct" and link.peer_host == address and link.peer_port == port \
			and _sync_stats.has("direct_ms"):
		return
	for byte in data.inputs:
		if not Codec.valid(byte):
			return
	var previous := path()
	var sample := _activate_direct(address, port, time)
	if sample < 0.0:
		return
	_reset_proof()
	_next_copy = -1.0
	if trace != null:
		trace.path_changes.append({"from": previous, "to": "direct", "outcome": "recovery_direct",
			"frame": rollback.frame, "round": _sync_round, "family": _sync_stats.direct_family,
			"elapsed_ms": _sync_stats.direct_ms, "rtt_ms": roundi(sample)})
	note("direct recovery via %s after %d ms, checking inputs" % [_sync_stats.direct_family, _sync_stats.direct_ms])

func _activate_direct(address: String, port: int, time: float) -> float:
	if not link.set_peer(address, port):
		return -1.0
	_switched = true
	relay.use_direct(address, port)
	var sample := rescue.activated(time)
	path_changed("direct", sample)
	_last_probe = time + DirectRecovery.GUARD_MS - RETRY_PATH_MS
	_retry_port_at = time + RETRY_PORT_MS
	return sample

func _recovery_input(packet: PackedByteArray, end: int, address: String, port: int, from_peer: bool) -> void:
	var signed_end := packet.size() - RelayPackets.MAC
	var body_end := signed_end - (Protocol.INPUT_PROOF if confirm_inputs else 0)
	var start := end + Protocol.RECOVERY_PREFIX
	if rollback == null or not playing or start + 4 > body_end \
			or packet.decode_u16(8) != (match_id & 0xffff):
		return
	var round_id := packet.decode_u32(end + 1)
	var trial := packet[end] == ((1 - local_slot) | Protocol.SYNC_COPY)
	if trial:
		if not syncing or rescue == null or round_id != _sync_round:
			return
	elif packet[end] != 1 - local_slot:
		return
	if round_id == 0 or (round_id != _sync_round and (syncing or round_id != _sync_round + 1)):
		return
	if not trial and not from_peer and (not syncing or round_id != _sync_round or path() != "direct" \
			or not relay.is_server(address, port) or _challenge.is_empty() or packet.slice(end + 5, start) != _challenge):
		return
	if packet.slice(signed_end) != RelayPackets.mac_of(relay.token, packet.slice(0, signed_end)):
		return
	var data := Protocol.read_input(packet.slice(0, end))
	if data.is_empty():
		return
	if trial:
		_try_direct(data, address, port, packet.slice(end + 5, start))
		return
	# Only the paired relay echoing this side's outstanding challenge can
	# promote a secondary address. An authenticated INPUT alone cannot.
	if not from_peer:
		for byte in data.inputs:
			if not Codec.valid(byte):
				return
		if not _use_verified_relay(true):
			return
		_verified_count += 1
	if rollback.receive_input(data, match_id):
		if confirm_inputs and round_id == _sync_round and (syncing or now() < _copy_until):
			_input_proof(data, packet.decode_u16(body_end), packet.decode_u16(body_end + 2))
		_receive_control(packet.slice(start, body_end), true, true)

func _reply(packet: PackedByteArray, address: String, port: int, from_peer: bool) -> void:
	if from_peer or not link.has_method("send_to"):
		link.send(packet)
	else:
		link.send_to(packet, address, port)

## Both room codes and quick matches use the same pre-fight channel after
## the peers have met. Queue, invitation and initial join timers stay separate.
func _negotiate_recovery(peer: Dictionary) -> void:
	result_sync = offers_result_sync and peer.get("result_sync") == true
	can_recover = peer.get("recover") == true
	can_return = can_recover and peer.get("direct_return") == true and _supports_return()
	if can_recover and peer.get("room_recovery") == true:
		room_recovery = RoomRecovery.new(self)
		room_paired = _paired() and peer.get("room_paired") == true

func _hello(hello: Dictionary, address: String, port: int, from_peer: bool) -> void:
	if hello.get("t") != "hello":
		return
	var asked := int(hello.get("nonce", 0))
	var way: int = hello.via if hello.get("via") is int else 0
	# The guest in the room again, on a newer way (its first went unanswered and it turned to the
	# relay): the room follows it there.
	var moved := state == "joined" and not _switched and not from_peer and asked == nonce and way > via and link.has_method("set_peer")
	# Our guest's hello on a way it has left (late, or the direct one after it turned to the relay).
	if state == "joined" and not from_peer and asked == nonce and not moved:
		return
	var reason := ""
	if int(hello.get("protocol", -1)) != Protocol.VERSION or str(hello.get("version", "")) != version:
		reason = "version"
	elif str(hello.get("fingerprint", "")) != fingerprint:
		reason = "data"
	elif state == "joined" and not (from_peer and asked == nonce) and not moved:
		reason = "full"
	elif kind == "random" and not (hello.get("id") is int and hello.id == match_peer):
		# A random match's room is the matched player's alone.
		reason = "full"
	elif state != "listening" and state != "joined":
		return
	if not reason.is_empty():
		# Once for each guest (its hello comes again every HELLO_EVERY_MS).
		if _turned_away != "%d %s" % [asked, reason]:
			_turned_away = "%d %s" % [asked, reason]
			note("turned a guest away (%s; its version %s)" % [reason, str(hello.get("version", "?"))])
		_reply(Protocol.message_packet(Protocol.REJECT, 0, {"t": "reject", "nonce": asked, "reason": reason, "version": version}), address, port, from_peer)
		return
	var fresh := state == "listening"
	if fresh:
		_negotiate_recovery(hello)
		nonce = asked
		token = (rng.randi() & 0x7FFFFFFF) | 1
		state = "joined"
		peer_version = str(hello.version)
		_take_player(hello)
		last_heard_ms = now()
		_last_pong_ms = last_heard_ms
		via = way
		if not from_peer and link.has_method("set_peer"):
			link.set_peer(address, port)
		recovery_v2 = can_return and hello.get("recovery_v2") == true and path() == "direct"
		confirm_inputs = recovery_v2 and hello.get("confirm_inputs") == true
		can_rescue = confirm_inputs and hello.get("direct_recovery") == true
		note("a guest is in, %s" % _way())
	elif moved:
		via = way
		link.set_peer(address, port)
		recovery_v2 = recovery_v2 and path() == "direct"
		confirm_inputs = confirm_inputs and recovery_v2
		can_rescue = can_rescue and confirm_inputs
		note("the guest moved, now %s" % _way())
	_reply(Protocol.message_packet(Protocol.WELCOME, token, {"t": "welcome", "nonce": nonce, "version": version, "rules": rules, "room": room_name,
		"id": local_id, "name": local_name, "avatar": local_avatar, "recover": can_recover, "direct_return": can_return,
		"recovery_v2": recovery_v2, "confirm_inputs": confirm_inputs, "direct_recovery": can_rescue,
		"room_recovery": room_recovery != null, "room_paired": room_paired, "result_sync": result_sync}), address, port, from_peer)
	if fresh:
		joined.emit()

func _answer(answer_token: int, answer: Dictionary) -> void:
	if int(answer.get("nonce", -1)) != nonce:
		return
	if answer.get("t") == "reject":
		state = "closed"
		close_reason = str(answer.get("reason", ""))
		note("the host turned us away (%s; its version %s)" % [close_reason, str(answer.get("version", "?"))])
		refused.emit(close_reason)
	elif answer.get("t") == "welcome" and answer_token != 0:
		_negotiate_recovery(answer)
		token = answer_token
		state = "joined"
		recovery_v2 = can_return and answer.get("recovery_v2") == true and path() == "direct"
		confirm_inputs = recovery_v2 and answer.get("confirm_inputs") == true
		can_rescue = confirm_inputs and answer.get("direct_recovery") == true
		peer_version = str(answer.get("version", ""))
		rules = valid_rules(answer.get("rules"))
		room_name = RoomName.clean(answer.room) if answer.get("room") is String else ""
		_take_player(answer)
		last_heard_ms = now()
		_last_pong_ms = last_heard_ms
		note("in the room after %d ms, %s" % [roundi(now() - started_ms), _way()])
		joined.emit()

## A host may change portraits while waiting for a guest, or either player after joining.
func set_avatar(code: int) -> void:
	local_avatar = code
	if state == "joined" and kind != "random":
		send_message({"t": "avatar", "avatar": code})

## The other player's identity from its hello or welcome.
func _take_player(data: Dictionary) -> void:
	var id: Variant = data.get("id")
	peer_id = id if id is int and id > 0 and id <= 0x7FFFFFFF else 0
	peer_avatar = Profile.avatar_id(data.get("avatar"))
	var given: Variant = data.get("name")
	peer_name = Profile.clean_name(given) if given is String and given.length() <= Profile.NAME_CHARS * 4 else ""

func _message(data: Dictionary, copied := false) -> void:
	match str(data.t):
		"avatar":
			peer_avatar = Profile.avatar_id(data.get("avatar"))
		"room_sync", "room_ready":
			if preparing():
				room_recovery.receive(data)
			elif playing and room_recovery != null and data.t == "room_sync":
				# A retransmitted to_select / to_room can be in this same
				# batch. Main applies that screen change after poll().
				room_recovery.receive.call_deferred(data)
		"direct_candidates":
			if recovery_v2 and direct_return != null and ((playing and rollback != null) or (preparing() and not room_frozen())):
				direct_return.accept_candidates(data)
		"direct_return":
			if direct_return != null:
				direct_return.control(data, now())
		"recover", "ready_again":
			_sync_message(data, copied)
		"leave":
			_lose("left")
		"loaded":
			if role == "host" and int(data.get("match", -1)) == match_id:
				loaded[1] = true
				_maybe_go()
		"go":
			if role == "guest" and not playing and int(data.get("match", -1)) == match_id and rollback != null:
				_start_playing()
		"desync":
			if int(data.get("match", -1)) == match_id and rollback != null:
				_desync(int(data.get("frame", -1)))
		_:
			# Only application actions wait behind the barrier. Keep
			# processing path probes, ordered acks and leave immediately.
			if room_frozen():
				room_recovery.pending.append(data)
				return
			if data.t == "rules":
				var known := valid_rules(data.get("rules"))
				if role != "guest" or known.is_empty():
					return
				rules = known
			message.emit(data)

func _lose(reason: String) -> void:
	if state == "closed":
		return
	_stop_return(reason)
	finish_trace(reason)
	rescue = null
	if state == "joined":
		note("lost the other side (%s): last heard %d ms ago, %s, round trip %d ms" % [reason, roundi(quiet_ms()), _way(), roundi(rtt_ms)])
	else:
		note("gave up while %s (%s) after %d ms" % [state, reason, roundi(now() - started_ms)])
	state = "closed"
	playing = false
	close_reason = reason
	lost.emit(reason)

## Closing the window can remove the session without going through main.leave_online().
func _exit_tree() -> void:
	if state not in ["closed", "idle"]:
		leave()

## Leaves: tells the peer (the packets sent three times, as nothing waits for the answer) and
## closes the socket.
func leave() -> void:
	if state != "closed":
		note("leaving (%s)" % state)
	if state == "joined":
		# Keep the ordered message for older peers. The terminal packet also reaches
		# newer peers when a missing earlier fragment would block that message.
		channel.send({"t": "leave"})
		var bodies := channel.bodies(now())
		var terminal := Protocol.leave_packet(token)
		for n in range(3):
			for body in bodies:
				_send_battle(Protocol.data_packet(token, body))
			_send_battle(terminal)
	_stop_return("leave")
	finish_trace("leave")
	rescue = null
	if relay != null:
		relay.leave()
	state = "closed"
	playing = false
	if link != null:
		link.close()

## Host: offers a match with this configuration ({"format", "teams", "stage", "voice",
## "curtain"}) and the input delay both sides play it with (`delay`, chosen_delay()), a new
## screen change (`flow`); returns it as the guest will receive it (after the trip through bytes,
## so both sides set their models up from identical values).
func offer_match(config: Dictionary) -> Dictionary:
	_stop_return("rematch")
	finish_trace("rematch")
	match_id += 1
	flow += 1
	var sent := config.duplicate(true)
	sent.t = "match_config"
	sent.match = match_id
	sent.flow = flow
	sent.delay = chosen_delay()
	sent = Protocol.decode_message(Protocol.encode_message(sent))
	loaded.assign([false, false])
	playing = false
	go_at_ms = -1.0
	rollback = null
	send_message(sent)
	return sent

## Both sides, once the match's model is set up from its config and its assets are loaded.
func ready_match(model: Combat, match_config: Dictionary) -> void:
	_stop_return("rematch")
	finish_trace("rematch")
	if not room_frozen():
		_reset_sync()
	config = match_config
	match_id = int(match_config.match)
	flow = maxi(flow, int(match_config.get("flow", flow)))
	rollback = Session.new(model, local_slot, int(match_config.delay))
	log_path = ""
	if trace_enabled:
		trace = Trace.new(nonce, token, match_id, path())
		rollback.keep_checksums = true
	desync_frame = -1
	playing = false
	if role == "host":
		loaded[0] = true
		_maybe_go()
	else:
		send_message({"t": "loaded", "match": match_id})

func _maybe_go() -> void:
	if loaded[0] and loaded[1] and not playing and go_at_ms < 0.0 and not room_frozen():
		send_message({"t": "go", "match": match_id})
		go_at_ms = now() + maxf(0.0, rtt_ms) * 0.5

func _start_playing() -> void:
	# GO may already be in flight when the guest loses contact. From
	# here on only the battle's recovery round can release the fight.
	if room_recovery != null:
		# A successful pre-fight return must not make the first outage
		# of the fight count as a relapse (30-second return cooldown).
		if room_recovery.round_id > 0 and path() == "direct":
			direct_return = null
		room_recovery.reset()
		room_recovery.previous_match = match_id
		room_recovery.round_id = 0
		rescue = null
		_sync_stats = {}
		_sync_since = -1.0
		_challenge.clear()
	playing = true

## One battle tick: our player's command in, the frames played out (RollbackSession.tick).
func battle_tick(command: Dictionary) -> Array:
	if rollback == null or not playing:
		return []
	rollback.latency_frames = maxf(0.0, rtt_ms) * 0.5 / TICK_MS
	var played := rollback.tick(command, syncing)
	if not syncing:
		if not played.is_empty():
			_stalled_ms = -1.0
		elif _stalled_ms < 0.0:
			_stalled_ms = now()
	_send_input(now())
	_ticked = true
	if trace != null:
		trace.sample(rollback, now(), rtt_ms)
	if rollback.desync_frame >= 0 and desync_frame < 0:
		_desync(rollback.desync_frame)
	elif not syncing and rollback.confirmed_phase() == "match_end":
		_stop_return("result")
		finish_trace("result")
	return played

## The match is left (a screen change took both sides out of it): nothing of it is played or
## sent any more.
func end_match() -> void:
	if preparing() and rollback == null:
		return
	_stop_return("end")
	finish_trace("end")
	_reset_sync()
	rollback = null
	playing = false
	go_at_ms = -1.0
	loaded.assign([false, false])

## Host: the input delay of the match it offers, one for both sides (a side with less delay than
## the other would have the quicker hands, and its moves would show up later on the other's
## screen): the room's 输入延迟, its 自动 picked from our round trip now.
func chosen_delay() -> int:
	var rule := int(rules.get("online_delay", -1))
	return rule if rule >= 0 else auto_delay(rtt_ms)

func _desync(frame: int) -> void:
	if desync_frame >= 0:
		return
	_stop_return("desync")
	desync_frame = maxi(0, frame)
	syncing = false
	playing = false
	send_message({"t": "desync", "match": match_id, "frame": desync_frame})
	if trace != null:
		finish_trace("desync")
	else:
		log_path = write_report()
	rescue = null
	desynced.emit(desync_frame)

func finish_trace(reason: String) -> void:
	if trace == null or rollback == null:
		return
	_record_recovery(reason)
	log_path = write_report(reason)
	if log_path.is_empty():
		push_warning("Could not save online match report")
	else:
		note("match report: " + log_path.get_file())
	trace = null

func report(reason: String = "desync") -> Dictionary:
	var inputs: Array = rollback.confirmed_inputs()
	var checkpoint: Variant = rollback.checkpoints.get(desync_frame)
	var result := {"version": version, "fingerprint": fingerprint, "model": Combat.MODEL_REVISION, "protocol": Protocol.VERSION,
		"role": role, "slot": local_slot, "match": match_id, "config": config, "frame": desync_frame,
		"delay": rollback.delay, "inputs": inputs, "checksums": rollback.local_checksums.duplicate(),
		"peer_checksums": rollback.remote_checksums.duplicate(),
		"state": Session.named_save(checkpoint) if checkpoint != null else {}}
	if trace != null:
		result.trace = trace.summary(rollback, reason)
		if reason == "result":
			result.winner = rollback.model.match_winner
			result.wins = rollback.model.wins.duplicate()
	return result

## Writes report() to user://netlog/; returns the file's path ("" if it could not be written).
func write_report(reason: String = "desync") -> String:
	DirAccess.make_dir_recursive_absolute(log_dir)
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "").replace(" ", "-")
	var suffix := "-" + trace.pair if trace != null else ""
	var path := "%s/%s%s-match%d-p%d.json" % [log_dir, stamp, suffix, match_id, local_slot + 1]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(JSON.from_native(report(reason))))
	file.close()
	return path

static func auto_delay(round_trip_ms: float) -> int:
	return clampi(ceili(maxf(0.0, round_trip_ms) * 0.5 / TICK_MS) - 3, 1, MAX_DELAY)

## Whether a match_config can be played with this catalog (the guest checks the host's).
static func valid_config(config: Dictionary, catalog: RefCounted) -> bool:
	if not config.get("format") in ["solo", "team"] or not config.get("teams") is Array or config.teams.size() != 2:
		return false
	for line_up: Variant in config.teams:
		if not line_up is Array or line_up.is_empty() or line_up.size() > 3:
			return false
		for id: Variant in line_up:
			if not id is String or not catalog.characters.has(id):
				return false
	var size := 1 if config.format == "solo" else 3
	if config.teams[0].size() != size or config.teams[1].size() != size:
		return false
	for line_up: Array in config.teams:
		for id: String in line_up:
			if line_up.count(id) != 1:
				return false
	if not config.get("stage") is String or not catalog.stages.has(config.stage):
		return false
	if not config.get("delay") is int or config.delay < 0 or config.delay > MAX_DELAY:
		return false
	return _valid_voice(config.get("voice", {})) and config.get("match") is int and config.get("curtain", false) is bool and config.get("flow", 0) is int

## The host's line timings as VoiceLines.timings() makes them: per character, per line, whole
## numbers of ticks ("anim", "at", "ticks"; "timeline" a list, "wait" a pair).
static func _valid_voice(voice: Variant) -> bool:
	if not voice is Dictionary:
		return false
	for character: Variant in voice:
		if not character is String or not voice[character] is Dictionary:
			return false
		for line: Variant in voice[character]:
			var staged: Variant = voice[character][line]
			if not line is String or not staged is Dictionary:
				return false
			for field in ["anim", "at", "ticks"]:
				if not staged.get(field) is int:
					return false
			if staged.has("timeline") and not (staged.timeline is Array and staged.timeline.all(func(at: Variant) -> bool: return at is int)):
				return false
			if staged.has("wait") and not (staged.wait is Array and staged.wait.size() == 2 and staged.wait.all(func(at: Variant) -> bool: return at is int)):
				return false
	return true

## Sets every configuration field of the model from a match_config and starts the match, the
## same way on both machines.
static func configure_model(model: Combat, config: Dictionary) -> void:
	model.practice = false
	model.awakening_infinite = false
	model.boosts.assign([{}, {}])
	model.cinematic_moves = {}
	model.voice_lines = config.get("voice", {}).duplicate(true)
	model.voice_skippers.assign([true, true])
	model.opening_curtain = bool(config.get("curtain", false))
	var teams: Array = config.teams
	if config.format == "team":
		model.new_team_match(teams[0], teams[1])
	else:
		model.new_match(teams[0][0], teams[1][0])
