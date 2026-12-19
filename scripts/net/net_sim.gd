extends Node

const OnlineSession = preload("res://scripts/net/online_session.gd")
const Loopback = preload("res://scripts/net/loopback_link.gd")
const Combat = preload("res://scripts/combat.gd")
const AI = preload("res://scripts/ai_controller.gd")
## How long both sides talk before the match is offered (the round trip is measured by then).
const SETTLE_MS := 1200.0

var game: Node
var wire: Loopback
var peer: OnlineSession
var peer_model := Combat.new()
var peer_ai: AI
var peer_round := 0
var line_ups: Array = [["tanjiro"], ["akaza"]]
var stage := ""
var joined_at := -1.0
var offered := false
## The match whose start and end were printed last.
var started_match := -1
var ended_match := -1
var overlay: Label

func _ready() -> void:
	game = get_parent()
	# A simulated match is nobody's online match: what it leaves in the records stays in memory.
	game.records_path = ""
	var options := _options(OS.get_cmdline_user_args())
	var network: PackedStringArray = str(options.get("net-sim", "0")).split(",")
	var round_trip := maxf(0.0, network[0].to_float())
	var jitter := maxf(0.0, network[1].to_float()) if network.size() > 1 else 0.0
	var loss := clampf(network[2].to_float() / 100.0, 0.0, 0.9) if network.size() > 2 else 0.0
	var seed_value := int(str(options.get("net-sim-seed", "1")).to_int())
	wire = Loopback.new(seed_value, round_trip * 0.5, jitter, loss)
	wire.clock = func() -> float: return float(Time.get_ticks_msec())
	peer_ai = AI.new(seed_value + 700)
	if options.has("net-sim-chars"):
		var ids: PackedStringArray = str(options["net-sim-chars"]).split(",", false)
		if ids.size() == 6:
			line_ups = [Array(ids.slice(0, 3)), Array(ids.slice(3, 6))]
		elif ids.size() == 2:
			line_ups = [[ids[0]], [ids[1]]]
	stage = str(options.get("net-sim-stage", game.stage_id))
	var game_hosts := str(options.get("net-sim-slot", "1")) != "2"
	var mine := OnlineSession.new()
	peer = OnlineSession.new()
	# The host's room rules: the game's settings, with the command line's input delay.
	var hosting: OnlineSession = mine if game_hosts else peer
	hosting.rules = game.online_rules()
	hosting.rules.online_delay = clampi(int(str(options.get("net-sim-delay", "-1")).to_int()), -1, OnlineSession.MAX_DELAY)
	peer.name = "NetSimPeer"
	add_child(peer)
	peer.message.connect(_on_peer_message)
	if game_hosts:
		mine.host(wire.end(0))
		peer.join(wire.end(1))
	else:
		peer.host(wire.end(1))
		mine.join(wire.end(0))
	game.begin_online(mine)
	var layer := CanvasLayer.new()
	layer.layer = 90
	add_child(layer)
	overlay = Label.new()
	overlay.position = Vector2(16, 96)
	overlay.add_theme_font_size_override("font_size", 15)
	overlay.add_theme_color_override("font_outline_color", Color.BLACK)
	overlay.add_theme_constant_override("outline_size", 5)
	layer.add_child(overlay)
	print("NET SIM: round trip %d ms, jitter %d ms, loss %d%%, game is P%d" % [round_trip, jitter, roundi(loss * 100.0), 1 if game_hosts else 2])

static func _options(args: PackedStringArray) -> Dictionary:
	var result := {}
	for arg in args:
		if arg.begins_with("--net-sim") and arg.contains("="):
			result[arg.get_slice("=", 0).trim_prefix("--")] = arg.get_slice("=", 1)
	return result

func _physics_process(_delta: float) -> void:
	peer.poll()
	var mine: OnlineSession = game.online
	if mine == null:
		return
	if not offered and peer.state == "joined" and mine.state == "joined":
		if joined_at < 0.0:
			joined_at = float(Time.get_ticks_msec())
		elif float(Time.get_ticks_msec()) - joined_at >= SETTLE_MS:
			offered = true
			_offer()
	if peer.playing and peer.rollback != null:
		if peer_model.round_number != peer_round:
			peer_round = peer_model.round_number
			peer_ai.reset()
		var me = peer_model.fighters[peer.local_slot]
		var other = peer_model.fighters[1 - peer.local_slot]
		peer.battle_tick(peer_ai.command(me.observable(), other.observable()))
	if mine.playing and mine.match_id != started_match:
		started_match = mine.match_id
		print("NET SIM: match %d started, input delay %d, ping %d ms" % [mine.match_id, mine.rollback.delay, roundi(maxf(0.0, mine.rtt_ms))])
	if game.screen == "result" and mine.rollback != null and mine.match_id != ended_match:
		ended_match = mine.match_id
		print("NET SIM: match %d over, %s" % [mine.match_id, mine.rollback.stats()])
	overlay.visible = game.view.debug_boxes and game.screen == "battle"
	if overlay.visible:
		overlay.text = _numbers(mine)

## The host offers the match: the game through its own start, or the peer from here.
func _offer() -> void:
	if game.online.is_host():
		game.host_online_match(line_ups, stage)
	else:
		var config: Dictionary = peer.offer_match(game.online_match_config(line_ups, stage))
		_peer_start(config)

func _on_peer_message(data: Dictionary) -> void:
	match str(data.t):
		"match_config":
			if OnlineSession.valid_config(data, game.catalog):
				_peer_start(data)
		"rematch_vote":
			# The game voted for 再来一场 (online_flow.gd): the peer wants one too.
			if int(data.get("flow", -1)) != peer.flow:
				return
			if peer.is_host():
				_peer_start(peer.offer_match(game.online_match_config(line_ups, stage)))
			else:
				peer.send_message({"t": "rematch_vote", "flow": peer.flow})

func _peer_start(config: Dictionary) -> void:
	OnlineSession.configure_model(peer_model, config)
	peer_round = peer_model.round_number
	peer_ai.reset()
	peer.ready_match(peer_model, config)

func _numbers(mine: OnlineSession) -> String:
	if mine.rollback == null:
		return "net-sim: waiting for the match"
	var stats: Dictionary = mine.rollback.stats()
	var average := float(stats.replayed) / maxf(1.0, float(stats.rollbacks))
	return "ping %d ms  delay %d  frame %d (confirmed %d)\nrollbacks %d  avg %.1f  longest %d  stalls %d  holds %d  lead %+.2f\nsent %d  lost %d" % [
		roundi(maxf(0.0, mine.rtt_ms)), mine.rollback.delay, stats.frame, stats.confirmed, stats.rollbacks, average,
		stats.longest, stats.stalls, stats.holds, stats.lead, wire.sent, wire.lost]
