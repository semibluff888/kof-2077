extends RefCounted
# Explicit command-line check for packaged builds: KOF2077.exe --headless -- --verify-release
## Every shipped map, in select order (roster_order).
const STAGE_IDS := ["entertainment_district", "corps_courtyard", "infinity_castle", "eden_academy", "night_city", "the_wall", "natagumo_mountain"]
## The stage practice is fought on (never on the stage screen).
const PRACTICE_STAGE := "practice_dojo"
static func run(game: Node) -> void:
	var failures: Array[String] = []
	# Match the silent scripted tests; an immediate headless exit must not leave
	# an Ogg playback queued on the audio server after the scene has been freed.
	game.music.enabled = false
	game.sound.muted = true
	const Avatars = preload("res://scripts/ui/rank_art.gd")
	var seen := {}
	for id: String in Avatars.ids:
		var face := Avatars.face(id)
		if face == null or face.get_width() != face.get_height() or seen.has(id):
			failures.append("Invalid profile portrait: " + id)
		seen[id] = true
	if seen.size() < 117:
		failures.append("Expected the full profile portrait library")
	print("PROFILE PORTRAITS: %d" % seen.size())
	var catalog = game.catalog
	if catalog.characters.size() != 8 or catalog.stages.keys() != STAGE_IDS:
		failures.append("Expected eight playable characters and the ordered stages " + str(STAGE_IDS))
	for id in catalog.characters:
		var visual = catalog.characters[id]
		visual.load_local_assets()
		if not visual.art_ready or not visual.missing_clips().is_empty():
			failures.append("Character assets missing: " + id)
		for clip in visual.clip_metadata:
			if visual.frames.get_frame_count(clip) != visual.clip_metadata[clip].frames.size():
				failures.append("Animation frames missing: " + id + "/" + clip)
		if visual.awakening_frames != null:
			failures.append_array(awakening_frame_errors(visual))
			if visual.awakening_frames.get_frame_count(visual.awakening.start_clip) != 6:
				failures.append("Awakening activation frames missing: " + id)
		# Akaza's, Inosuke's, Yor's and Lucy's awakenings are drawn by their rebuilt effects, without the fx layers.
		var awakening_art: Array = [] if id == "akaza" else (["portrait"] if id in ["inosuke", "yor", "lucy", "claude"] else ["portrait","fx-aura","fx-wisp","fx-sweep","fx-burst"])
		for asset in awakening_art:
			if not ResourceLoader.exists("res://art/characters/%s/awakening/%s.png" % [id,asset]):
				failures.append("Packaged awakening artwork missing: " + id + "/" + asset)
		visual.release_combat_assets()
		# Select-screen showcase: stacked-alpha clip, poster and band layout from the PCK.
		if not visual.select_video is VideoStream or visual.select_poster == null or int(visual.select_layout.get("frames", 0)) <= 0:
			failures.append("Packaged select video missing: " + id)
		var model = game.Combat.new()
		model.new_match(id,id)
		model.phase = "fight"
		model.fighters[0].meter = 300
		for tick in range(3): model.step([{"buttons":6} if tick == 0 else game.Combat.neutral(),game.Combat.neutral()])
		if model.fighters[0].awakening_ticks != 600 or model.fighters[0].meter != 100 or model.super_freeze != 12:
			failures.append("Packaged awakening input/resource failure: " + id)
		for tick in range(30): model.step([game.Combat.neutral(),game.Combat.neutral()])
		if model.fighters[0].awakening_ticks != 582 or model.fighters[0].awakening_startup != 0:
			failures.append("Packaged awakening timing failure: " + id)
	# The characters the select screen only shows: their cards in both looks and their portrait.
	for id in catalog.teasers:
		var teaser = catalog.teasers[id]
		if teaser.portrait == null or not ["kinbyobu", "hakuboku"].all(func(look: String) -> bool:
				return ResourceLoader.exists("res://art/ui/cards/%s/%s.png" % [look, teaser.card_id])):
			failures.append("Teaser artwork missing: " + id)
	if catalog.teasers.keys() != ["nezuko_demon"]:
		failures.append("Expected the select screen's teaser")
	for id in catalog.stages:
		var stage = catalog.stages[id]
		stage.load_local_assets()
		# Background life (stage_ambient.gd) must load from the PCK wherever a stage ships it.
		if FileAccess.file_exists(stage.asset_directory + "ambient.json") and (stage.ambient == null or not stage.ambient.ready):
			failures.append("Stage background life missing: " + id)
		if not stage.art_ready or stage.thumbnail == null:
			failures.append("Stage assets missing: " + id)
		stage.release_assets()
	# Practice's own stage (no stage screen, so no thumbnail).
	var practice = catalog.practice_stage
	if practice == null or practice.id != PRACTICE_STAGE:
		failures.append("Practice stage missing: " + PRACTICE_STAGE)
	else:
		practice.load_local_assets()
		if not practice.art_ready or practice.layers.size() != 4:
			failures.append("Stage assets missing: " + PRACTICE_STAGE)
		practice.release_assets()
	if game.screen != "home" or catalog.body_font == null or catalog.title_font == null:
		failures.append("Home screen or fonts did not initialize")
	game.view.cinematic.prepare(["tanjiro", "zenitsu", "nezuko", "akaza", "inosuke", "yor", "lucy", "claude"])
	if game.view.cinematic.has_videos() and game.view.cinematic.available_moves().size() != 10:
		failures.append("Packaged cinematic videos missing")
	if game.view.cinematic.profiles.get("akaza_max", {}).get("video", "") != game.view.cinematic.profiles.get("akaza_super", {}).get("video", ""):
		failures.append("Akaza should share one cinematic for both supers")
	# Validate these rules inside the exported PCK, not only in the source checkout.
	var expected_keys := [
		[KEY_A, KEY_D, KEY_S, KEY_W, KEY_U, KEY_I, KEY_J, KEY_K],
		[KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_KP_5, KEY_KP_6, KEY_KP_2, KEY_KP_3]]
	if OS.has_feature("macos"):
		expected_keys[1] = [KEY_LEFT, KEY_RIGHT, KEY_DOWN, KEY_UP, KEY_7, KEY_8, KEY_9, KEY_0]
	if game.InputRouter.KEYS != expected_keys:
		failures.append("Packaged default keyboard layout is outdated")
	game.set_physics_process(false)
	game.mode = "local"
	game.start_match()
	game.combat.phase = "fight"
	game.combat.remaining = 1800
	game.combat.fighters[0].hp = 400
	game.combat.fighters[1].hp = 0
	game.combat._finish_round()
	# A knockout's outro waits for the fall before the call, so run the scheduled length.
	var outro: int = game.combat.phase_frames
	for n in range(outro): game._physics_process(1.0/60)
	if game.combat.phase != "intro" or game.combat.fighters[0].hp != 550 or game.combat.fighters[1].hp != 1000:
		failures.append("Packaged winner health recovery is incorrect")
	if game.view.hud.trailing != [550.0,1000.0]:
		failures.append("Packaged opening HUD shows false damage")
	game.format = "team"
	game.teams = [["tanjiro", "zenitsu", "nezuko"], ["akaza", "inosuke", "yor"]]
	game.start_match()
	for id: String in game.lineup():
		if not game.catalog.characters[id].art_ready:
			failures.append("Packaged team member art not loaded: " + id)
	game.combat.phase = "fight"
	game.combat.remaining = 1800
	game.combat.fighters[0].hp = 400
	game.combat.fighters[1].hp = 0
	game.combat._finish_round()
	outro = game.combat.phase_frames
	for n in range(outro): game._physics_process(1.0/60)
	var team_model = game.combat
	if team_model.format != "team" or team_model.phase != "intro" or team_model.round_number != 2 or team_model.fighters[1].character != "inosuke" \
			or team_model.fighters[0].hp != 550 or team_model.fighters[1].hp != 1000:
		failures.append("Packaged team match does not hand the round to the next member")
	if game.view.hud.trailing != [550.0,1000.0]:
		failures.append("Packaged team round opens with false damage")
	game.format = "solo"
	game.teams = [[], []]
	failures.append_array(preload("res://scripts/combat_verifier.gd").new().run(not OS.has_feature("editor")))
	var relay: String = preload("res://scripts/net/relay_client.gd").SERVER
	print("RELEASE VERSION: ", ProjectSettings.get_setting("application/config/version"))
	print("RELEASE TRACE: ", "on" if ProjectSettings.get_setting("application/config/net_diagnostics", false) else "off")
	if OS.get_user_data_dir().get_file() == "KOF2077-NetPreview":
		print("RELEASE PROFILE: isolated")
	print("RELEASE RELAY: %s" % ("none" if relay.is_empty() else relay.sha256_text().left(12)))
	for failure in failures:
		printerr("FAIL: ", failure)
	print("RELEASE SMOKE: %d failed" % failures.size())
	var tree := game.get_tree()
	game.sound.reset_audio()
	game.queue_free()
	await tree.process_frame
	await tree.process_frame
	tree.quit(0 if failures.is_empty() else 1)

static func awakening_frame_errors(visual: Resource) -> Array[String]:
	var failures: Array[String] = []
	for clip: String in visual.frames.get_animation_names():
		if not visual.awakening_metadata.has(clip):
			failures.append("Awakening animation metadata missing: " + visual.character_id + "/" + clip)
	for clip: String in visual.awakening_metadata:
		var expected: int = visual.awakening_metadata[clip].get("frames", []).size()
		if expected == 0 or not visual.awakening_frames.has_animation(clip) or visual.awakening_frames.get_frame_count(clip) != expected:
			failures.append("Awakening animation frames missing: " + visual.character_id + "/" + clip)
	return failures
