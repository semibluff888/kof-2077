extends ColorRect
## The result screen opens out of the black the match closed on (round_flow.gd CURTAIN_*; the
## battle's bars met over the last winner display or over the finale's paper): black for
## CURTAIN_DARK ticks, a gold hairline drawn across the middle, then the black splits along
## it, up and down. It only paints over the new screen, lets input through and frees itself.
## Real time, like the menus. The battle's scene change (world_view.gd) uses the same paint().
const Kit = preload("res://scripts/ui/kit.gd")
const Flow = preload("res://scripts/round_flow.gd")
const SHADER = preload("res://scripts/presentation/round_curtain.gdshader")
const DURATION := Flow.CURTAIN_OPEN / 60.0

var time: float = 0.0

## The scene change's material, in the UI's ink and gold, on round_flow.gd's timing.
static func paint() -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = SHADER
	material.set_shader_parameter("ink", Kit.INK_900)
	material.set_shader_parameter("gold", Kit.GOLD)
	material.set_shader_parameter("rows", float(Flow.CURTAIN_ROWS))
	material.set_shader_parameter("stagger", Flow.CURTAIN_STAGGER)
	material.set_shader_parameter("travel", Flow.CURTAIN_TRAVEL)
	return material

## The opening `elapsed` ticks in: how much is still black and how far the hairline reaches.
static func opening_state(elapsed: float) -> Dictionary:
	return {"amount": Flow.curtain_open(elapsed), "line": Flow.curtain_line(elapsed), "closing": -1.0}

## The closing bars with `left` ticks to go: how much they cover and the ticks into them.
static func closing_state(left: int) -> Dictionary:
	return {"amount": Flow.curtain_close(left), "line": 0.0, "closing": Flow.curtain_close_ticks(left)}

## Shows a state from opening_state() or closing_state() on a material from paint().
static func present(material: ShaderMaterial, state: Dictionary) -> void:
	material.set_shader_parameter("closing", state.closing)
	material.set_shader_parameter("shut", state.amount)
	material.set_shader_parameter("line", state.line)

func _init() -> void:
	name = "CurtainOpen"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	size = Vector2(1280, 720)
	z_index = 5
	material = paint()
	present(material, opening_state(0.0))

## Seconds from now until the screen's entry motion should start (as the black splits).
func entry_delay() -> float:
	return maxf(0.0, (Flow.CURTAIN_DARK + 2) / 60.0 - time)

## How much of the screen is still black, 0..1.
func amount() -> float:
	return Flow.curtain_open(time * 60.0)

func _process(delta: float) -> void:
	time += delta
	present(material, opening_state(time * 60.0))
	if time >= DURATION:
		queue_free()
