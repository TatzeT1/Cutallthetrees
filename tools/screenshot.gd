extends Node
## Rendert eine Szene unter Xvfb (opengl3) und speichert PNGs.
## Aufruf (unter xvfb-run):
##   godot --rendering-driver opengl3 res://tools/screenshot.tscn -- \
##     --scene=res://scenes/main.tscn --out=build/screenshots/main \
##     --sizes=1280x720,1920x1080 --locales=de,en [--felled=5e6] \
##     [--bought=p1:25,p2:10] [--capital=1e5] [--shop=producers|upgrades|choices|closed] \
##     [--event=inspector|bonus|<widerstand-id>] [--offline=<sekunden>] [--look=<gier>,<nick>] \
##     [--clicks=<n>] [--debug-menu] [--checkpoint=p3|p5] [--ascent=<0..1>] \
##     [--fall=<s>] [--swing=<s>] [--animal=<s>] [--tool=<0..3>] [--stage=<1..9>:<0..100>]
## --felled: Spiel mit so vielen gefällten Bäumen zeigen (sonst neues Spiel).
## --stage: Aufstiegsstufe (1-basiert) bei so viel Prozent sichtbar gefälltem Anteil
##   (0 = Stufenstart, 100 = knapp vor der nächsten Stufe; [method
##   ForestMapping.felled_at_progress]); ersetzt --felled.
## --bought / --capital: gekaufte Einheiten bzw. Kapital für Bilder mitten im Spiel.
## --shop: Reiter des Shop-Panels öffnen oder das Panel einklappen.
## --event: Umweltprüfer sichtbar, Bonus aktiv oder Widerstand (z. B. court_stop) aktiv.
## --offline: Dialog „Während du weg warst“ mit so vielen Sekunden Abwesenheit zeigen.
## --look: Blickrichtung der Ego-Kamera in Grad (Gieren, Nicken).
## --clicks: so oft in der Bildmitte klicken (Picking, schwebende Zahlen sichtbar).
## --checkpoint: mit einem eingebauten Checkpoint-Spielstand beginnen (ohne Speichern).
## --debug-menu: Debug-Menü öffnen (nur Debug-Build) und eine Aktion zeigen.
## --ascent: Aufstiegsfahrt vom vorigen zum Standort der Stufe bei diesem Anteil anhalten.
## --fall: den nächsten Baum vor der Kamera fällen und die Fall-Animation bei so vielen
##   Sekunden anhalten (Späne und Staub inklusive).
## --swing: Werkzeug-Schwung bei so vielen Sekunden anhalten.
## --animal: ein fliehendes Tier losschicken und bei so vielen Sekunden anhalten.
## --tool: Klick-Werkzeug (0 = stumpfe Axt … 3 = Motorsäge).
## Automatische Bewegungen (Kreisen, Schwenken) stehen während der Aufnahmen.
## Die Spielzeit steht während der Aufnahmen (GameManager.frozen), und jede Aufnahme beginnt
## mit demselben Spielstand: DE/EN und beide Größen zeigen denselben Zustand.
## Exit-Code 1 bei leerem (einfarbigem) Bild oder wenn das verlangte Ereignis bzw. der Dialog
## bei der Aufnahme nicht mehr zu sehen ist.

const WARMUP_FRAMES: int = 10

var _scene_path: String = "res://scenes/main.tscn"
var _out_prefix: String = "build/screenshots/main"
var _sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
var _locales: PackedStringArray = ["de", "en"]
var _felled: float = 0.0
var _bought: Dictionary[String, int] = {}
var _capital: float = -1.0
var _shop: String = ""
var _event: String = ""
var _offline_s: float = -1.0
var _look: Vector2 = Vector2.ZERO
var _has_look: bool = false
var _clicks: int = 0
var _debug_menu: bool = false
var _checkpoint: String = ""
var _ascent: float = -1.0
var _fall_t: float = -1.0
var _swing_t: float = -1.0
var _animal_t: float = -1.0
var _tool: int = -1
var _stage: int = -1
var _stage_pct: float = 0.0


func _ready() -> void:
	_parse_args()
	var ok: bool = await _run()
	get_tree().quit(0 if ok else 1)


func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			_scene_path = arg.get_slice("=", 1)
		elif arg.begins_with("--out="):
			_out_prefix = arg.get_slice("=", 1)
		elif arg.begins_with("--sizes="):
			_sizes.clear()
			for s: String in arg.get_slice("=", 1).split(","):
				var w: int = s.get_slice("x", 0).to_int()
				var h: int = s.get_slice("x", 1).to_int()
				_sizes.append(Vector2i(w, h))
		elif arg.begins_with("--locales="):
			_locales = arg.get_slice("=", 1).split(",")
		elif arg.begins_with("--felled="):
			_felled = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--bought="):
			for pair: String in arg.get_slice("=", 1).split(","):
				_bought[pair.get_slice(":", 0)] = maxi(pair.get_slice(":", 1).to_int(), 0)
		elif arg.begins_with("--capital="):
			_capital = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--shop="):
			_shop = arg.get_slice("=", 1)
		elif arg.begins_with("--event="):
			_event = arg.get_slice("=", 1)
		elif arg.begins_with("--offline="):
			_offline_s = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--checkpoint="):
			_checkpoint = arg.get_slice("=", 1)
		elif arg == "--debug-menu":
			_debug_menu = true
		elif arg.begins_with("--ascent="):
			_ascent = clampf(arg.get_slice("=", 1).to_float(), 0.0, 1.0)
		elif arg.begins_with("--fall="):
			_fall_t = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--swing="):
			_swing_t = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--animal="):
			_animal_t = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--tool="):
			_tool = maxi(arg.get_slice("=", 1).to_int(), 0)
		elif arg.begins_with("--stage="):
			var spec: String = arg.get_slice("=", 1)
			_stage = maxi(spec.get_slice(":", 0).to_int(), 1)
			_stage_pct = spec.get_slice(":", 1).to_float() if spec.contains(":") else 50.0
		elif arg.begins_with("--clicks="):
			_clicks = maxi(arg.get_slice("=", 1).to_int(), 0)
		elif arg.begins_with("--look="):
			var parts: PackedStringArray = arg.get_slice("=", 1).split(",")
			_look = Vector2(parts[0].to_float(), parts[1].to_float() if parts.size() > 1 else 0.0)
			_has_look = true


func _run() -> bool:
	var packed: PackedScene = load(_scene_path) as PackedScene
	if packed == null:
		push_error("SCREENSHOT: Szene nicht ladbar: %s" % _scene_path)
		return false
	# Neues Spiel ohne Speichern: Screenshots berühren nie den Spielstand des Spielers.
	GameManager.start_new(false)
	if _stage > 0:
		var th: PackedFloat64Array = GameManager.defs.zoom_thresholds()
		if _stage > th.size():
			push_error("SCREENSHOT: --stage=%d gibt es nicht (%d Stufen)" % [_stage, th.size()])
			return false
		_felled = ForestMapping.felled_at_progress(_stage - 1, _stage_pct / 100.0, th)
		print("SCREENSHOT: Stufe %d bei %.0f %% = %.0f gefällt" % [_stage, _stage_pct, _felled])
	if _checkpoint != "":
		if not DebugTools.BUILTIN.has(_checkpoint):
			push_error("SCREENSHOT: unbekannter Checkpoint: %s" % _checkpoint)
			return false
		if not GameManager.load_checkpoint(DebugTools.BUILTIN[_checkpoint]):
			push_error("SCREENSHOT: Checkpoint nicht ladbar: %s" % _checkpoint)
			return false
	elif _felled > 0.0 or _stage > 0 or not _bought.is_empty() or _capital >= 0.0 or _tool >= 0:
		var st: GameState = GameManager.session.state
		st.felled = minf(_felled, GameManager.defs.target_trees)
		for id: String in _bought:
			st.bought[id] = _bought[id]
		if _tool >= 0:
			st.tool_level = _tool
		if _capital >= 0.0:
			st.capital = _capital
		GameManager.start_with_state(st, false)
	GameManager.frozen = true
	var snapshot: GameState = GameManager.session.state.copy()
	var all_ok: bool = true
	var root: String = ProjectSettings.globalize_path("res://")
	var base_dir: String = root.path_join(_out_prefix.get_base_dir())
	DirAccess.make_dir_recursive_absolute(base_dir)
	for locale: String in _locales:
		TranslationServer.set_locale(locale)
		for size: Vector2i in _sizes:
			get_window().size = size
			get_window().content_scale_size = Vector2i(1600, 900)
			# Jede Aufnahme mit demselben Stand (Klicks und Debug-Aktionen ändern ihn).
			GameManager.start_with_state(snapshot.copy(), false)
			GameManager.frozen = true
			_setup_session()
			var inst: Node = packed.instantiate()
			add_child(inst)
			_setup_shop(inst)
			_setup_view(inst)
			_setup_debug(inst)
			for _i: int in WARMUP_FRAMES:
				await get_tree().process_frame
			await _do_clicks(inst)
			if _setup_effects(inst):
				await get_tree().process_frame
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			if not _state_still_shown(inst):
				all_ok = false
			var img: Image = get_viewport().get_texture().get_image()
			var file: String = "%s_%s_%dx%d.png" % [_out_prefix, locale, size.x, size.y]
			var abs_path: String = ProjectSettings.globalize_path("res://").path_join(file)
			img.save_png(abs_path)
			var blank: bool = _is_blank(img)
			var note: String = " LEER!" if blank else ""
			print("SCREENSHOT: %s (%dx%d)%s" % [file, img.get_width(), img.get_height(), note])
			if blank:
				all_ok = false
			inst.queue_free()
			await get_tree().process_frame
	return all_ok


## Ereignisse und Offline-Bericht auf der laufenden Partie vorbereiten.
func _setup_session() -> void:
	var session: GameSession = GameManager.session
	var st: GameState = session.state
	match _event:
		"":
			pass
		"inspector":
			st.inspector_visible_s = GameManager.defs.inspector.visible_s
		"bonus":
			st.inspector_bonus_s = GameManager.defs.inspector.bonus_duration_s * 0.6
		_:
			st.resistance_kind = _event
	if _offline_s >= 0.0:
		session.offline = session.sim.integrate_offline(st, _offline_s)
		session.resumed = true


## Prüft vor der Aufnahme, ob das verlangte Ereignis bzw. der Dialog noch zu sehen ist.
func _state_still_shown(inst: Node) -> bool:
	var ev: GameSession.EventStatus = GameManager.session.events()
	var ok: bool = true
	match _event:
		"":
			pass
		"inspector":
			ok = ev.inspector_visible
		"bonus":
			ok = ev.has_bonus()
		_:
			ok = ev.resistance_kind == _event
	if not ok:
		push_error("SCREENSHOT: Ereignis '%s' ist bei der Aufnahme nicht mehr aktiv" % _event)
		return false
	if _offline_s >= 0.0:
		var dialog: Control = inst.find_child("OfflineDialog", true, false) as Control
		if dialog == null or not dialog.visible:
			push_error("SCREENSHOT: Dialog 'Während du weg warst' ist nicht sichtbar")
			return false
	return true


func _setup_view(inst: Node) -> void:
	var world: GameWorld = inst.find_child("World", true, false) as GameWorld
	if world == null:
		return
	world.rig.motion_enabled = false
	if _ascent >= 0.0:
		var to: VantagePoint = world.rig.vantage
		var idx: int = VantagePoint.index_of(to.id)
		if idx < 1:
			push_error("SCREENSHOT: --ascent braucht Stufe 2 oder höher")
			return
		world.rig.apply_vantage(VantagePoint.for_stage(idx - 1))
		world.rig.fly_to(to)
		world.rig.flight_paused = true
		world.rig.seek_flight(_ascent)
	if _has_look:
		world.rig.set_look(deg_to_rad(_look.x), deg_to_rad(_look.y))


## Klicks kurz vor der Aufnahme, damit die schwebenden Zahlen noch sichtbar sind.
func _do_clicks(inst: Node) -> void:
	var world: GameWorld = inst.find_child("World", true, false) as GameWorld
	if world == null or _clicks <= 0:
		return
	var center: Vector2 = get_viewport().get_visible_rect().size * 0.5
	for i: int in _clicks:
		world.click_at(center)
	await get_tree().process_frame


## Fall-Animation, Werkzeug-Schwung und Tiere an einem festen Zeitpunkt anhalten. true,
## wenn etwas davon verlangt war.
func _setup_effects(inst: Node) -> bool:
	var world: GameWorld = inst.find_child("World", true, false) as GameWorld
	if world == null or (_fall_t < 0.0 and _animal_t < 0.0 and _swing_t < 0.0):
		return false
	if _fall_t >= 0.0:
		_fell_tree_in_view(world)
		world.effects.seek(_fall_t)
		world.effects.process_mode = Node.PROCESS_MODE_DISABLED
		if world.effects.falling_count() == 0:
			push_error("SCREENSHOT: --fall: kein Baum gefallen")
	if _animal_t >= 0.0:
		var eye: Vector3 = world.rig.camera().global_position
		world.animals.clear()
		world.animals.spawn(eye, world.rig.forward(), world.renderer.walk_radius() + 1.2)
		world.animals.seek(_animal_t)
		world.animals.process_mode = Node.PROCESS_MODE_DISABLED
	if _swing_t >= 0.0:
		world.rig.held_tool().seek_swing(_swing_t)
		world.rig.freeze_tool = true
	return true


## Richtet die Kamera auf den nächsten stehenden Baum vor ihr und klickt, bis er fällt.
func _fell_tree_in_view(world: GameWorld) -> void:
	var lay: ForestLayout = world.renderer.layout
	var cam: Camera3D = world.rig.camera()
	var eye: Vector3 = cam.global_position
	var fwd: Vector3 = world.rig.forward()
	var best: int = -1
	var best_d: float = INF
	for id: int in lay.tree_count:
		if not world.renderer.clearing.is_standing(id):
			continue
		var d: Vector3 = lay.positions[id] - eye
		var flat: Vector3 = Vector3(d.x, 0.0, d.z)
		var dist: float = flat.length()
		if dist < 6.0 or flat.normalized().dot(fwd) < 0.9:
			continue
		if dist < best_d:
			best_d = dist
			best = id
	if best < 0:
		return
	# Vor den Waldrand stellen: der Baum steht ~9 m vor der Kamera.
	var tree_pos: Vector3 = lay.positions[best]
	var stand: Vector3 = tree_pos - fwd * minf(15.0, maxf(best_d - 1.0, 0.0))
	world.rig.position = Vector3(stand.x, 0.0, stand.z)
	eye = cam.global_position
	var target: Vector3 = tree_pos + Vector3(0.0, 4.5, 0.0)
	var to: Vector3 = target - eye
	world.rig.set_look(
		atan2(-to.x, -to.z) - world.rig.heading, atan2(to.y, Vector2(to.x, to.z).length())
	)
	var center: Vector2 = get_viewport().get_visible_rect().size * 0.5
	var standing: int = world.renderer.standing_count()
	for _i: int in 40:
		world.click_at(center)
		if world.renderer.standing_count() < standing:
			break


func _setup_debug(inst: Node) -> void:
	if not _debug_menu:
		return
	var menu: DebugMenu = inst.find_child("DebugMenu", true, false) as DebugMenu
	if menu == null:
		push_error("SCREENSHOT: Debug-Menü fehlt (Release-Build?)")
		return
	menu.set_open(true)
	menu.refresh()
	# Statuszeile zeigen, ohne den Spielstand zu verändern.
	menu.press("skip_60")


func _setup_shop(inst: Node) -> void:
	var panel: ShopPanel = inst.find_child("ShopPanel", true, false) as ShopPanel
	if panel == null or _shop == "":
		return
	match _shop:
		"closed":
			panel.set_open(false)
		"upgrades":
			panel.show_tab(ShopPanel.TAB_UPGRADES)
		"choices":
			panel.show_tab(ShopPanel.TAB_CHOICES)
		_:
			panel.show_tab(ShopPanel.TAB_PRODUCERS)


func _is_blank(img: Image) -> bool:
	if img.is_empty():
		return true
	var first: Color = img.get_pixel(0, 0)
	var step_x: int = maxi(1, floori(img.get_width() / 32.0))
	var step_y: int = maxi(1, floori(img.get_height() / 32.0))
	for y: int in range(0, img.get_height(), step_y):
		for x: int in range(0, img.get_width(), step_x):
			if not img.get_pixel(x, y).is_equal_approx(first):
				return false
	return true
