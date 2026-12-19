extends Control
const Kit = preload("res://scripts/ui/kit.gd")
const LENGTH := 0.16
var page: Texture2D
var time := 0.0

func _init(shot: Texture2D) -> void:
	page = shot
	name = "TabFade"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 720)
	z_index = 5

func _process(delta: float) -> void:
	time += delta
	if time >= LENGTH:
		queue_free()
	queue_redraw()

func _draw() -> void:
	draw_texture_rect(page, Rect2(Vector2.ZERO, size), false, Color(1, 1, 1, 1.0 - Kit.ease_out(time / LENGTH)))
