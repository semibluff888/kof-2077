extends SceneTree
const Replay = preload("res://scripts/net/match_replay.gd")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	quit(Replay.run(OS.get_cmdline_user_args()))
