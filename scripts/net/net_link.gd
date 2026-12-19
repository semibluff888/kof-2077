extends RefCounted

func send(_packet: PackedByteArray) -> void:
	pass

func poll() -> Array[PackedByteArray]:
	return []

func close() -> void:
	pass
