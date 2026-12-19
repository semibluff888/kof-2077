extends Node
## Background preloading for the coming match. The stage screen hands over the resource
## paths that start_match() is about to load (both fighters' atlas pages, the stage tiles,
## the match's sound files); worker threads read and decode them while the player picks a
## stage, so start_match()'s ordinary load() calls find them in the resource cache instead of
## freezing the menu for 1-2 s. A load() that arrives first simply waits for its request.
## References are held until release(), by which time the catalog and the sound bank hold
## their own (or the selection changed and the warmed set is no longer wanted).
##
## Requests are throttled: with the GL Compatibility renderer a decoded texture is uploaded
## on the main thread when its load completes, so only TEXTURES_IN_FLIGHT atlas pages
## (16 MiB each) load at once and the uploads spread over frames instead of stalling one.
##
## Under the headless display server (the tests) textures load on the main thread instead: the
## dummy renderer keeps its textures in a table that is not thread-safe, so a texture a worker
## thread makes while the main thread makes or frees one of its own can fail ("Parameter "t" is
## null" in texture_2d_initialize). Everything else still loads on worker threads there.

const TEXTURES_IN_FLIGHT := 2
const OTHERS_IN_FLIGHT := 8
const TEXTURE_EXTENSIONS := ["png", "jpg", "jpeg", "webp"]

var _queue: Array[String] = []
var _pending: Array[String] = []
var _held: Dictionary = {}
## Requests still in flight at release(): collected when done, then dropped.
var _discard: Dictionary = {}
var _threaded_textures: bool = DisplayServer.get_name() != "headless"

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(false)

## A threaded request must be collected, or the loader keeps its task and the task's token
## leaks at exit: when the game closes (or a test frees it) mid-warm, such as during the
## finale while the result art loads, wait out the requests still in flight.
func _exit_tree() -> void:
	for path in _pending:
		ResourceLoader.load_threaded_get(path)
	_pending.clear()
	_queue.clear()
	_held.clear()
	_discard.clear()
	set_process(false)

## Queues a background load for every path that is not cached, held or queued yet.
func warm(paths: PackedStringArray) -> void:
	for path in paths:
		_discard.erase(path) # wanted again before an earlier release() collected it
		if _held.has(path) or _pending.has(path) or _queue.has(path) or ResourceLoader.has_cached(path):
			continue
		_queue.append(path)
	if _threaded_textures:
		_pump()
	elif not _queue.is_empty():
		# Several warm() calls can share a frame. Only _process spends the
		# synchronous texture budget, so network polls still run between batches.
		set_process(true)

func pending_count() -> int:
	return _queue.size() + _pending.size()

func held_count() -> int:
	return _held.size()

func _process(_delta: float) -> void:
	for index in range(_pending.size() - 1, -1, -1):
		var path := _pending[index]
		var status := ResourceLoader.load_threaded_get_status(path)
		if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			continue
		# Loaded or failed: collect it either way so the loader drops its task.
		var resource: Resource = null
		if status in [ResourceLoader.THREAD_LOAD_LOADED, ResourceLoader.THREAD_LOAD_FAILED]:
			resource = ResourceLoader.load_threaded_get(path)
		if resource != null and not _discard.has(path):
			_held[path] = resource
		_discard.erase(path)
		_pending.remove_at(index)
	_pump()

## Starts queued requests up to the in-flight limits.
func _pump() -> void:
	var textures := 0
	for path in _pending:
		if path.get_extension().to_lower() in TEXTURE_EXTENSIONS:
			textures += 1
	var others := _pending.size() - textures
	var index := 0
	while index < _queue.size() and (textures < TEXTURES_IN_FLIGHT or others < OTHERS_IN_FLIGHT):
		var path := _queue[index]
		var texture: bool = path.get_extension().to_lower() in TEXTURE_EXTENSIONS
		if (texture and textures >= TEXTURES_IN_FLIGHT) or (not texture and others >= OTHERS_IN_FLIGHT):
			index += 1
			continue
		_queue.remove_at(index)
		if ResourceLoader.has_cached(path):
			continue
		if texture and not _threaded_textures:
			textures += 1
			var resource := ResourceLoader.load(path)
			if resource != null:
				_held[path] = resource
			continue
		if ResourceLoader.load_threaded_request(path) != OK:
			continue
		_pending.append(path)
		if texture:
			textures += 1
		else:
			others += 1
	set_process(not _pending.is_empty() or not _queue.is_empty())

## Drops the held references and the requests not started yet; loads still in flight are
## dropped as they finish.
func release() -> void:
	_held.clear()
	_queue.clear()
	for path in _pending:
		_discard[path] = true
