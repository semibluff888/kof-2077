extends RefCounted

const NEUTRAL := 0
const CONFLICT := 3

static func encode(command: Dictionary) -> int:
	var x := clampi(int(command.get("x", 0)), -1, 1)
	var y := clampi(int(command.get("y", 0)), -1, 1)
	var x_bits := 0
	if command.get("direction_conflict", false) and x == 0:
		x_bits = CONFLICT
	elif x == 1:
		x_bits = 1
	elif x == -1:
		x_bits = 2
	var y_bits := 1 if y == 1 else (2 if y == -1 else 0)
	return x_bits | (y_bits << 2) | ((int(command.get("buttons", 0)) & 15) << 4)

## The command a byte stands for; an invalid byte (y bits 3, or out of range) is neutral.
static func decode(byte: int) -> Dictionary:
	if not valid(byte):
		return {"x": 0, "y": 0, "buttons": 0}
	var x_bits := byte & 3
	var y_bits := (byte >> 2) & 3
	var command := {"x": [0, 1, -1, 0][x_bits], "y": [0, 1, -1][y_bits], "buttons": (byte >> 4) & 15}
	if x_bits == CONFLICT:
		command.direction_conflict = true
	return command

static func valid(byte: int) -> bool:
	return byte >= 0 and byte <= 255 and (byte >> 2) & 3 != 3

## The command as both machines will see it.
static func canonical(command: Dictionary) -> Dictionary:
	return decode(encode(command))
