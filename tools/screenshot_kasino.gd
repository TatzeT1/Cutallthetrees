extends Node
## Screenshots des Kasinos (Raum `casino` der Basis), Forward+/Vulkan:
##   godot --rendering-driver vulkan res://tools/screenshot_kasino.tscn
##     [-- --only=<zustand>,... --size=BxH]
## Zustände (DE, Standard 1280x720, nach `build/screenshots/`): `kasino_raum` (Blick von der Tür in
## die Lounge mit beiden Tischen), `kasino_dealer` (Croupier-Platzhalter am Blackjack-Tisch),
## `kasino_roulette` (Fenster mit Einsätzen, Rad und Spruch), `kasino_blackjack` (Fenster mit
## laufender Hand), `basis_tuer_freischalten` (Hinweis an der geschlossenen Tür zum Kraftwerksraum).

const OUT_DIR: String = "build/screenshots"
const WARMUP_FRAMES: int = 12
const EYE_M: float = 1.7

var _main: Node = null
var _base: BaseWorld = null
var _cam: Camera3D = null
var _ui: BaseUi = null
var _only: PackedStringArray = PackedStringArray()
var _size: Vector2i = Vector2i(1280, 720)


func _ready() -> void:
	AudioManager.enabled = false
	SceneHost.prewarmed = true
	TranslationServer.set_locale("de")
	get_window().content_scale_size = Vector2i(1600, 900)
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			_only = a.trim_prefix("--only=").split(",")
		elif a.begins_with("--size="):
			var p: PackedStringArray = a.trim_prefix("--size=").split("x")
			if p.size() == 2:
				_size = Vector2i(int(p[0]), int(p[1]))
	get_window().size = _size
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.capital = 5.0e7
	st.refinement_level = 1
	st.base.rooms = PackedStringArray(["hall_a", "hall_b", "casino"])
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
	_ui = _main.get("base_ui") as BaseUi
	_base.rig.set_tool_hidden(true)
	_cam = Camera3D.new()
	_cam.fov = 75.0
	_base.add_child(_cam)
	_stand(Vector2(106.0, -16.0))
	await _room_shots()
	await _overlay_shots()
	await _door_shot()
	AudioManager.quit_tree(0)


func _frames(n: int) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _want(state: String) -> bool:
	return _only.is_empty() or _only.has(state)


func _look(at: Vector3, target: Vector3) -> void:
	_cam.make_current()
	_cam.global_position = at
	_cam.look_at(target, Vector3.UP)


## Spieler im Kern in den Raum stellen (Befehle prüfen die Lage).
func _stand(at: Vector2) -> void:
	var p: PlayerState = GameManager.session.state.player(GameManager.local_player())
	p.x = at.x
	p.z = at.y
	_base.rig.place(Vector3(at.x, 0.0, at.y), -PI * 0.5, 0.0)


func _room_shots() -> void:
	if _want("kasino_raum"):
		_look(Vector3(106.5, 2.7, -15.0), Vector3(118.0, 0.9, -15.0))
		await _frames(WARMUP_FRAMES)
		await _shot("kasino_raum")
	if _want("kasino_dealer"):
		_look(Vector3(113.2, 2.1, -17.6), Vector3(119.0, 1.5, -20.0))
		await _frames(WARMUP_FRAMES)
		await _shot("kasino_dealer")


func _overlay_shots() -> void:
	var casino: CasinoOverlay = _ui.casino
	_base.rig.camera().make_current()
	if _want("kasino_roulette"):
		var ok: bool = casino.open(CasinoLayout.ROULETTE)
		print("SCREENSHOT: Roulette offen: %s" % ok)
		await _frames(4)
		var rv: CasinoRouletteView = casino.roulette
		rv.chips.call("_pick", 2)
		rv.call("_add_chip", "number", 17)
		rv.call("_add_chip", "red", 0)
		rv.call("_add_chip", "dozen", 2)
		rv.show_result(23)
		casino.say(CasinoDealerLines.SHUFFLE)
		casino.call("_on_status", tr("CASINO_RL_WIN") % [23, CasinoText.money(45000.0)], 1)
		await _frames(WARMUP_FRAMES)
		await _shot("kasino_roulette")
		casino.close()
	if _want("kasino_blackjack"):
		var ok2: bool = casino.open(CasinoLayout.BLACKJACK)
		print("SCREENSHOT: Blackjack offen: %s" % ok2)
		await _frames(4)
		var bv: CasinoBlackjackView = casino.blackjack
		bv.call("_on_deal")
		await get_tree().create_timer(2.4).timeout
		print("SCREENSHOT: Blackjack Hand: %s" % str(GameManager.session.state.casino.bj))
		casino.say(CasinoDealerLines.BUST)
		await _frames(WARMUP_FRAMES)
		await _shot("kasino_blackjack")
		casino.close()


## Basis-Tür: Blick in Halle A auf die geschlossene Tür zum Kraftwerksraum (Hinweis mit Preis).
func _door_shot() -> void:
	if not _want("basis_tuer_freischalten"):
		return
	_base.rig.camera().make_current()
	_stand(Vector2(16.0, -27.5))
	_base.rig.place(Vector3(16.0, 0.0, -27.5), 0.0, 0.05)
	await _frames(WARMUP_FRAMES)
	await _frames(WARMUP_FRAMES)
	_base.stations.probe()
	print("SCREENSHOT: Tuer-Hinweis: %s" % _base.stations.prompt.key)
	await _frames(WARMUP_FRAMES)
	await _shot("basis_tuer_freischalten")


func _shot(state: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = get_viewport().get_texture().get_image()
	var file: String = "%s/%s_de_%dx%d.png" % [OUT_DIR, state, _size.x, _size.y]
	DirAccess.make_dir_recursive_absolute(
		ProjectSettings.globalize_path("res://").path_join(OUT_DIR)
	)
	img.save_png(ProjectSettings.globalize_path("res://").path_join(file))
	print("SCREENSHOT: %s (%dx%d)" % [file, img.get_width(), img.get_height()])
