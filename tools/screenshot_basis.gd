extends Node
## Screenshots der Basis mit Räumen, Werk, Bau-Modus und Schacht (Basis-Umbau B8), Forward+/Vulkan:
##   godot --rendering-driver vulkan res://tools/screenshot_basis.tscn [-- --only=<zustand>,...]
## Zustände (DE, 1280x720, nach `build/screenshots/`): `basis_s1_totale` (Halle A, Stufe 1),
## `basis_s1_teleporter` (Eingangsflur), `basis_tuer_zu` (Halle B gesperrt), `basis_tuer_offen`
## (nach dem Freischalten), `basis_s2_totale` bis `basis_s4_totale` (Ausbaustufen),
## `basis_stufenwechsel` (Effekt 0,35 s nach dem Wechsel von Stufe 1 auf 3), `basis_bau_innen`
## (Bau-Modus mit Ghost, Werk in Halle A), `basis_schacht_fall` und `basis_schacht_ankunft`
## (Stämme am Schacht im Annahme-Raum). Die Starträume zeigt `screenshot_basis_raeume.gd`.
## (Bau-Modus mit Ghost, Werk in Halle A), `basis_schacht_fall` (Stämme fallen durch das Rohr),
## `basis_s3_schacht` und `basis_s4_schacht` (Schacht-Modell je Stufe).
## Dazu Draw-Calls und Dreiecke je Bild in der Ausgabe.

const OUT_DIR: String = "build/screenshots"
const SIZE: Vector2i = Vector2i(1280, 720)
const WARMUP_FRAMES: int = 10
const EYE_M: float = 1.7

var _main: Node = null
var _base: BaseWorld = null
var _cam: Camera3D = null
var _only: PackedStringArray = PackedStringArray()


func _ready() -> void:
	AudioManager.enabled = false
	SceneHost.prewarmed = true
	TranslationServer.set_locale("de")
	get_window().size = SIZE
	get_window().content_scale_size = Vector2i(1600, 900)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.capital = 5.0e7
	st.refinement_level = 1
	GameManager.start_with_state(st, false)
	GameManager.frozen = true
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	_main.set("start_in_base", true)
	add_child(_main)
	var host: SceneHost = _main.get("scene_host") as SceneHost
	host.set_process(false)
	await _frames(WARMUP_FRAMES)
	_base = host.base
	_base.rig.set_tool_hidden(true)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_base.add_child(_cam)
	await _stage_shots()
	await _door_shots()
	await _build_shots()
	await _chute_shot()
	await _arrival_shot()
	await _chute_stage_shots()
	await _tube_shots()
	AudioManager.quit_tree(0)


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _want(state: String) -> bool:
	return _only.is_empty() or _only.has(state)


## Kamera auf [param at] mit Blick auf [param target].
func _look(at: Vector3, target: Vector3) -> void:
	_cam.make_current()
	_cam.global_position = at
	_cam.look_at(target, Vector3.UP)


## Die vier Starträume plus [param extra] (die Maschinenhalle ist Ausbau hinter der Werkstatt).
func _rooms(extra: Array[String]) -> PackedStringArray:
	var out: PackedStringArray = BaseState.START_ROOMS.duplicate()
	out.append_array(PackedStringArray(extra))
	return out


func _set_stage(n: int) -> void:
	GameManager.session.state.base.stage = n
	await _frames(WARMUP_FRAMES)


func _stage_shots() -> void:
	GameManager.session.state.base.rooms = _rooms(["hall_a"])
	await _frames(WARMUP_FRAMES)
	if _want("basis_s1_totale"):
		_look(Vector3(44.0, 5.0, -29.0), Vector3(10.0, 1.5, -14.0))
		await _frames(WARMUP_FRAMES)
		await _shot("basis_s1_totale")
	if _want("basis_s1_teleporter"):
		_look(Vector3(38.7, 1.8, 13.0), Vector3(46.5, 1.2, 7.5))
		await _frames(4)
		await _shot("basis_s1_teleporter")
	var st: GameState = GameManager.session.state
	for stage: int in [2, 3, 4]:
		var state: String = "basis_s%d_totale" % stage
		if _want(state):
			st.base.rooms = _rooms(["hall_a", "hall_b"])
			await _set_stage(stage)
			_look(Vector3(44.0, 5.0, -29.0), Vector3(10.0, 1.5, -14.0))
			await _frames(WARMUP_FRAMES)
			await _shot(state)
	if _want("basis_stufenwechsel"):
		st.base.rooms = _rooms(["hall_a"])
		await _set_stage(1)
		_base.rig.place(Vector3(30.0, 0.0, -16.0), PI * 0.5, 0.0)
		_look(Vector3(30.0, 1.7, -16.0), Vector3(8.0, 2.0, -16.0))
		await _frames(WARMUP_FRAMES)
		st.base.stage = 3
		await get_tree().create_timer(0.35).timeout
		await _shot("basis_stufenwechsel")
	st.base.rooms = _rooms(["hall_a"])
	await _set_stage(1)


func _door_shots() -> void:
	var st: GameState = GameManager.session.state
	st.base.rooms = _rooms(["hall_a"])
	await _frames(4)
	_look(Vector3(40.0, EYE_M, -16.0), Vector3(48.0, 1.4, -16.0))
	await _frames(WARMUP_FRAMES)
	if _want("basis_tuer_zu"):
		await _shot("basis_tuer_zu")
	var res: CommandResult = GameManager.submit(GameCommand.room_unlock("hall_b"))
	print("SCREENSHOT: Halle B freischalten: %s" % ("ok" if res.ok else res.reason))
	await get_tree().create_timer(0.4).timeout
	if _want("basis_tuer_flackern"):
		await _shot("basis_tuer_flackern")
	await get_tree().create_timer(2.2).timeout
	if _want("basis_tuer_offen"):
		await _shot("basis_tuer_offen")
	if _want("basis_halle_b"):
		_look(Vector3(46.0, EYE_M, -16.0), Vector3(66.0, 2.0, -16.0))
		await _frames(4)
		await _shot("basis_halle_b")


func _build_shots() -> void:
	if not (_want("basis_bau_innen") or _want("basis_werk_halle")):
		return
	var st: GameState = GameManager.session.state
	st.upgrades["foundations"] = true
	for cmd: Dictionary in [
		GameCommand.f3_place("sawmill", 6, 5),
		GameCommand.f3_place("sawmill", 6, 9),
		GameCommand.f3_belt(11, 7, 28, 7),
	]:
		var r: CommandResult = GameManager.submit(cmd)
		if not r.ok:
			print("SCREENSHOT: Bau-Befehl abgelehnt: %s" % r.reason)
	await _frames(WARMUP_FRAMES)
	var build: BuildMode = _main.get_node("BuildMode") as BuildMode
	_base.rig.place(Vector3(5.0, 0.0, -14.0), -PI * 0.5 - 0.25, -0.35)
	_base.rig.camera().make_current()
	await _frames(4)
	if _want("basis_werk_halle"):
		await _shot("basis_werk_halle")
	if not _want("basis_bau_innen"):
		return
	build.require_captured_mouse = false
	var ok: bool = build.set_active(true)
	print("SCREENSHOT: Bau-Modus %s" % ("an" if ok else "nicht moeglich"))
	build.tool.select_slot(2)
	build.forced_aim = Vector2i(12, 2)
	await _frames(12)
	await _shot("basis_bau_innen")
	build.set_active(false)


func _chute_shot() -> void:
	if not _want("basis_schacht_fall"):
		return
	_look(Vector3(31.5, 2.4, 8.0), Vector3(28.0, 3.2, 14.0))
	await _frames(4)
	_base.chute_view.drop(10)
	await get_tree().create_timer(0.7).timeout
	await _shot("basis_schacht_fall")


## Fünf Stämme sind an der Welt-Annahme abgegeben worden (ein angefangenes Los, kein ganzes): sie
## liegen als Halde am Schacht und lassen sich mit E nehmen.
func _arrival_shot() -> void:
	if not _want("basis_schacht_ankunft"):
		return
	var s: GameSession = GameManager.session
	var taken: int = s.state.base.tube.offer(s.defs.tube, s.defs.factory3.lot_stems, 5000, 500)
	print("SCREENSHOT: Röhre nahm %d (Vorrat %d)" % [taken, ChuteTake.stock(s.defs, s.state)])
	_look(Vector3(32.5, 2.2, 9.0), Vector3(30.3, 0.4, 14.0))
	await _frames(30)
	await _shot("basis_schacht_ankunft")


## Schacht der Stufen 3 und 4 (`wood_chute_s3`), gleicher Blick wie `basis_schacht_fall`.
func _chute_stage_shots() -> void:
	for stage: int in [3, 4]:
		var state: String = "basis_s%d_schacht" % stage
		if not _want(state):
			continue
		await _set_stage(stage)
		_look(Vector3(8.5, 2.0, -13.0), Vector3(2.5, 1.2, -15.5))
		await _frames(WARMUP_FRAMES)
		await _shot(state)
	GameManager.session.state.base.stage = 1


## Röhren-Ausbau: Rohr mit Ringen, Pumpen und Leuchtring (Stufe 5) und die Karte „Röhre:
## Durchsatz“ im Kartentisch-Fenster (Stufe 2).
func _tube_shots() -> void:
	var st: GameState = GameManager.session.state
	if _want("basis_roehre_ausbau"):
		st.base.tube.level = 5
		await _frames(WARMUP_FRAMES)
		_look(Vector3(14.0, 3.4, -15.0), Vector3(2.0, 4.0, -15.5))
		await _frames(4)
		await _shot("basis_roehre_ausbau")
	if _want("kartentisch_roehre"):
		st.base.tube.level = 2
		var ui: BaseUi = _main.get("base_ui") as BaseUi
		ui.map.open()
		await _frames(WARMUP_FRAMES)
		await _shot("kartentisch_roehre")
		ui.map.close()


func _shot(state: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var file: String = "%s/%s_de_%dx%d.png" % [OUT_DIR, state, SIZE.x, SIZE.y]
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://").path_join(OUT_DIR)
	)
	img.save_png(ProjectSettings.globalize_path("res://").path_join(file))
	print(
		(
			"SCREENSHOT: %s (%dx%d) [%d Draw-Calls, %d Dreiecke]"
			% [
				file,
				img.get_width(),
				img.get_height(),
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			]
		)
	)
