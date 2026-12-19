extends RefCounted
const LOOKS := {
	"kinbyobu": preload("res://scripts/ui/styles/kinbyobu_look.gd"),
	"hakuboku": preload("res://scripts/ui/styles/hakuboku_look.gd"),
}
static var current: String = "kinbyobu"
static var _cards := {}

## Switches to look `name` (an unknown name keeps the current one).
static func use(name: String) -> void:
	if LOOKS.has(name):
		current = name

static func look() -> GDScript:
	return LOOKS[current]

## The baked portrait card of `id` in the current look (art/ui/cards/<look>/<id>[-awakened].png);
## null when it has none (the caller falls back to the avatar).
static func card(id: String, awakened: bool = false) -> Texture2D:
	var key := "%s/%s%s" % [current, id, "-awakened" if awakened else ""]
	if not _cards.has(key):
		var path := "res://art/ui/cards/%s.png" % key
		_cards[key] = load(path) if ResourceLoader.exists(path) else null
	return _cards[key]
