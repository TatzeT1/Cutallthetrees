extends Node
## Rendert eine Szene (Forward+, Vulkan) und speichert PNGs.
## Aufruf (unter xvfb-run):
##   godot --rendering-driver vulkan res://tools/screenshot.tscn -- \
##     --scene=res://scenes/main.tscn --out=build/screenshots/main \
##     --sizes=1280x720,1920x1080 --locales=de,en [--skip=en:1920x1080] [--quality=low] \
##     [--felled=5e6] \
##     [--bought=p1:25,p2:10] [--capital=1e5] [--tree=open|hover:<knoten>|hover:recommended] \
##     [--upgrade=<id>] [--overview] \
##     [--event=inspector|bonus|<widerstand-id>] [--offline=<sekunden>] [--look=<gier>,<nick>] \
##     [--clicks=<n>] [--debug-menu] [--checkpoint=p3|p5|p10] [--pose=<x>,<z>,<h>,<gier>,<nick>] \
##     [--fall=<s>] [--swing=<s>] [--animal=<s>] [--tool=<0..10>] [--stage=<1..9>:<0..100>] \
##     [--refinement=<stufe>] [--upgrades-below=<kosten>] [--ticker=<key>,<key>] \
##     [--toast=<wahrzeichen-id>] [--report=<quartal>] [--finale-heat=<0..1>]
##     [--finale-shutdown=<sekunden>] [--finish] [--end=silence|report|plain]
##     [--menu=pause|settings|licenses:<reiter 0..4>|wheel|travel|title|title_new|title_load|
##       title_settings|title_licenses] [--batch=<datei>]
##     [--vehicle=<id>] [--fleet=all] [--crew=<s>]
##     [--watch=<art>[,<abstand>,<höhe>,<seite>,<blick>]]
##     [--crew-fall=<s>] [--chop=<hiebe>] [--no-budget] [--hand=<art>[:<zahl>]] [--hit=<s>]
## --hit: einmal auf den Baum vor der Kamera schlagen, Treffer-Effekt bei <s> anhalten.
## --shop=<reiter>[:<id>[:<gier°>]]: Shop-Fenster im Tab-Menü ([ScreenshotShop]).
## --sky=<zeit>[,<wetter>]: Tageszeit und Wetter (M5.13 Punkt 4, [ScreenshotSky]).
## --hand: Handholz und Kollision (M5.7 Teil 2, [ScreenshotHand]): carry:<n>, cart:<n>, trader,
##   truck:<n>, wall:<gebäude>; --werk=<art>: Werk in der Welt (M5.7 Teil 3, [ScreenshotWerk]).
## --felled: Spiel mit so vielen gefällten Bäumen zeigen (sonst neues Spiel); mit
##   --checkpoint rückt es den Checkpoint auf diesen Wert vor.
## --stage: Maßstabsstufe (1-basiert) bei so viel Prozent gefälltem Anteil (0 = Stufenstart,
##   100 = knapp vor der nächsten; [method ForestMapping.felled_at_progress]); ersetzt --felled.
## --bought / --capital: gekaufte Einheiten bzw. Kapital für Bilder mitten im Spiel.
## --tree: Wachstumsstrategie (Skill-Tree, M5.5 Teil 5) öffnen; hover:<knoten> zentriert den
##   Knoten und zeigt seine Tooltip-Karte (hover:recommended = die Empfehlung).
## --upgrade: ein Upgrade schon gekauft (z. B. c1_certified; M5.8: früher --choice für Weichen).
## --overview: das Klemmbrett „Kennzahlen“ (O) öffnen.
## --event: Umweltprüfer sichtbar, Bonus aktiv oder Widerstand (z. B. court_stop) aktiv.
## --offline: Dialog „Während du weg warst“ mit so vielen Sekunden Abwesenheit zeigen.
## --look: Blickrichtung der Ego-Kamera in Grad (Gieren, Nicken).
## --clicks: so oft in der Bildmitte klicken (Picking, schwebende Zahlen sichtbar).
## --checkpoint: mit eingebautem Checkpoint-Spielstand beginnen; --debug-menu: Debug-Menü + Aktion.
## --pose: Spieler in der freien Welt (M5.5): Weltkoordinate x, z (m), Augenhöhe h (m; über
##   1,7 m im Debug-Freiflug), Blick in Grad. Statt x,z geht „front“ (vor der Rodungsfront,
##   Blick in den Wald; „front:<m>“ m seitlich) bzw. „far“ (1.000 km); Rest Standard.
## --fall: nächsten Baum vor der Kamera fällen, Fall-Animation bei so vielen s anhalten.
## --chop: so oft auf den nächsten Baum vor der Kamera schlagen, ohne dass er fällt (Kerbe,
##   Fortschrittsring, Neigung vor dem letzten Hieb; Konzept 3.2b), Blick auf die Kerbe.
## --no-budget: Dreiecksbudget (3 Mio. inkl. Schatten) für diesen Zustand nicht prüfen (sonst FAIL).
## --swing: Werkzeug-Schwung bei so vielen Sekunden anhalten („i0.8“: Begutachten bei 0,8 s).
## --animal: ein fliehendes Tier losschicken und bei so vielen Sekunden anhalten.
## --tool: Klick-Werkzeug (Index der Werkzeug-Leiter, 0 = Zahnstocher … 10 = Kettensäge).
## --refinement: Veredelungsstufe (0 = Brennholz), z. B. für den Shop im späten Spiel.
## --upgrades-below: alle Upgrades bis zu diesem Preis gelten als gekauft (spätes Spiel).
## --ticker: diese Ticker-Meldungen zuerst zeigen (sonst feste Zufallsfolge, Seed 7).
## --toast: Erfolgs-Toast des Wahrzeichens zeigen (z. B. saarland). Mehrere IDs mit Komma:
##   Kaskade wie im Finale (neuester gezeigt, Rest als „Weitere Erfolge“); report = Hinweis J.
## --report: Quartalsbericht mit dieser laufenden Nummer zeigen (Kennzahlen aus dem Stand:
##   ein Viertel der gefällten Bäume im Quartal, ein Drittel davon im Vorquartal).
## --finale-heat: Wärmelast im Kettenzug-Finale (braucht Kettenrodung, z. B. --checkpoint=p10).
## --finale-shutdown: Kettenriss mit so vielen Sekunden Restzeit (Blitz am Bildrand).
## --finish: Spiel vom Stand aus mit der echten Simulation zu Ende spielen (Finale mit Übertakten
##   wie das Profil „aktiv“, Erfolge werden eingetragen), z. B. für die Endstatistik.
## --end: Endsequenz zeigen: silence = Stille nach dem letzten Baum, report = Abschlussbericht,
##   plain = „Ebene betrachten“ (leere Ebene ohne HUD).
## --endless=hud|panel|panel_poor: Endlos-Modus ([ScreenshotEndless]), Panel offen bzw. knapp.
## --map=big|markers|mini|staff|staffdeploy|staffzone: große Karte bzw. Minimap mit Werk, Plantage,
##   Kollege, Markierungen und Personal-Einsätzen ([ScreenshotMap]).
## --menu: Esc-Menü (pause, M5.6b), Einstellungen bzw. Lizenz-Screen mit diesem Reiter zeigen
##   (M5); seit M5.5 Teil 3 auch das Fahrzeug-Rad (wheel) und die Dienstreise (travel); mit
##   --scene=res://scenes/app.tscn das Hauptmenü (title, title_new, title_load, title_settings,
##   title_licenses; M5.6b) mit Beispiel-Spielständen.
## --vehicle: im Fahrzeug sitzen (M5.5 Teil 3): Es wird gegeben, an die Pose gestellt (Höhe =
##   Augenhöhe über Grund; Flügler in der Luft) und angehalten; Verfolgerkamera (Optionen nach
##   der ID, z. B. `pickup:cockpit:steer=0.5`, siehe [ScreenshotVehicle]).
## --fleet=all: alle Fahrzeuge besitzen (sie stehen am Basislager bzw. Flugfeld).
## --crew: die Belegschaft (M5.5 Teil 4) so viele Sekunden arbeiten lassen und dann anhalten
##   (die Simulation steht, Bäume fallen nur über --crew-fall).
## --watch: Kamera seitlich neben eine arbeitende Einheit der Art (laborer, sawyer, harvester,
##   bulldozer, drone, mech; site = Überblick über die erste Einsatzstelle) stellen, Blick auf
##   sie und ihren Baum; Abstand (m), Augenhöhe (m), Seite (+1/−1), Blickhöhe (m; gesetzt = Blick
##   auf die Einheit selbst, z. B. ihre Füße).
## --crew-fall: Baum der beobachteten Einheit fallen lassen, Fall bei so vielen s anhalten.
## --batch: mehrere Zustände in einem Lauf (M5.5 Teil 2, spart je Zustand den Start der
##   Engine): je Zeile „<name>|<argumente>“, Leerzeilen und „#“ werden übersprungen. --out ist
##   dann der Ordner, die Bilder heißen <out>/<name>_<sprache>_<breite>x<hoehe>.png; die übrigen
##   Argumente der Befehlszeile gelten für jede Zeile, die Zeile ergänzt bzw. überschreibt sie.
## Automatische Bewegungen (Kreisen, Schwenken) stehen während der Aufnahmen.
## Die Spielzeit steht während der Aufnahmen (GameManager.frozen), und jede Aufnahme beginnt
## mit demselben Spielstand: DE/EN und beide Größen zeigen denselben Zustand.
## Exit-Code 1 bei leerem (einfarbigem) Bild oder wenn das verlangte Ereignis bzw. der Dialog
## bei der Aufnahme nicht mehr zu sehen ist.

const WARMUP_FRAMES: int = 7
## Dreiecksbudget je Bild inkl. Schatten (Plan 3.4); --no-budget nimmt Belastungstests aus.
const TRIANGLE_BUDGET: int = 3_000_000

var _scene_path: String = "res://scenes/main.tscn"
var _out_prefix: String = "build/screenshots/main"
var _sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
var _locales: PackedStringArray = ["de", "en"]
## Ausgelassene Kombinationen „sprache:BxH“ (M5.5 Teil 6: voller Lauf ohne EN in 1920x1080).
var _skip: PackedStringArray = []
## Grafik-Stufe (M5.5 Teil 6); Standard „Hoch“, unabhängig von user://settings.cfg.
var _quality: String = GraphicsQuality.HIGH
var _felled: float = 0.0
var _bought: Dictionary[String, int] = {}
var _capital: float = -1.0
var _tree: String = ""
var _choice: String = ""
var _overview: bool = false
var _event: String = ""
var _offline_s: float = -1.0
var _look: Vector2 = Vector2.ZERO
var _has_look: bool = false
var _clicks: int = 0
var _debug_menu: bool = false
var _checkpoint: String = ""
var _pose: PackedStringArray = []
var _fall_t: float = -1.0
var _chop_hits: int = 0
var _hit_t: float = -1.0
var _no_budget: bool = false
var _swing_t: float = -1.0
var _inspect: bool = false
var _animal_t: float = -1.0
var _tool: int = -1
var _refinement: int = -1
var _upgrades_below: float = -1.0
var _stage: int = -1
var _stage_pct: float = 0.0
var _ticker_keys: PackedStringArray = []
var _toast: String = ""
var _report: int = 0
var _finale_heat: float = -1.0
var _finale_shutdown: float = -1.0
var _finish: bool = false
var _end: String = ""
var _endless: String = ""
var _map: String = ""
var _menu: String = ""
var _batch: String = ""
var _vehicle: String = ""
var _fleet_all: bool = false
var _crew_s: float = -1.0
var _watch: PackedStringArray = []
var _crew_fall: float = -1.0
var _hand: String = ""
var _shop: String = ""


func _ready() -> void:
	# Aufnahmen brauchen keinen Ton (und hinterlassen so keine laufenden Wiedergaben).
	AudioManager.enabled = false
	var common: PackedStringArray = OS.get_cmdline_user_args()
	_parse_args(common)
	var ok: bool = true
	if _batch == "":
		ok = await _run()
	else:
		ok = await _run_batch(common)
	AudioManager.quit_tree(0 if ok else 1)


## Alle Zeilen der Batch-Datei nacheinander, jede mit frischen Einstellungen.
func _run_batch(common: PackedStringArray) -> bool:
	var path: String = _batch
	if not path.is_absolute_path():
		path = ProjectSettings.globalize_path("res://").path_join(path)
	var text: String = FileAccess.get_file_as_string(path)
	if text == "":
		push_error("SCREENSHOT: Batch-Datei leer oder nicht lesbar: %s" % path)
		return false
	var out_dir: String = _out_prefix
	var all_ok: bool = true
	var count: int = 0
	for line: String in text.split("\n", false):
		var entry: String = line.strip_edges()
		if entry == "" or entry.begins_with("#"):
			continue
		var state_name: String = entry.get_slice("|", 0).strip_edges()
		var extra: PackedStringArray = entry.get_slice("|", 1).strip_edges().split(" ", false)
		_reset()
		_parse_args(common)
		_parse_args(extra)
		_out_prefix = out_dir.path_join(state_name)
		print("SCREENSHOT: Zustand %s" % state_name)
		if not await _run():
			push_error("SCREENSHOT: Zustand %s fehlgeschlagen" % state_name)
			all_ok = false
		count += 1
	print("SCREENSHOT: %d Zustände im Batch" % count)
	return all_ok and count > 0


## Alle Einstellungen auf den Standard (vor jeder Batch-Zeile).
func _reset() -> void:
	_scene_path = "res://scenes/main.tscn"
	_sizes = [Vector2i(1280, 720), Vector2i(1920, 1080)]
	_locales = ["de", "en"]
	_skip = []
	_quality = GraphicsQuality.HIGH
	_felled = 0.0
	_bought = {}
	_capital = -1.0
	_tree = ""
	_choice = ""
	_overview = false
	_event = ""
	_offline_s = -1.0
	_look = Vector2.ZERO
	_has_look = false
	_clicks = 0
	_debug_menu = false
	_checkpoint = ""
	_pose = []
	_fall_t = -1.0
	_chop_hits = 0
	_hit_t = -1.0
	_no_budget = false
	_swing_t = -1.0
	_animal_t = -1.0
	_tool = -1
	_refinement = -1
	_upgrades_below = -1.0
	_stage = -1
	_stage_pct = 0.0
	_ticker_keys = []
	ScreenshotSky.reset()
	_toast = ""
	_report = 0
	_finale_heat = -1.0
	_finale_shutdown = -1.0
	_finish = false
	_end = ""
	_endless = ""
	_map = ""
	_menu = ""
	_vehicle = ""
	_fleet_all = false
	_crew_s = -1.0
	_watch = []
	_crew_fall = -1.0
	_hand = ""
	_shop = ""


func _parse_args(args: PackedStringArray) -> void:
	for arg: String in args:
		if ScreenshotSky.parse(arg):
			continue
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
		elif arg.begins_with("--quality="):
			_quality = GraphicsQuality.sanitize(arg.get_slice("=", 1))
		elif arg.begins_with("--skip="):
			_skip = arg.get_slice("=", 1).split(",", false)
		elif arg.begins_with("--felled="):
			_felled = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--bought="):
			for pair: String in arg.get_slice("=", 1).split(","):
				_bought[pair.get_slice(":", 0)] = maxi(pair.get_slice(":", 1).to_int(), 0)
		elif arg.begins_with("--capital="):
			_capital = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--tree="):
			_tree = arg.get_slice("=", 1)
		elif arg.begins_with("--upgrade="):
			_choice = arg.get_slice("=", 1)
		elif arg == "--overview":
			_overview = true
		elif arg.begins_with("--event="):
			_event = arg.get_slice("=", 1)
		elif arg.begins_with("--offline="):
			_offline_s = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--checkpoint="):
			_checkpoint = arg.get_slice("=", 1)
		elif arg.begins_with("--menu="):
			_menu = arg.get_slice("=", 1)
		elif arg.begins_with("--vehicle="):
			_vehicle = arg.substr(10)
		elif arg.begins_with("--crew="):
			_crew_s = arg.get_slice("=", 1).to_float()
		elif arg.begins_with("--watch="):
			_watch = arg.get_slice("=", 1).split(",")
		elif arg.begins_with("--hand="):
			_hand = arg.substr(7)
		elif arg.begins_with("--shop="):
			_shop = arg.substr(7)
		elif arg.begins_with("--werk="):
			_hand = "werk:" + arg.substr(7)
		elif arg.begins_with("--crew-fall="):
			_crew_fall = arg.get_slice("=", 1).to_float()
		elif arg == "--fleet=all":
			_fleet_all = true
		elif arg.begins_with("--batch="):
			_batch = arg.get_slice("=", 1)
		elif arg == "--debug-menu":
			_debug_menu = true
		elif arg.begins_with("--pose="):
			_pose = arg.get_slice("=", 1).split(",")
		elif arg == "--no-budget":
			_no_budget = true
		elif arg.begins_with("--chop="):
			_chop_hits = maxi(arg.get_slice("=", 1).to_int(), 0)
		elif arg.begins_with("--hit="):
			_hit_t = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--fall="):
			_fall_t = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--swing="):
			_inspect = arg.get_slice("=", 1).begins_with("i")
			_swing_t = maxf(arg.get_slice("=", 1).trim_prefix("i").to_float(), 0.0)
		elif arg.begins_with("--animal="):
			_animal_t = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--upgrades-below="):
			_upgrades_below = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg.begins_with("--refinement="):
			_refinement = maxi(arg.get_slice("=", 1).to_int(), 0)
		elif arg.begins_with("--tool="):
			_tool = maxi(arg.get_slice("=", 1).to_int(), 0)
		elif arg.begins_with("--stage="):
			var spec: String = arg.get_slice("=", 1)
			_stage = maxi(spec.get_slice(":", 0).to_int(), 1)
			_stage_pct = spec.get_slice(":", 1).to_float() if spec.contains(":") else 50.0
		elif arg.begins_with("--ticker="):
			_ticker_keys = arg.get_slice("=", 1).split(",")
		elif arg.begins_with("--toast="):
			_toast = arg.get_slice("=", 1)
		elif arg.begins_with("--report="):
			_report = maxi(arg.get_slice("=", 1).to_int(), 1)
		elif arg.begins_with("--finale-heat="):
			_finale_heat = clampf(arg.get_slice("=", 1).to_float(), 0.0, 0.999)
		elif arg.begins_with("--finale-shutdown="):
			_finale_shutdown = maxf(arg.get_slice("=", 1).to_float(), 0.0)
		elif arg == "--finish":
			_finish = true
		elif arg.begins_with("--endless="):
			_endless = arg.substr(10)
		elif arg.begins_with("--map="):
			_map = arg.substr(6)
		elif arg.begins_with("--end="):
			_end = arg.get_slice("=", 1)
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
		# --felled zusätzlich: Checkpoint auf so viele gefällte Bäume vorrücken, damit
		# HUD-Zähler, nächstes Wahrzeichen und erzwungener Toast zusammenpassen.
		if _felled > 0.0:
			var cst: GameState = GameManager.session.state
			cst.felled = minf(maxf(_felled, cst.felled), GameManager.defs.target_trees)
			GameManager.start_with_state(cst, false)
	elif (
		_felled > 0.0
		or _stage > 0
		or not _bought.is_empty()
		or _capital >= 0.0
		or _tool >= 0
		or _refinement >= 0
		or _upgrades_below >= 0.0
		or _choice != ""
		or _hand != ""
	):
		var st: GameState = GameManager.session.state
		st.felled = minf(_felled, GameManager.defs.target_trees)
		for id: String in _bought:
			st.bought[id] = _bought[id]
		if _tool >= 0:
			st.tool_level = _tool
		if _refinement >= 0:
			st.refinement_level = mini(_refinement, GameManager.defs.refinements.size() - 1)
		for u: Defs.UpgradeDef in GameManager.defs.upgrades:
			if u.cost <= _upgrades_below:
				st.upgrades[u.id] = true
		if _capital >= 0.0:
			st.capital = _capital
		if _choice != "":
			st.upgrades[_choice] = true
		ScreenshotHand.prepare_state(_hand, st)
		GameManager.start_with_state(st, false)
	if _finish:
		ScreenshotEndless.play_to_end(GameManager.session)
	ScreenshotEndless.prepare(GameManager.session, _endless)
	ScreenshotMap.prepare(GameManager.session, _map)
	GameManager.frozen = true
	var snapshot: GameState = GameManager.session.state.copy()
	var all_ok: bool = true
	var root: String = ProjectSettings.globalize_path("res://")
	var base_dir: String = root.path_join(_out_prefix.get_base_dir())
	DirAccess.make_dir_recursive_absolute(base_dir)
	for locale: String in _locales:
		TranslationServer.set_locale(locale)
		for size: Vector2i in _sizes:
			if _skip.has("%s:%dx%d" % [locale, size.x, size.y]):
				continue
			get_window().size = size
			get_window().content_scale_size = Vector2i(1600, 900)
			# Jede Aufnahme mit demselben Stand (Klicks und Debug-Aktionen ändern ihn).
			GameManager.start_with_state(snapshot.copy(), false)
			GameManager.frozen = true
			_setup_session()
			var inst: Node = packed.instantiate()
			add_child(inst)
			_setup_view(inst)
			_setup_crew(inst)
			_setup_debug(inst)
			_setup_menu(inst)
			_setup_satire(inst)
			_setup_end(inst)
			for _i: int in WARMUP_FRAMES:
				await get_tree().process_frame
			_setup_tree(inst)
			if _tree != "" or _overview or _shop != "" or _map != "":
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
			note += (
				" [%d Draw-Calls, %d Dreiecke]"
				% [
					Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
					Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
				]
			)
			print("SCREENSHOT: %s (%dx%d)%s" % [file, img.get_width(), img.get_height(), note])
			# Leistungsbudget (Plan 3.4, RENDERING.md): ≤ 3 Mio. Dreiecke je Bild inkl. Schatten.
			var tris: int = int(
				Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
			)
			if tris > TRIANGLE_BUDGET and not _no_budget:
				push_error(
					(
						"SCREENSHOT: %s über dem Dreiecksbudget (%d > %d)"
						% [file, tris, TRIANGLE_BUDGET]
					)
				)
			if blank:
				all_ok = false
			inst.queue_free()
			await get_tree().process_frame
	return all_ok


## Ereignisse und Offline-Bericht auf der laufenden Partie vorbereiten.
func _setup_session() -> void:
	var session: GameSession = GameManager.session
	var st: GameState = session.state
	ScreenshotSky.apply(st, GameManager.defs)
	match _event:
		"":
			pass
		"inspector":
			st.inspector_visible_s = GameManager.defs.inspector.visible_s
		"bonus":
			st.inspector_bonus_s = GameManager.defs.inspector.bonus_duration_s * 0.6
		_:
			session.sim.start_resistance(st, _event)
	if _finale_heat >= 0.0:
		st.pull_tension = _finale_heat
	if _finale_shutdown >= 0.0:
		st.pull_tension = 0.0
		st.pull_snap_s = _finale_shutdown
		st.pull_snaps = maxi(st.pull_snaps, 1)
	if _offline_s >= 0.0:
		session.offline = session.sim.integrate_offline(st, _offline_s)
		session.resumed = true
	# Feste Ticker-Folge, damit DE/EN und beide Größen dieselben Meldungen zeigen.
	session.ticker = NewsTicker.new(GameManager.defs, 7)
	for key: String in _ticker_keys:
		session.ticker.push(key)


## Erfolgs-Toast und Quartalsbericht zeigen.
func _setup_satire(inst: Node) -> void:
	if _toast == "report":
		var notice: AchievementToast = (
			inst.find_child("AchievementToast", true, false) as AchievementToast
		)
		notice.enqueue_notice("REPORT_READY", "REPORT_READY_DETAIL")
		notice.advance(AchievementToast.FADE_S)
	elif _toast != "":
		var toast: AchievementToast = (
			inst.find_child("AchievementToast", true, false) as AchievementToast
		)
		var picked: Array[Defs.LandmarkDef] = []
		for id: String in _toast.split(","):
			for l: Defs.LandmarkDef in GameManager.defs.landmarks:
				if l.id == id:
					picked.append(l)
		if toast == null or picked.size() != _toast.split(",").size():
			push_error("SCREENSHOT: --toast=%s nicht möglich" % _toast)
		else:
			toast.show_now(picked[0])
			if picked.size() > 1:
				# Kaskade: alle weiteren einreihen und die erste Karte ablaufen lassen.
				for i: int in range(1, picked.size()):
					toast.enqueue(picked[i])
				toast.advance(AchievementToast.SHOW_S)
				toast.advance(AchievementToast.FADE_S)
	if _report > 0:
		var dialog: QuarterlyDialog = (
			inst.find_child("QuarterlyDialog", true, false) as QuarterlyDialog
		)
		var st: GameState = GameManager.session.state
		st.report_quarter = _report - 1
		st.report_base_felled = st.felled * 0.75
		st.report_prev_felled = st.felled * 0.25 / 3.0
		st.total_earned = maxf(st.total_earned, st.capital * 4.0)
		st.report_base_earned = st.total_earned * 0.6
		if dialog != null:
			dialog.show_report(QuarterlyReport.build(GameManager.defs, st))


## Endsequenz: Stille, Abschlussbericht oder leere Ebene ohne HUD.
func _setup_end(inst: Node) -> void:
	if _end == "":
		return
	var screen: EndScreen = inst.find_child("EndScreen", true, false) as EndScreen
	if screen == null:
		push_error("SCREENSHOT: EndScreen fehlt")
		return
	match _end:
		"silence":
			screen.show_silence()
		"plain":
			screen.show_report()
			screen.view_plain()
		_:
			screen.show_report()
	screen.set_frozen(true)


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
	if _report > 0:
		var report: Control = inst.find_child("QuarterlyDialog", true, false) as Control
		if report == null or not report.visible:
			push_error("SCREENSHOT: Quartalsbericht ist nicht sichtbar")
			return false
	if _toast != "":
		var toast: AchievementToast = (
			inst.find_child("AchievementToast", true, false) as AchievementToast
		)
		var want: String = (
			AchievementToast.NOTICE_ID
			if _toast == "report"
			else _toast.get_slice(",", _toast.count(","))
		)
		if toast == null or toast.current_id() != want:
			push_error("SCREENSHOT: Erfolgs-Toast '%s' ist nicht sichtbar" % _toast)
			return false
	return _finale_and_end_still_shown(inst)


## Finale-Karte, Endsequenz und (außerhalb der Endsequenz) der Ticker.
func _finale_and_end_still_shown(inst: Node) -> bool:
	var bar: TickerBubble = inst.find_child("NewsTicker", true, false) as TickerBubble
	var covered: bool = _tree != "" or _overview or ScreenshotMap.covers(_map)
	if _end == "" and not covered and bar != null and bar.visible_keys().is_empty():
		push_error("SCREENSHOT: News-Ticker ist leer")
		return false
	if _finale_heat >= 0.0 or _finale_shutdown >= 0.0:
		var panel: EventPanel = inst.find_child("EventPanel", true, false) as EventPanel
		if panel == null or not panel.is_finale_shown():
			push_error("SCREENSHOT: Finale-Karte ist nicht sichtbar")
			return false
	if _end == "":
		return true
	var screen: EndScreen = inst.find_child("EndScreen", true, false) as EndScreen
	var ok: bool = screen != null and GameManager.session.is_finished()
	match _end:
		"silence":
			ok = ok and screen.is_silence_shown()
		"plain":
			ok = ok and screen.phase() == EndScreen.Phase.VIEWING
		_:
			ok = ok and screen.is_report_shown()
	if not ok:
		push_error("SCREENSHOT: Endsequenz '%s' ist nicht zu sehen (Spiel beendet?)" % _end)
	return ok


func _setup_view(inst: Node) -> void:
	var world: GameWorld = inst.find_child("World", true, false) as GameWorld
	if world == null:
		return
	world.auto_logs = false
	if inst.has_method("apply_quality"):
		inst.call("apply_quality", GraphicsQuality.of(_quality))
	if not _pose.is_empty():
		var wx: float = 0.0
		var wz: float = 0.0
		var yaw: float = world.rig.yaw
		var i: int = 2
		if _pose[0].begins_with("front") or _pose[0] == "far":
			var shift: float = _pose[0].get_slice(":", 1).to_float() if ":" in _pose[0] else 0.0
			var th: float = 0.6 + shift / maxf(world.renderer.front_radius, 100.0)
			var p: PackedFloat64Array = (
				world.front_position(th) if _pose[0] != "far" else world.far_position()
			)
			wx = p[0]
			wz = p[1]
			yaw = p[2]
			i = 1
		else:
			wx = _pose[0].to_float()
			wz = _pose[1].to_float() if _pose.size() > 1 else 0.0
		var h: float = _pose[i].to_float() if _pose.size() > i else ViewEnvelope.EYE_HEIGHT
		if _pose.size() > i + 1:
			yaw = deg_to_rad(_pose[i + 1].to_float())
		var pitch: float = deg_to_rad(_pose[i + 2].to_float()) if _pose.size() > i + 2 else -4.0
		world.rig.set_flying(h > ViewEnvelope.EYE_HEIGHT + 0.01)
		world.teleport(wx, wz, yaw)
		world.rig.set_height(h)
		world.rig.set_look(yaw, pitch if _pose.size() > i + 2 else world.rig.pitch)
		world.renderer.flush()
	_setup_vehicle(world)
	if not ScreenshotHand.setup(_hand, world):
		push_error("SCREENSHOT: --hand=%s fehlgeschlagen" % _hand)
	if _has_look:
		world.rig.set_look(deg_to_rad(_look.x), deg_to_rad(_look.y))
	ScreenshotSky.setup_view(world)


## Belegschaft (M5.5 Teil 4): arbeiten lassen, Kamera neben eine arbeitende Einheit, ggf. den
## Baum fallen lassen; danach steht alles für die Aufnahme.
func _setup_crew(inst: Node) -> void:
	var world: GameWorld = inst.find_child("World", true, false) as GameWorld
	if world == null or (_crew_s < 0.0 and _watch.is_empty()):
		return
	world.sync(true)
	world.crews.fast_forward(maxf(_crew_s, 0.0))
	var cv: CrewView = world.crews
	print(
		(
			"SCREENSHOT: Crews %d (arbeiten %d, Bäume %d, Skelette %d, Stellen %d, gefällt %d)"
			% [
				cv.member_count(),
				cv.working_count(),
				cv.held_count(),
				cv.skeletons_visible,
				cv.sites.size(),
				cv.trees_felled
			]
		)
	)
	if not _watch.is_empty():
		var key: String = _watch[0].to_upper()
		var kind: CrewPlan.Kind = (
			CrewPlan.Kind[key] if CrewPlan.Kind.has(key) else CrewPlan.Kind.LABORER
		)
		var wp: Array[Vector3] = world.crews.watch_point(kind)
		if _watch[0] == "site" and not world.crews.sites.is_empty():
			# Überblick über die erste Einsatzstelle: Blick von der Rodung zur Front.
			var sw: Vector2 = world.crews.sites[0]
			var outw: Vector2 = sw.normalized() * 14.0
			var gy: float = world.renderer.terrain.height(sw.x, sw.y)
			wp = [
				world.origin.to_local(sw.x, gy, sw.y),
				world.origin.to_local(sw.x + outw.x, gy, sw.y + outw.y)
			]
		if wp.is_empty():
			push_error("SCREENSHOT: --watch=%s: keine arbeitende Einheit" % _watch[0])
		else:
			var dist: float = _watch[1].to_float() if _watch.size() > 1 else 6.0
			var eye: float = _watch[2].to_float() if _watch.size() > 2 else ViewEnvelope.EYE_HEIGHT
			var side: float = _watch[3].to_float() if _watch.size() > 3 else 1.0
			var unit: Vector3 = wp[0]
			var tree: Vector3 = wp[1]
			var along: Vector3 = Vector3(tree.x - unit.x, 0.0, tree.z - unit.z).normalized()
			var perp: Vector3 = along.cross(Vector3.UP).normalized() * side
			# Von der gerodeten Seite schräg hinter der Einheit (dort steht kein Wald).
			# Aus der Rodung (Richtung Ursprung) schräg auf Einheit und Baum.
			var uw: Vector2 = Vector2(world.origin.world_x(unit), world.origin.world_z(unit))
			var inward: Vector3 = Vector3(-uw.x, 0.0, -uw.y).normalized()
			var stand: Vector3 = unit + inward * dist * 0.9 + perp * dist * 0.45
			var wx: float = world.origin.world_x(stand)
			var wz: float = world.origin.world_z(stand)
			world.rig.set_flying(eye > ViewEnvelope.EYE_HEIGHT + 0.01)
			world.rig.place(Vector3(stand.x, 0.0, stand.z), world.rig.yaw, world.rig.pitch)
			world.rig.move(PlayerMotion.Intent.new(), 1e-3)
			world.rig.set_height(eye)
			world.sync(false)
			var cam: Vector3 = world.rig.camera().global_position
			var lift: float = (
				_watch[4].to_float() if _watch.size() > 4 else (1.5 if eye < 4.0 else 0.0)
			)
			var look_at: Vector3 = (
				unit.lerp(tree, 0.0 if _watch.size() > 4 else 0.6) + Vector3.UP * lift
			)
			var d: Vector3 = look_at - cam
			world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
			world.rig.set_tool_hidden(true)
			world.renderer.flush()
			world.crews.follow(world.rig.camera().global_position, wx, wz)
			world.crews.fast_forward(0.05)
			print("SCREENSHOT: beobachte %s bei %.0f/%.0f" % [_watch[0], wx, wz])
			if _crew_fall >= 0.0:
				if not world.crews.force_fall(kind):
					push_error("SCREENSHOT: --crew-fall: kein Baum gefallen")
				world.effects.seek(_crew_fall)
				world.effects.process_mode = Node.PROCESS_MODE_DISABLED
	world.crews.running = false


## Fuhrpark (M5.5 Teil 3): Fahrzeuge geben, ins verlangte einsteigen und es an die Pose
## stellen (Augenhöhe über Grund wie bei --pose), angehalten für die Aufnahme.
func _setup_vehicle(world: GameWorld) -> void:
	if _vehicle == "" and not _fleet_all:
		return
	var st: GameState = GameManager.session.state
	var vid: String = ScreenshotVehicle.vehicle_id(_vehicle)
	for v: DefsVehicles.VehicleDef in GameManager.defs.vehicles:
		if (_fleet_all or v.id == vid) and not st.fleet_owned.has(v.id):
			GameManager.submit(GameCommand.debug("give_vehicle", 0.0, v.id))
	world.sync(true)
	if _fleet_all:
		# 0c.5: Räder, Rotoren, Propeller und Triebwerke laufen (Flügler in Abstell-Pose).
		world.fleet_view.run_all(true)
	if _vehicle == "":
		return
	var eye: float = world.rig.current_eye_height()
	if not world.fleet.board_at_pose(vid, eye):
		push_error("SCREENSHOT: --vehicle=%s: Einsteigen fehlgeschlagen" % _vehicle)
		return
	ScreenshotVehicle.apply(world, _vehicle)
	world.renderer.flush()


## Klicks kurz vor der Aufnahme, damit die schwebenden Zahlen noch sichtbar sind.
func _do_clicks(inst: Node) -> void:
	var world: GameWorld = inst.find_child("World", true, false) as GameWorld
	if world == null or _clicks <= 0:
		return
	for i: int in _clicks:
		world.use_tool()
	await get_tree().process_frame


## Fall-Animation, Werkzeug-Schwung und Tiere an einem festen Zeitpunkt anhalten. true,
## wenn etwas davon verlangt war.
func _setup_effects(inst: Node) -> bool:
	var world: GameWorld = inst.find_child("World", true, false) as GameWorld
	var none: bool = _fall_t < 0.0 and _animal_t < 0.0 and _swing_t < 0.0 and _hit_t < 0.0
	if world == null or (none and _chop_hits <= 0):
		return false
	if _hit_t >= 0.0:
		ScreenshotHit.setup(world, _hit_t, _tree_in_view(world))
		return true
	if _chop_hits > 0:
		_chop_tree_in_view(world)
	if _fall_t >= 0.0:
		_fell_tree_in_view(world)
		world.effects.seek(_fall_t)
		world.effects.process_mode = Node.PROCESS_MODE_DISABLED
		if world.effects.falling_count() == 0:
			push_error("SCREENSHOT: --fall: kein Baum gefallen")
	if _animal_t >= 0.0:
		var eye: Vector3 = world.rig.camera().global_position
		world.animals.clear()
		world.animals.spawn(eye, world.rig.forward(), world.renderer.clear_radius + 1.2)
		world.animals.seek(_animal_t)
		world.animals.process_mode = Node.PROCESS_MODE_DISABLED
	if _swing_t >= 0.0:
		world.rig.seek_tool_swing(_swing_t, _inspect)
	return true


## Tritt vor den nächsten stehenden Baum vor der Kamera, schaut ihn aus etwas Abstand an
## und schlägt, bis er fällt (der Fall bleibt im Bild).
func _fell_tree_in_view(world: GameWorld) -> void:
	var best: ForestCells.TreeInfo = _tree_in_view(world)
	if best == null:
		return
	world.step_to(best, 1.6)
	# Bis zum Fall (M5.6b: mit dem Zahnstocher braucht ein Urwaldriese über 1.000 Schläge).
	for _i: int in 2000:
		world.use_tool()
		if not world.renderer.streamer.is_standing(best):
			break
	# Ein paar Schritte zurück, damit der fallende Baum ganz ins Bild passt.
	var base: Vector3 = world.renderer.streamer.local_of(best)
	var back: Vector3 = world.rig.motion.pos + (world.rig.motion.pos - base).normalized() * 7.0
	world.rig.place(Vector3(back.x, 0.0, back.z), world.rig.yaw, world.rig.pitch)
	# Nach dem Fall (Stumpf und Stamm, Konzept 3.2b) auf den Boden schauen, sonst auf die Krone.
	world.aim_at(best, 0.2 if _fall_t > 3.0 else 4.5)


## Schlägt [member _chop_hits]-mal auf den nächsten Baum vor der Kamera (höchstens bis vor den
## Fall) und tritt etwas zur Seite, damit Kerbe und Fortschrittsring im Bild sind.
func _chop_tree_in_view(world: GameWorld) -> void:
	var best: ForestCells.TreeInfo = _tree_in_view(world)
	if best == null:
		push_error("SCREENSHOT: --chop: kein Baum vor der Kamera")
		return
	world.step_to(best, 1.6)
	var left: int = ChopState.hits_left(0.0, GameManager.session.strike_share(best))
	for _i: int in mini(_chop_hits, maxi(left - 1, 0)):
		world.use_tool()
	if world.chop.progress() <= 0.0:
		push_error("SCREENSHOT: --chop: keine Kerbe")
	world.aim_at(best, 0.9)


## Nächster stehender Baum vor der Kamera (3–40 m, ±30°); liegt keiner im Blickfeld (CI/Linux
## 2026-12-05), der nächste Baum ringsum mit Blick darauf; null nur ohne Baum in 40 m.
func _tree_in_view(world: GameWorld) -> ForestCells.TreeInfo:
	var eye: Vector3 = world.rig.camera().global_position
	var fwd: Vector3 = world.rig.forward()
	var best: ForestCells.TreeInfo = null
	var best_d: float = INF
	for t: ForestCells.TreeInfo in world.renderer.streamer.standing_near(eye, 40.0, 400):
		var d: Vector3 = world.renderer.streamer.local_of(t) - eye
		var flat: Vector3 = Vector3(d.x, 0.0, d.z)
		if flat.length() < 3.0 or flat.normalized().dot(fwd) < 0.85:
			continue
		if flat.length() < best_d:
			best_d = flat.length()
			best = t
	if best == null:
		best = ScreenshotHand.nearest_tree_any_side(world)
	return best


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


## Esc-Menü, Einstellungen oder Lizenz-Screen öffnen (--menu=pause|settings|licenses:<reiter>),
## Fahrzeug-Rad bzw. Dienstreise (wheel|travel) oder im Hauptmenü (--scene=res://scenes/app.tscn)
## eine Seite (title|title_new|title_load|title_settings|title_licenses).
func _setup_menu(inst: Node) -> void:
	if _menu == "":
		return
	if _menu.begins_with("title"):
		_setup_title(inst)
		return
	if _menu == "wheel" or _menu == "travel":
		var main: Node = inst
		if _menu == "wheel":
			(main.get("vehicle_wheel") as VehicleWheel).open()
		else:
			(main.get("travel_menu") as FastTravelMenu).open()
		return
	var menu: PauseMenu = inst.find_child("PauseMenu", true, false) as PauseMenu
	if menu == null:
		push_error("SCREENSHOT: Esc-Menü fehlt")
		return
	menu.open()
	if _menu == "pause":
		return
	menu.show_settings()
	if _menu.begins_with("licenses"):
		menu.settings.show_licenses()
		menu.settings.license_screen.select_tab(_menu.get_slice(":", 1).to_int())


## Hauptmenü (M5.6b) mit festen Beispiel-Spielständen statt der echten Dateien; der Schwenk über
## das Titelbild steht. title_new zeigt die Warnung vor dem Überschreiben von Platz 1.
func _setup_title(inst: Node) -> void:
	var app: App = inst as App
	if app == null or app.title == null:
		push_error("SCREENSHOT: Hauptmenü fehlt (--scene=res://scenes/app.tscn?)")
		return
	var title: TitleScreen = app.title
	title.animate = false
	title.pan_time = 9.0
	title.set_background(0)
	var infos: Array[SaveSlots.SlotInfo] = []
	for i: int in SaveSlots.SLOT_COUNT:
		var info: SaveSlots.SlotInfo = SaveSlots.SlotInfo.new()
		info.slot = i + 1
		info.used = i < 2
		info.saved_unix = 1795000000.0 - 86400.0 * i
		info.play_time_s = 5400.0 / float(i + 1)
		info.felled = 2.4e7 / pow(40.0, i)
		info.progress_log = WorldMood.progress_of(info.felled, GameManager.defs.target_trees)
		info.tier = 5 - 4 * i
		info.tool_level = 10 - 6 * i
		info.too_old = _menu == "title_old" and i == 2
		info.corrupt = info.too_old
		infos.append(info)
	title.set_infos(infos)
	match _menu:
		"title_new":
			title.open_new_game()
			title.slots_panel.main_button(1).pressed.emit()
		"title_load", "title_old":
			title.open_load_game()
		"title_settings":
			title.open_settings()
		"title_licenses":
			title.open_licenses()


## Wachstumsstrategie öffnen (--tree) bzw. das Klemmbrett (--overview), nach dem Aufwärmen
## (die Ansicht braucht ihre Größe).
func _setup_tree(inst: Node) -> void:
	if _overview:
		var board: ClipboardView = inst.find_child("ClipboardView", true, false) as ClipboardView
		if board != null:
			board.set_open(true)
	if _shop != "":
		ScreenshotShop.setup(inst, _shop)
	ScreenshotEndless.setup(inst, _endless)
	ScreenshotMap.setup(inst, _map)
	if _tree == "":
		return
	var view: SkillTreeView = inst.find_child("SkillTree", true, false) as SkillTreeView
	if view == null:
		push_error("SCREENSHOT: Wachstumsstrategie fehlt")
		return
	view.set_open(true)
	if _tree.begins_with("hover:"):
		var id: String = _tree.get_slice(":", 1)
		if id == "recommended":
			id = view.recommended_node()
		view.focus_node(id)
		view.hover_node(id)
	print("SCREENSHOT: Wachstumsstrategie offen (%s), Zoom %.2f" % [_tree, view.zoom])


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
