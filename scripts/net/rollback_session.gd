extends RefCounted

const Combat = preload("res://scripts/combat.gd")
const Fighter = preload("res://scripts/fighter_state.gd")
const Commands = preload("res://scripts/command_recognizer.gd")
const Codec = preload("res://scripts/net/input_codec.gd")
const Protocol = preload("res://scripts/net/protocol.gd")
const MAX_PREDICTION := 8
## A peer can have simulated up to delay frames beyond our frozen frame
## using our already queued inputs. Keep those confirmed boundaries for sync.
const RECOVERY_HISTORY := 4
const CHECKSUM_INTERVAL := 30
## Ticks of lead the time sync averages, how much lead makes it hold a frame, and how often.
const SYNC_WINDOW := 40
const SYNC_LEAD := 1.0
const SYNC_HOLD_EVERY := 10
## Most of our bytes one packet carries.
const MAX_SEND := 64
const PHASE := 9
## Saves kept at the latest checksum frames, for a desync report.
const CHECKPOINTS := 4

var model: Combat
var local_slot: int = 0
var delay: int = 2
## Frames played: the model stands at the start of frame `frame`.
var frame: int = 0
## Our byte for every frame up to frame + delay - 1 (the first `delay` are neutral).
var local_inputs := PackedByteArray()
## The peer's bytes in order, frames 0..remote_confirmed, and any that arrived past a gap.
var remote_inputs := PackedByteArray()
var remote_early: Dictionary = {}
var remote_confirmed: int = -1
## The peer byte each frame not yet confirmed was played with.
var played_remote: Dictionary = {}
## Earliest played frame whose peer byte turned out different (-1: none).
var rollback_from: int = -1
## The model at the start of every frame from the first unconfirmed one on.
var saves: Dictionary = {}
## The peer has our bytes up to here.
var peer_acked: int = -1
## Time sync: the peer's latest frame and its own estimate of its lead, our lead estimates.
var remote_frame: int = -1
var remote_lead: float = 0.0
var leads: Array[float] = []
var remote_leads: Array[float] = []
var last_hold: int = -SYNC_HOLD_EVERY
var last_lead_frame: int = -1
## Preview reports need the entire confirmed timeline, including the first round.
var keep_checksums := false
## One-way latency in frames, from the caller's ping (time sync).
var latency_frames: float = 0.0
## Checksums of confirmed frames, ours and the peer's, by frame.
var local_checksums: Dictionary = {}
var remote_checksums: Dictionary = {}
var checkpoints: Dictionary = {}
var next_checksum: int = 0
var desync_frame: int = -1
## Statistics for the network overlay and the tests.
var rollbacks: int = 0
var replayed_frames: int = 0
var longest_rollback: int = 0
var stalls: int = 0
var holds: int = 0

func _init(combat: Combat, slot: int, input_delay: int) -> void:
	model = combat
	local_slot = slot
	delay = maxi(0, input_delay)
	for n in range(delay):
		local_inputs.append(Codec.NEUTRAL)

## The last frame whose every input is known and played with: the model at the start of the
## frame after it is final.
func confirmed_frame() -> int:
	return mini(remote_confirmed, frame - 1)

## The peer's bytes from frame `start` on (a packet's payload). Returns false for a byte that
## is not a command (the packet is then ignored).
func add_remote(start: int, bytes: PackedByteArray) -> bool:
	for byte in bytes:
		if not Codec.valid(byte):
			return false
	for i in range(bytes.size()):
		var at := start + i
		if at <= remote_confirmed or remote_early.has(at):
			continue
		var byte := bytes[i]
		if at < frame and int(played_remote.get(at, -1)) != byte:
			rollback_from = at if rollback_from < 0 else mini(rollback_from, at)
		if at == remote_confirmed + 1:
			remote_inputs.append(byte)
			remote_confirmed = at
			while remote_early.has(remote_confirmed + 1):
				remote_confirmed += 1
				remote_inputs.append(remote_early[remote_confirmed])
				remote_early.erase(remote_confirmed)
		else:
			remote_early[at] = byte
	return true

## What the peer said about its clock and our bytes.
func add_remote_status(peer_frame: int, peer_lead: float, acked: int) -> void:
	if peer_frame > remote_frame:
		remote_frame = peer_frame
		remote_lead = peer_lead
	peer_acked = maxi(peer_acked, mini(acked, local_inputs.size() - 1))

func add_remote_checksum(at: int, value: int) -> void:
	remote_checksums[at] = value
	_compare_checksum(at)

## One tick: plays again from a misprediction, then the next frame if it may. `command` is
## our player's command for frame + delay. Returns the frames played, in order, each
## {"frame", "events", "phase", "round", "replay"}; empty while it waits for the peer.
func tick(command: Dictionary, frozen: bool = false) -> Array:
	var played: Array = []
	if rollback_from >= 0:
		var from := rollback_from
		rollback_from = -1
		model.load_state(saves[from])
		for at in range(from, frame):
			played.append(_play(at, true))
		rollbacks += 1
		replayed_frames += frame - from
		longest_rollback = maxi(longest_rollback, frame - from)
	if frozen:
		# Repair predictions as the missing bytes arrive, without sampling
		# another command or advancing the simulation during the handshake.
		_reset_lead()
		_settle()
		return played
	_note_lead()
	if frame - remote_confirmed > MAX_PREDICTION:
		stalls += 1
		_reset_lead()
	elif _should_hold():
		holds += 1
		last_hold = frame
		_reset_lead()
	else:
		local_inputs.append(Codec.encode(command))
		played.append(_play(frame, false))
		frame += 1
	_settle()
	return played

## The peer byte a frame plays with: the real one when it has arrived, else the last confirmed.
func _remote_byte(at: int) -> int:
	if at <= remote_confirmed:
		return remote_inputs[at]
	if remote_early.has(at):
		return remote_early[at]
	return remote_inputs[remote_confirmed] if remote_confirmed >= 0 else Codec.NEUTRAL

## Plays frame `at` from the model as it stands (its start), saving that start first.
func _play(at: int, replay: bool) -> Dictionary:
	saves[at] = model.save_state()
	var remote := _remote_byte(at)
	played_remote[at] = remote
	var commands := [{}, {}]
	commands[local_slot] = Codec.decode(local_inputs[at])
	commands[1 - local_slot] = Codec.decode(remote)
	model.step(commands)
	return {"frame": at, "events": model.events.duplicate(true), "phase": model.phase,
		"round": model.round_number, "replay": replay}

## Checksums of newly confirmed frames, then the saves and predictions no rollback can need.
func _settle() -> void:
	var confirmed := confirmed_frame()
	while next_checksum <= confirmed + 1:
		var at := next_checksum
		next_checksum += CHECKSUM_INTERVAL
		var saved: Variant = saves.get(at) if at < frame else model.save_state()
		if saved == null:
			continue
		local_checksums[at] = hash(var_to_bytes(saved))
		checkpoints[at] = saved
		if checkpoints.size() > CHECKPOINTS:
			checkpoints.erase(checkpoints.keys().min())
		_compare_checksum(at)
	for at in saves.keys():
		if at <= confirmed - RECOVERY_HISTORY:
			saves.erase(at)
	for at in played_remote.keys():
		if at <= confirmed:
			played_remote.erase(at)
	if not keep_checksums:
		for at in local_checksums.keys():
			if at < confirmed - 600:
				local_checksums.erase(at)
	for at in remote_checksums.keys():
		if at < confirmed - 600:
			remote_checksums.erase(at)

func _compare_checksum(at: int) -> void:
	if desync_frame < 0 and local_checksums.has(at) and remote_checksums.has(at) and local_checksums[at] != remote_checksums[at]:
		desync_frame = at

## How far ahead of the peer we run, in frames, and the peer's view of the same.
func _note_lead() -> void:
	# A delayed packet or several physics steps in the same render must not make
	# the same peer update look like repeated evidence that we are running ahead.
	if remote_frame <= last_lead_frame:
		return
	last_lead_frame = remote_frame
	leads.append(frame - (remote_frame + latency_frames))
	remote_leads.append(remote_lead)
	if leads.size() > SYNC_WINDOW:
		leads.pop_front()
		remote_leads.pop_front()

## A pause has changed our phase. Do not pay for the same lead again.
func _reset_lead() -> void:
	leads.clear()
	remote_leads.clear()

## Our lead as both sides measure it: (ours - theirs) / 2 cancels most of the latency guess.
func lead() -> float:
	if leads.is_empty():
		return 0.0
	var total := 0.0
	for i in range(leads.size()):
		total += leads[i] - remote_leads[i]
	return total / leads.size() / 2.0

func current_lead() -> float:
	return leads.back() if not leads.is_empty() else 0.0

func _should_hold() -> bool:
	if frame - last_hold < SYNC_HOLD_EVERY or leads.size() < SYNC_HOLD_EVERY:
		return false
	var ahead := lead()
	return ahead >= 2.0 or (leads.size() >= SYNC_WINDOW / 2 and ahead >= SYNC_LEAD)

## Our bytes the peer still lacks, from the oldest: [start frame, bytes].
func outgoing() -> Array:
	var start := peer_acked + 1
	var count := mini(MAX_SEND, local_inputs.size() - start)
	return [start, local_inputs.slice(start, start + maxi(0, count))]

## This tick's INPUT packet: our unacknowledged bytes, what we have of the peer's, our clock
## and our latest checksum.
func input_packet(token: int, match_id: int, repeat_latest := false) -> PackedByteArray:
	var sending := outgoing()
	# During a freeze, include a real input even after the peer has it.
	# Never sample a new command or advance the clock to prove liveness.
	if repeat_latest and sending[1].is_empty() and not local_inputs.is_empty():
		var last := local_inputs.size() - 1
		sending = [last, local_inputs.slice(last)]
	var sum := latest_checksum()
	return Protocol.input_packet(token, match_id, remote_confirmed, frame, current_lead(), sum[0], sum[1], sending[0], sending[1])

## A decoded INPUT packet from the peer (Protocol.read_input). False when it is not for this
## match or not valid.
func receive_input(packet: Dictionary, match_id: int) -> bool:
	if packet.is_empty() or int(packet.match) != match_id & 0xFFFF:
		return false
	if not add_remote(int(packet.start), packet.inputs):
		return false
	add_remote_status(int(packet.frame), float(packet.lead), int(packet.ack))
	if int(packet.sum_frame) >= 0:
		add_remote_checksum(int(packet.sum_frame), int(packet.sum))
	return true

## The latest of our checksums, sent in every packet ([-1, 0]: none yet).
func latest_checksum() -> Array:
	var best := next_checksum - CHECKSUM_INTERVAL if next_checksum > 0 else -1
	return [best, local_checksums.get(best, 0)]

## The model's phase at the confirmed frontier: the result screen opens only on a confirmed end.
func confirmed_phase() -> String:
	var at := confirmed_frame() + 1
	if at >= frame:
		return model.phase
	var saved: Variant = saves.get(at)
	return str(saved[PHASE]) if saved != null else model.phase

## Every confirmed input so far, for a desync dump or a replay: [p1 bytes, p2 bytes].
func confirmed_inputs() -> Array:
	var count := confirmed_frame() + 1
	var ours := local_inputs.slice(0, count)
	var theirs := remote_inputs.slice(0, count)
	return [ours, theirs] if local_slot == 0 else [theirs, ours]

## State at the start of boundary, inclusive inputs 0..boundary-1, P1 first.
## Neither machine accepts a save from the network.
func recovery_digest(boundary: int, config: Dictionary) -> PackedByteArray:
	if boundary < 0 or boundary > confirmed_frame() + 1 or rollback_from >= 0:
		return PackedByteArray()
	var saved: Variant = model.save_state() if boundary == frame else saves.get(boundary)
	if saved == null:
		return PackedByteArray()
	var ours := local_inputs.slice(0, boundary)
	var theirs := remote_inputs.slice(0, boundary)
	var inputs := [ours, theirs] if local_slot == 0 else [theirs, ours]
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes([boundary, config, saved, inputs]))
	return digest.finish()

## A combat save by field name, the fighters' and their inputs' too (snapshot() without the
## configuration), for a desync report.
static func named_save(saved: Array) -> Dictionary:
	var data := {}
	for i in range(Combat.STATE_FIELDS.size()):
		data[String(Combat.STATE_FIELDS[i])] = saved[i]
	var input_at := Fighter.STATE_FIELDS.find(&"input")
	var fighters: Array = []
	for fighter_save: Array in saved[Combat.STATE_FIELDS.find(&"fighters")]:
		var named := {}
		for i in range(Fighter.STATE_FIELDS.size()):
			named[String(Fighter.STATE_FIELDS[i])] = fighter_save[i]
		var input := {}
		for i in range(Commands.STATE_FIELDS.size()):
			input[String(Commands.STATE_FIELDS[i])] = fighter_save[input_at][i]
		named.input = input
		fighters.append(named)
	data.fighters = fighters
	return data

func stats() -> Dictionary:
	return {"frame": frame, "confirmed": confirmed_frame(), "rollbacks": rollbacks,
		"replayed": replayed_frames, "longest": longest_rollback, "stalls": stalls, "holds": holds,
		"lead": snappedf(lead(), 0.01), "desync": desync_frame}
