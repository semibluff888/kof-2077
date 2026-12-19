extends Control
## Shared by the battle footer and the system layer's pre-fight freeze.
const Kit = preload("res://scripts/ui/kit.gd")
const DuelButton = preload("res://scripts/ui/duel_button.gd")
const FADE_SECONDS := 0.16

var app: Node2D
var for_room := false
var leave: DuelButton
var syncing := false
var elapsed := 0.0
var title: String:
	get:
		return "正在同步" if syncing else "正在重连"
var seconds: String:
	get:
		return str(int(elapsed))

func _init() -> void:
	name = "RecoveryOverlay"
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	visible = false

func _ready() -> void:
	if not for_room:
		return
	mouse_filter = Control.MOUSE_FILTER_STOP
	leave = DuelButton.new()
	leave.name = "LeaveRoom"
	leave.hotkey = "Esc"
	leave.battle_style = true
	leave.focus_mode = Control.FOCUS_NONE
	leave.follows_mouse = false
	leave.position = Vector2(535, 494)
	leave.size = Vector2(210, 46)
	leave.add_theme_font_override("font", app.catalog.body_font)
	leave.add_theme_font_size_override("font_size", 18)
	leave.pressed.connect(func():
		if app.online != null and app.online.room_frozen():
			app.online_leave_room())
	add_child(leave)

## Hide on the first live frame, even if the pause was shorter than the fade.
func refresh() -> void:
	var session = app.online
	if session == null or session.state != "joined" or not (session.room_frozen() if for_room else session.playing and session.syncing):
		visible = false
		return
	syncing = app.online_status() == "syncing"
	if for_room:
		leave.text = "返回主菜单" if session.kind == "random" else "离开房间"
	elapsed = session.recovery_ms() / 1000.0
	modulate.a = Kit.ease_out(elapsed / FADE_SECONDS)
	visible = true
	queue_redraw()

func _draw() -> void:
	var center := size * 0.5
	var accent := Kit.GUARD if syncing else Kit.GOLD
	var light := Color("d2f7ff") if syncing else Kit.GOLD_HI
	draw_rect(Rect2(Vector2.ZERO, size), Color(Kit.INK_900, 0.58))
	_draw_header(center + Vector2(0, -58), accent, light)
	Kit.tracked(self, app.catalog.display_font, title, center + Vector2(0, 38), 56, Kit.PAPER, 7, 1, 3)
	Kit.text_aligned(self, app.catalog.numeric_font, seconds, center + Vector2(0, 92), 32, light, 1, 2)

func _draw_header(crest: Vector2, accent: Color, light: Color) -> void:
	var t := fposmod(elapsed / 1.8, 1.0)
	var strength := sin(PI * t)
	for side in [-1.0, 1.0]:
		var axis := Vector2(side, 0)
		Kit.rule_out(self, crest + axis * 33, crest + axis * 321, Color(accent, 0.87), 1.4)
		Kit.rule_out(self, crest + axis * 60 + Vector2(0, 4), crest + axis * 194 + Vector2(0, 4), Color(accent, 0.42))
		Kit.diamond(self, crest + axis * 48, 4.5, accent)
		# Glints repeat independently of the recovery timeout.
		var point := crest + axis * lerpf(259.0, 48.0, t)
		Kit.rule_out(self, point, point + axis * 52, Color(light, strength), 2.0)
		Kit.glow(self, point, 13, Color(accent, strength * 0.74))
		Kit.diamond(self, point, 2.8, Color(light, strength))
	Kit.glow(self, crest, 55, Color(accent, 0.32))
	Kit.tsuba(self, crest, 32, accent)
	for i in range(2):
		var angle := elapsed * 2.4 + PI * i
		draw_arc(crest, 36, angle - 1.35, angle, 32, Color(light, 0.9), 2.0, true)
		Kit.diamond(self, crest + Vector2.from_angle(angle) * 36, 3.0, light)
	if syncing:
		for side in [-1.0, 1.0]:
			var x: float = side * (7.0 + 4.0 * Kit.wave(elapsed, 5.0))
			Kit.diamond(self, crest + Vector2(x, 0), 11, light, false, 2.5)
	else:
		var base := crest + Vector2(0, 11)
		draw_circle(base, 3.0, light, true, -1, true)
		for i in range(3):
			var wave := Kit.wave(elapsed - i * 0.18, 5.0)
			draw_arc(base, 8.5 + i * 6.5, -PI * 0.76, -PI * 0.24, 32, Color(light, 0.38 + 0.62 * wave), 3.0, true)
