extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const Haku = preload("res://scripts/ui/hakuboku_menu.gd")
const HomeBar = preload("res://scripts/ui/home_bar.gd")
const Entry = preload("res://scripts/ui/home_entry.gd")
const ChatPanel = preload("res://scripts/ui/lobby_chat_panel.gd")
## Each poster (GameSettings.HOME_POSTERS): its picture, how much lower it stands (the dawn's sky
## would be lost under the bar, its floor says little), whether it is pale behind the entries (dark
## text, and a solid bar over it) and where the chat stands.
const POSTERS := {
	"snow": {"art": "res://art/ui/title-poster-snow.png", "drop": 0.0, "pale": false, "chat": Rect2(64, 588, 356, 120)},
	"dawn": {"art": "res://art/ui/title-poster.png", "drop": 30.0, "pale": true, "chat": Rect2(64, 588, 312, 120)},
}
## Each poster tab's entries: id and name.
const TABS := {
	"solo": [["quick", "快速开始"], ["ladder", "无尽试炼"], ["local", "本地双人"], ["practice", "自由练习"]],
	"online": [["match", "天梯匹配"], ["room", "自定义房间"]],
}
const AT := Vector2(48, 168)
const GAP := 16.0
## What a press on 天梯匹配 says without a relay server.
const NO_SERVER_NOTICE := "没有可用的服务器，无法天梯匹配"
## How far the chat rises while the player types (short of the last entry of 单机).
const CHAT_LIFT := 96.0
## The snowy station's falling snow, far to near: flake count, radius, fall speed (px/s), sway (px), alpha.
const SNOW := [[56, 0.9, 22.0, 10.0, 0.42], [30, 1.7, 40.0, 16.0, 0.5], [7, 4.2, 82.0, 26.0, 0.22]]

static var remembered_tab := "solo"
static var remembered := {"solo": 0, "online": 0}

var menu: Control
var app: Node2D
var tab := ""
var entries: Array[Entry] = []
var bar: HomeBar
var chat: ChatPanel
var motes: Node2D
## The poster is pale behind the entries (POSTERS).
var pale := false
## Seconds since the entries came (negative while a transition holds them), and the snow's clock.
var time := 0.0
var drift := 0.0

func build(owner: Control) -> void:
	menu = owner
	app = menu.app
	name = "Home"
	size = Vector2(1280, 720)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shown: Dictionary = POSTERS[app.settings.home_poster]
	pale = shown.pale
	menu.on_paper = Haku.active() and pale
	var poster: TextureRect = menu.texture(load(shown.art), Rect2(0, shown.drop, 1280, 720))
	poster.name = "HomePoster"
	poster.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	menu.paint(Rect2(0, 0, 1280, 720), _shade)
	motes = Node2D.new()
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	motes.material = additive
	motes.draw.connect(_draw_motes if pale else _draw_snow)
	menu.add_child(motes)
	# The chat under the entries: what darkens behind it as it rises must not veil them.
	chat = ChatPanel.new()
	chat.on_poster = true
	menu.add_child(chat)
	chat.home = lit_entry
	chat.build(app, shown.chat, CHAT_LIFT)
	menu.add_child(self)
	tab = remembered_tab
	_build_entries()
	bar = HomeBar.new()
	bar.build(menu, tab, true, pale)
	menu.reveal()
	_link()
	menu.take_focus(lit_entry())

## Holds the entries back while the screen transition covers them (MenuView.reveal()).
func hold_entry(delay: float) -> void:
	time = minf(time, 0.0) - delay

## Opens the poster tab `next` (its bar tab, Q / E, ← / →; or a page over the screen closing onto it).
func open(next: String) -> void:
	if next != tab:
		tab = next
		remembered_tab = next
		bar.mark_tab(tab)
		time = 0.0
		_build_entries()
		_link()
		app.home_tab_opened()
	menu.take_focus(lit_entry())

func _build_entries() -> void:
	for entry in entries:
		menu.actions.erase(str(entry.name))
		remove_child(entry)
		entry.queue_free()
	entries.clear()
	var at := AT
	for row: Array in TABS[tab]:
		var entry := Entry.new()
		entry.screen = self
		entry.key = row[0]
		entry.index = entries.size()
		entry.name = "home_" + entry.key
		entry.text = row[1]
		entry.font = menu.catalog.title_font
		entry.pressed.connect(_activate.bind(entry))
		entry.focus_entered.connect(_focused.bind(entry))
		entry.focus_entered.connect(menu._focus_cue)
		entry.position = at
		entry.size = Entry.SIZE
		at.y += Entry.SIZE.y + GAP
		entries.append(entry)
		add_child(entry)
		menu.actions[str(entry.name)] = entry
	_sync()

## Up and down go round the entries; ← / → turn the tabs (home_entry.gd).
func _link() -> void:
	for i in range(entries.size()):
		var entry := entries[i]
		for side: Array in [["top", -1], ["bottom", 1]]:
			entry.set("focus_neighbor_" + side[0], entry.get_path_to(entries[posmod(i + int(side[1]), entries.size())]))
		entry.focus_previous = entry.focus_neighbor_top
		entry.focus_next = entry.focus_neighbor_bottom
		entry.focus_neighbor_left = entry.get_path_to(entry)
		entry.focus_neighbor_right = entry.get_path_to(entry)

func _focused(entry: Entry) -> void:
	remembered[tab] = entry.index

## The entry that is lit, or was last.
func lit_entry() -> Control:
	return entries[clampi(remembered[tab], 0, entries.size() - 1)]

func _process(delta: float) -> void:
	time += delta
	drift += delta
	motes.queue_redraw()
	_sync()

# --- The entries -------------------------------------------------------------------------------

## 天梯匹配 as matching stands: its name, whether there is a server, and whether someone else is
## searching now (the fast poll of main.lobby_activity; this game's own search says 取消匹配).
func _sync() -> void:
	if tab != "online":
		return
	var served: bool = not app.relay_server().is_empty()
	for entry in entries:
		if entry.key == "match":
			var label := "取消匹配" if app.matchmaker.queued() else "天梯匹配"
			if entry.text != label or entry.closed == served:
				entry.text = label
				entry.closed = not served
				entry.queue_redraw()
			entry.live = served and not app.matchmaker.queued() and int(app.lobby_activity.get("searching", 0)) > 0

func _activate(entry: Entry) -> void:
	remembered[tab] = entry.index
	if entry.closed:
		# No cue: a press that does nothing stays silent.
		app.say(NO_SERVER_NOTICE, true)
		return
	if entry.key == "match" and app.matchmaker.queued():
		app.sound.ui("ui.back")
		app.stop_matching()
		return
	app.sound.ui("ui.confirm")
	match entry.key:
		"quick":
			app.choose_mode("cpu")
		"ladder":
			if app.arcade_waiting() != null:
				app.open_arcade_menu()
			else:
				app.start_arcade()
		"local", "practice":
			app.choose_mode(entry.key)
		"match":
			app.start_matching()
		"room":
			app.enter_online()

# --- The poster --------------------------------------------------------------------------------

## The poster darkens where the entries and the chat stand: the station's snowy trees on the left, and
## the foot of the dawn's landscape, which deepens as a lens would see it.
func _shade(canvas: Control) -> void:
	if pale:
		Kit.shade(canvas, Rect2(0, 470, 1280, 250), Haku.DUSK, func(u: float, v: float) -> float:
			return 0.8 * smoothstep(0.0, 0.72, v) * (1.0 - 0.62 * smoothstep(0.22, 0.62, u)), 24, 24)
		return
	Kit.shade(canvas, Rect2(0, 60, 620, 660), Kit.INK_900, func(u: float, v: float) -> float:
		return 0.72 * (1.0 - smoothstep(0.4, 1.0, u)) * smoothstep(0.0, 0.3, v))
	Kit.shade(canvas, Rect2(0, 600, 640, 120), Kit.INK_900, func(u: float, v: float) -> float:
		return 0.6 * smoothstep(0.0, 1.0, v) * (1.0 - smoothstep(0.35, 1.0, u)), 16)

## The dawn poster: dust catching the light, slow, warm motes rising off the mirrored floor.
## They fade out above the mountain line, where the pale sky would turn them to specks.
func _draw_motes() -> void:
	for i in range(24):
		var phase := i * 2.399
		var y := 740.0 - fposmod(drift * (6.0 + (i % 5) * 2.5) + i * 53.0, 440.0)
		var x := fposmod(40.0 + i * 197.3 + drift * 5.0 + sin(drift * 0.4 + phase) * 22.0, 1320.0) - 20.0
		var life := sin(clampf((y - 320.0) / 400.0, 0, 1) * PI)
		var twinkle := 0.6 + 0.4 * sin(drift * 1.7 + phase * 2.0)
		var color := Color(1.0, 0.9, 0.7, 0.42 * twinkle * life)
		motes.draw_circle(Vector2(x, y), 4.5 + (i % 3) * 1.2, Color(color, color.a * 0.22), true, -1, true)
		motes.draw_circle(Vector2(x, y), 1.2 + (i % 3) * 0.45, color, true, -1, true)

## The snowy station: snow falling over it at three depths: fine far flakes, mid flakes and a
## few large soft ones close to the lens, the nearer falling faster and drifting further on the
## wind. Every flake is a pure function of drift.
func _draw_snow() -> void:
	var n := 0
	for layer: Array in SNOW:
		var radius: float = layer[1]
		var fall: float = layer[2]
		var sway: float = layer[3]
		var alpha: float = layer[4]
		for i in range(int(layer[0])):
			var k := float(n)
			n += 1
			var phase := k * 2.399
			var speed := fall * (0.8 + 0.4 * fposmod(k * 0.618, 1.0))
			var y := fposmod(k * 97.31 + drift * speed, 760.0) - 20.0
			var x := fposmod(k * 211.7 - drift * speed * 0.18 + sin(drift * 0.7 + phase) * sway, 1320.0) - 20.0
			var r := radius * (0.8 + 0.4 * fposmod(k * 0.381, 1.0))
			var color := Color(0.9, 0.94, 1.0, alpha * (0.75 + 0.25 * sin(drift * 1.3 + phase)))
			motes.draw_circle(Vector2(x, y), r * (1.8 if r > 3.0 else 2.2), Color(color, color.a * (0.35 if r > 3.0 else 0.18)), true, -1, true)
			motes.draw_circle(Vector2(x, y), r, color, true, -1, true)
