extends RefCounted

const Combat = preload("res://scripts/combat.gd")
const Verifier = preload("res://scripts/combat_verifier.gd")
const Protocol = preload("res://scripts/net/protocol.gd")

static var _cached := ""

static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))

static func tag() -> PackedByteArray:
	return ("%s\n%s" % [version(), compute()]).sha256_buffer().slice(0, 8)

static func compute() -> String:
	if not _cached.is_empty():
		return _cached
	var parts: Array[String] = [Verifier.resource_snapshot()]
	var model := Combat.new()
	for id: String in model.catalog.characters:
		var definition: Resource = model.catalog.characters[id]
		parts.append("character " + id + " " + _fields(definition))
		if definition.awakening != null:
			parts.append("awakening " + id + " " + _fields(definition.awakening))
	var trails: Array[String] = []
	for id: String in model.moves:
		var presentation: Resource = model.moves[id].presentation
		trails.append("%s=%s" % [id, var_to_str(presentation.trail_lifetime if presentation != null else 0.0)])
	trails.sort()
	parts.append("trails " + ",".join(trails))
	parts.append("model %d protocol %d" % [Combat.MODEL_REVISION, Protocol.VERSION])
	_cached = "\n".join(parts).sha256_text()
	return _cached

## A resource's stored fields as text, resources inside it by their id.
static func _fields(owner: Resource) -> String:
	var fields: Array[String] = []
	for property in owner.get_property_list():
		if int(property.usage) & PROPERTY_USAGE_STORAGE == 0 or property.name in ["script", "resource_path", "resource_name", "resource_local_to_scene"]:
			continue
		fields.append("%s=%s" % [property.name, var_to_str(_plain(owner.get(property.name)))])
	return ";".join(fields)

static func _plain(value: Variant) -> Variant:
	if value is Resource:
		return str(value.get("id")) if value.get("id") != null else value.resource_path
	if value is Dictionary:
		var copy := {}
		for key in value:
			copy[key] = _plain(value[key])
		return copy
	if value is Array:
		return value.map(func(item: Variant) -> Variant: return _plain(item))
	return value
