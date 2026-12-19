extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const NetSignal = preload("res://scripts/ui/net_signal.gd")
const WARNINGS := {"waiting": "等待对手…", "unstable": "连接不稳定", "recovering": "正在重新连接…", "syncing": "正在同步对局…"}

var app: Node2D
## Shows the round trip to the relay server until the other player is in (the system layer's).
var server: bool = false
var font_size: int = 15
## Whether the screen under it is 破墨宿命's paper (its colours then), asked as it draws.
var paper := Callable()
## The grade shown, kept for the hysteresis (NetSignal.grade).
var held: int = 0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE

## What it shows now: [lit bars, label] (0 bars and a warning's text when the match waits or the
## peer has gone quiet), [lit bars, label, "server"] for the round trip to the relay server (0 bars
## and what the way to it is doing while there is none), or [] for nothing.
func reading() -> Array:
	var session = app.online if app != null else null
	if session == null or session.state != "joined":
		var rtt := server_rtt()
		if rtt < 0.0:
			held = 0
			if server_wanted() and (session == null or session.is_host()):
				var words := server_state()
				return [0, words if not words.is_empty() else "--ms", "server"]
			return []
		held = NetSignal.grade(rtt, held)
		return [held, NetSignal.text(rtt), "server"]
	var status: String = app.online_status()
	if WARNINGS.has(status):
		return [0, WARNINGS[status]]
	if session.rtt_ms < 0.0:
		return []
	held = NetSignal.grade(session.rtt_ms, held)
	return [held, NetSignal.text(session.rtt_ms)]

## The round trip to the relay server it would show (-1: none): on the online page, before the
## other player is in, when it is known.
func server_rtt() -> float:
	if not server_wanted():
		return -1.0
	var session = app.online
	if session == null:
		return app.server_rtt_ms
	# The relay keeps its previous estimate across retries. Never present it
	# as a live reading when the host cannot get or refresh its room code.
	if session.relay != null and session.is_host() and (session.relay.phase != "ready" or session.relay.recovering):
		return -1.0
	return session.relay.server_rtt_ms if session.relay != null else -1.0

## Why there is no reading, on the room list or while hosting by code ("" with one).
func server_state() -> String:
	if not server_wanted():
		return ""
	if app.online == null:
		match app.rooms_state:
			"", "loading":
				return "正在连接服务器…"
			"ok":
				return "正在获取延迟…" if app.server_rtt_ms < 0.0 else ""
			"server_version":
				return "服务器版本不同，请更新游戏"
			"too_many":
				return "刷新太频繁，请稍后再试"
		return "正在重新连接服务器…"
	if not app.online.is_host():
		return ""
	var relay = app.online.relay
	if relay.recovering and relay.error.is_empty():
		return "正在重新连接服务器…"
	match relay.phase:
		"offline":
			if relay.error == "server_version":
				return "服务器版本不同，请更新游戏"
			return "服务器繁忙，正在重试…" if relay.error == "busy" else "正在重新连接服务器…"
		"failed":
			return "无法连接服务器"
		"ready":
			return "正在获取延迟…" if relay.server_rtt_ms < 0.0 else ""
	return "正在连接服务器…"

## Whether the way to the server is in trouble (its words red), not just on its way.
func server_trouble() -> bool:
	if not server_wanted():
		return false
	if app.online == null:
		return app.rooms_state not in ["", "loading", "ok"]
	return app.online.is_host() and app.online.relay.phase in ["offline", "failed"]

## Whether the server's round trip belongs here: the system layer's badge, on the online page,
## with a relay server and nobody in the room with us (a room by address has no relay client:
## nothing).
func server_wanted() -> bool:
	if not server or app == null or app.screen != "online" or app.bot_room != null or app.relay_server().is_empty():
		return false
	var session = app.online
	return session == null or (session.state != "joined" and session.relay != null)

## Whether it shows anything (a warning counts).
func showing() -> bool:
	return not reading().is_empty()

## Whether it shows the server's round trip rather than the other player's.
func showing_server() -> bool:
	var now := reading()
	return now.size() > 2

## Whether it shows a warning (the footer keeps it up while the HUD is out).
func warning() -> bool:
	var now := reading()
	return now.size() == 2 and int(now[0]) == 0

func _process(_delta: float) -> void:
	queue_redraw()

func _draw() -> void:
	var now := reading()
	if now.is_empty():
		return
	var lit: int = now[0]
	var label: String = now[1]
	var font: Font = app.catalog.numeric_font if lit > 0 or label == "--ms" else app.catalog.body_font
	var on_paper: bool = paper.is_valid() and bool(paper.call())
	var baseline := roundf((size.y + font.get_ascent(font_size) - font.get_descent(font_size)) * 0.5)
	NetSignal.draw(self, Vector2(0.0, baseline), lit, label, font, font_size, on_paper, 1.0, 0 if on_paper else 3,
		lit == 0 and now.size() > 2 and not server_trouble())
