class_name ScreenshotBuild
extends RefCounted
## Screenshot-Zustände für den Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7), ausgelagert
## aus `tools/screenshot.gd` (Dateigrenze). Argument `--hand=bau:<art>` (verteilt von
## [ScreenshotHand]); die Zustände heißen in der Suite `bau_*`:
## - `ghost_ok`      Sägewerk-Ghost unter der Annahme: türkis, Port-Pfeile, grüne Marke, Preis,
## - `ghost_bad`     dasselbe Teil auf belegtem Feld: koralle, Grund als Satz mit Symbol,
## - `ghost_locked`  gesperrtes Teil (Hacker) auf freiem Feld: Schloss, Hinweis auf den Knoten,
## - `belt`          Band im Zug als L-Pfad von der Säge zum Heizwerk (Kegel zeigen die Richtung),
## - `row`           Reihe aus fünf Sägewerken im Zug mit Abstand,
## - `hotbar`        Hotbar mit gesperrten Teilen und Beschreibung (Gruppe Holz, Hacker gewählt),
## - `demolish`      Abriss-Modus: Opfer rot, Banner, Erstattung am Schild,
## - `card`          Werks-Karte des Sägewerks mit Ist/Soll, Rezept, Schicht und Status,
## - `card_belt`     Werks-Karte eines Bands (Stufen) – klein und ohne Maschinen,
## - `menue`         Q-Menü, Reiter Produktion, Sägewerk überfahren (Preis, braucht → liefert),
## - `menue_logistik` Q-Menü, Reiter Logistik, Zusammenführung überfahren,
## - `schnellleiste` Schnellleiste 1 bis 0 mit Vorschaubildern, gesperrtem Teil und Ghost,
## - `band_klick`    Band Klick → Klick: Anfang an der Annahme gesetzt, Vorschau mit Port-Pfeilen,
## - `band_kurve`    Fortsetzung am offenen Bandende: das Endstück wird zur Kurve,
## - `band_zusammenfuehrung` seitliches Auftreffen auf ein Band: Zusammenführung als Ghost,
## - `schild_teil`   Schild am Fadenkreuz nennt die anvisierte Annahme, nicht das Sägewerk,
## - `blueprint`     Blaupause (Annahme + Säge) als Ghost an anderer Stelle,
## - `net`           überlastetes Netz (Heizwerk, fünf Sägewerke): Kreis orange, Netz-Chip
##   „drosselt“ im Bau-HUD (M5.11 Teil 2),
## - `plant_ghost`   Kohlekraftwerk als Ghost: sein 120-m-Kreis am Ghost.
## Der Spieler steht westlich des Werks und blickt nach Osten; das Ziel des Ghosts setzt
## [member BuildMode.forced_aim] (Fadenkreuz-Blick gibt es in der Aufnahme nicht).

## Feld der Annahme (Betriebsgelände, immer Bauland).
const CX: int = 60
const CZ: int = -38
## Blickhöhe und Nicken der Kamera; Abstand (m) westlich der Annahme.
const EYE_M: float = 1.7
const PITCH: float = -0.2
const BACK_M: float = 10.0
## Sekunden, die das Werk vor der Aufnahme läuft (Werks-Karte mit Raten).
const RUN_S: float = 150.0


## Spielstand vor dem Start: Kapital, Bauholz, Abholer, Knoten.
static func prepare_state(spec: String, st: GameState) -> void:
	st.capital = 5.0e4
	st.refinement_level = 1
	st.bought["p1"] = 20
	st.progress.piles.crews = {"carrier": 40}
	if spec == "blueprint":
		st.upgrades["blueprints"] = true
	if spec == "plant_ghost":
		st.capital = 1.0e6
		st.upgrades["charcoal"] = true
	if ScreenshotBuildGround.handles(spec):
		ScreenshotBuildGround.prepare_state(st)
	if ScreenshotInfo.handles(spec):
		ScreenshotInfo.prepare_state(spec, st)
	if spec == "card" or spec == "card_belt":
		st.upgrades["trucks"] = true


## Legt den Bau-Modus für die Aufnahme auf das Gelände der Welt (das Spiel baut nur in der Basis,
## der Bau-Modus ist in der Welt aus; die Aufnahmen dieser Datei zeigen das Werk in der Welt).
static func bind_world(build: BuildMode, world: GameWorld) -> void:
	var space: BuildSpace = BuildSpace.new()
	space.parent = world
	space.origin = world.origin
	space.rig = world.rig
	space.ground = Callable(world.renderer.terrain, "height")
	space.input_ok = func() -> bool: return true
	build.bind_space(space)
	if build.ghost != null:
		build.ghost.flat = false
		build.ghost.setup(world.origin, world.renderer.terrain, GameManager.defs.factory3)


## Welt einrichten. false bei einem Fehler (Meldung per push_error).
static func setup(spec: String, world: GameWorld) -> bool:
	var build: BuildMode = world.get_tree().root.find_child("BuildMode", true, false) as BuildMode
	var ui: BuildUi = world.get_parent().find_child("BuildUi", true, false) as BuildUi
	if build == null or ui == null:
		push_error("SCREENSHOT: --hand=bau:%s: Bau-Modus fehlt in der Szene" % spec)
		return false
	if ScreenshotInfo.handles(spec):
		return ScreenshotInfo.setup(spec, world)
	bind_world(build, world)
	_view(world, spec)
	build.require_captured_mouse = false
	if not build.set_active(true):
		push_error("SCREENSHOT: --hand=bau:%s: Bau-Modus nicht möglich" % spec)
		return false
	var s: GameSession = GameManager.session
	var tool: BuildTool = build.tool
	if ScreenshotBuildGround.handles(spec):
		var ok: bool = ScreenshotBuildGround.setup(spec, build)
		world.sync()
		# Geräumte Felder: die Stumpf-Chunks werden sofort neu geschrieben.
		world.renderer.flush()
		return ok
	match spec:
		"ghost_ok":
			_apply(s, GameCommand.f3_place("intake", CX, CZ))
			_pick(tool, "sawmill")
			_aim(build, CX, CZ + 2)
		"ghost_bad":
			_apply(s, GameCommand.f3_place("intake", CX, CZ))
			_pick(tool, "intake")
			_aim(build, CX, CZ)
		"ghost_locked":
			_pick(tool, "chipper")
			_aim(build, CX + 2, CZ + 2)
		"belt":
			_line(s)
			_pick(tool, "belt")
			_aim(build, CX + 3, CZ + 6)
			tool.press()
			_aim(build, CX + 9, CZ + 9)
		"row":
			_pick(tool, "sawmill")
			_aim(build, CX + 2, CZ - 6)
			tool.press()
			tool.wheel(1, false, false)
			_aim(build, CX + 2, CZ + 3)
		"hotbar":
			_line(s)
			_pick(tool, "chipper")
			_aim(build, CX + 2, CZ + 6)
		"demolish":
			_line(s)
			tool.toggle_demolish()
			_aim(build, CX, CZ + 2)
		"card", "card_belt":
			if not _setup_card(s, build, ui, spec == "card_belt"):
				return false
		"menue", "menue_logistik":
			_setup_menu(s, build, ui, spec == "menue_logistik")
		"schnellleiste":
			_line(s)
			tool.assign_slot(9, "chipper")
			_pick(tool, "sawmill")
			_aim(build, CX + 2, CZ + 6)
		"band_klick", "band_kurve", "band_zusammenfuehrung":
			_setup_belt_link(s, build, spec)
		"band_auto_u", "band_auto_umweg", "band_auto_rot", "band_port_snap":
			_setup_belt_auto(s, build, spec)
		"schild_teil":
			_apply(s, GameCommand.f3_place("intake", CX, CZ))
			_pick(tool, "sawmill")
			_aim(build, CX, CZ)
			build.forced_hover = true
		"blueprint":
			if not _setup_blueprint(s, build):
				return false
		"net":
			if not _setup_net(s, build):
				return false
		"plant_ghost":
			_line(s)
			_pick(tool, "power_coal")
			_aim(build, CX + 14, CZ + 10)
		_:
			push_error("SCREENSHOT: unbekannter Bau-Zustand: %s" % spec)
			return false
	# Die Aufnahme läuft ohne Ticks (eingefroren): die Werksansicht gleicht sich sonst nie mit den
	# eben gesetzten Teilen ab und zeigt nichts.
	world.sync()
	return true


## Kamera: westlich der Annahme, Blick nach Osten; nahe Zustände stehen näher und höher.
static func _view(world: GameWorld, spec: String) -> void:
	if ScreenshotBuildGround.handles(spec):
		var cam: Dictionary = ScreenshotBuildGround.view(spec)
		var yaw: float = cam["yaw"]
		var cam_x: float = cam["x"]
		var cam_z: float = cam["z"]
		var eye_h: float = cam["eye"]
		var pitch_c: float = cam["pitch"]
		world.teleport(cam_x, cam_z, yaw)
		world.rig.set_height(eye_h)
		world.rig.set_look(yaw, pitch_c)
		world.renderer.flush()
		world.get_viewport().warp_mouse(Vector2(6.0, 360.0))
		return
	var back: float = BACK_M
	var eye: float = EYE_M
	var pitch: float = PITCH
	var side: float = 1.0
	if spec == "belt":
		back = 3.5
		eye = 3.2
		pitch = -0.5
		side = 9.0
	elif spec == "net" or spec == "plant_ghost":
		back = 20.0
		eye = 6.0
		pitch = -0.2
		side = -9.0
	elif spec == "row":
		back = 13.0
		eye = 2.6
		pitch = -0.27
	var at: Vector2i = Vector2i(CX, CZ)
	var cell: Vector2 = FactoryWorks.cell_world(at.x, at.y)
	if spec.begins_with("band_"):
		# Von Süden nach Norden (Karte +y): das Band liegt rechts und vor dem Spieler; die
		# Auto-Pfad-Szenen sind größer und werden aus mehr Abstand und Höhe aufgenommen.
		var wide: bool = spec.begins_with("band_auto") or spec == "band_port_snap"
		world.teleport(cell.x + 8.0, cell.y + (24.0 if wide else 10.0), 0.0)
		world.rig.set_height(11.0 if wide else 6.0)
		world.rig.set_look(0.0, -0.7 if wide else -0.55)
		world.renderer.flush()
		world.get_viewport().warp_mouse(Vector2(6.0, 360.0))
		return
	world.teleport(cell.x - back, cell.y - side, -PI / 2.0)
	world.rig.set_height(eye)
	world.rig.set_look(-PI / 2.0, pitch)
	world.renderer.flush()
	# Die Maus steht außerhalb der Tafeln (sonst zeigt sie einen Tooltip der Werks-Karte).
	world.get_viewport().warp_mouse(Vector2(6.0, 360.0))


static func _apply(s: GameSession, cmd: Dictionary) -> CommandResult:
	var res: CommandResult = s.apply(cmd)
	if not res.ok:
		push_error("SCREENSHOT: Bau-Befehl abgelehnt: %s" % res.reason)
	return res


static func _pick(tool: BuildTool, type: String) -> void:
	tool.select_type(type)


static func _aim(build: BuildMode, cx: int, cz: int) -> void:
	build.forced_aim = Vector2i(cx, cz)
	build.tool.set_aim(cx, cz)


## Annahme, Sägewerk und Heizwerk wie in der Anleitung (Späne-Ausgang noch ohne Band).
static func _line(s: GameSession) -> FactoryChain.Line:
	var line: FactoryChain.Line = FactoryChain.saw_line(s, CX, CZ)
	if line.error != "":
		push_error("SCREENSHOT: Säge-Zeile: %s" % line.error)
	return line


static func _setup_card(s: GameSession, build: BuildMode, ui: BuildUi, belt: bool) -> bool:
	var line: FactoryChain.Line = _line(s)
	if line.error != "":
		return false
	FactoryChain.ignite(s, line.plant)
	# Lager -> Verladestation -> Händler: ohne Abnehmer fließt im Gleichgewicht nichts.
	var station: int = FactoryChain.place(s, "truck_station", CX - 2, CZ + 12)
	FactoryChain.link(s, line.store, "out_main", station, "in")
	_apply(s, GameCommand.station_route(station, "trader", 1))
	var t: float = 0.0
	while t < RUN_S:
		s.advance(0.5)
		t += 0.5
	var id: int = line.saw
	if belt:
		for pid: int in s.state.works.map.ids():
			if s.state.works.map.part(pid).type == "belt":
				id = pid
				break
	build.forced_aim = Vector2i(CX, CZ + 2)
	return ui.card.open(id)


static func _setup_blueprint(s: GameSession, build: BuildMode) -> bool:
	var line: FactoryChain.Line = _line(s)
	if line.error != "":
		return false
	_apply(s, GameCommand.blueprint_save(CX, CZ, CX + 1, CZ + 3, 0, 0, "Säge klein"))
	build.tool.select_type("bp:0")
	_aim(build, CX + 6, CZ + 4)
	build.tool.rotate_part(1)
	return true


## Heizwerk mit fünf Sägewerken (25 MW gegen 20 MW), Stämme in den Sägen: das Netz drosselt (79 %).
## Das Fadenkreuz liegt auf einem Sägewerk, der Netz-Chip nennt Bedarf und Drosselung.
static func _setup_net(s: GameSession, build: BuildMode) -> bool:
	var line: FactoryChain.Line = _line(s)
	if line.error != "":
		return false
	var saws: PackedInt32Array = []
	var w: FactoryWorks = s.state.works
	for i: int in 4:
		var why: Array[String] = []
		var id: int = FactoryChain.place(s, "sawmill", CX + 12 + 3 * i, CZ + 5, 0, "saw", why)
		if id >= 0:
			FactoryChain.place(s, "storage_s", CX + 12 + 3 * i, CZ + 7, 0, "", why)
		if id < 0 or why[0] != "":
			push_error("SCREENSHOT: Sägewerk %d nicht setzbar: %s" % [i, why[0]])
			return false
		saws.append(id)
	saws.append(line.saw)
	var pi: int = w.sim.power.plant_index(line.plant)
	for t: int in 40:
		for id: int in saws:
			w.sim.insert_log(id, w.sim.code_of("log", 30))
		w.sim.power.pl_pool[pi] = w.sim.power.pl_cap[pi]
		s.advance(0.5)
	var at: FactoryMap.Part = w.map.part(saws[1])
	_aim(build, at.cx, at.cz)
	build.hover_id = saws[1]
	return true


## Q-Menü: Reiter Produktion (Sägewerk überfahren) bzw. Logistik (Zusammenführung überfahren).
static func _setup_menu(s: GameSession, build: BuildMode, ui: BuildUi, logistics: bool) -> void:
	_line(s)
	var tool: BuildTool = build.tool
	_pick(tool, "merger" if logistics else "sawmill")
	ui.menu.open(tool)
	ui.menu.hover("merger" if logistics else "sawmill")
	ui.menu.hover_locked = true


## Auto-Pfad (Kette 2): Anfang gesetzt, das Ziel setzt das Fadenkreuz. `band_auto_u`:
## Sägewerk-Ausgang nach Süden, Lager im Norden (U-Bogen), `band_auto_umweg`: um eine Maschine
## herum, `band_auto_rot`: Ziel mit Bändern zugemauert (rot ab der Stelle), `band_port_snap`:
## gezielt wird das Feld vor dem Eingang, der Port rastet ein.
static func _setup_belt_auto(s: GameSession, build: BuildMode, spec: String) -> void:
	var tool: BuildTool = build.tool
	var start: Vector2i = Vector2i.ZERO
	var goal: Vector2i = Vector2i.ZERO
	match spec:
		"band_auto_u":
			FactoryChain.place(s, "sawmill", CX + 2, CZ + 8, 0, "saw")
			FactoryChain.place(s, "storage_s", CX + 6, CZ, 0)
			start = Vector2i(CX + 2, CZ + 8)
			goal = Vector2i(CX + 6, CZ)
		"band_auto_umweg":
			FactoryChain.place(s, "intake", CX, CZ + 2)
			FactoryChain.place(s, "sawmill", CX + 4, CZ + 2, 0, "saw")
			FactoryChain.place(s, "storage_s", CX + 10, CZ + 2, 0)
			start = Vector2i(CX, CZ + 2)
			goal = Vector2i(CX + 10, CZ + 2)
		"band_auto_rot":
			FactoryChain.place(s, "intake", CX, CZ + 2)
			for c: Vector2i in [Vector2i(8, 2), Vector2i(10, 2), Vector2i(9, 1), Vector2i(9, 3)]:
				_apply(s, GameCommand.f3_place("belt", CX + c.x, CZ + c.y, 0))
			start = Vector2i(CX, CZ + 2)
			goal = Vector2i(CX + 9, CZ + 2)
		_:
			FactoryChain.place(s, "intake", CX, CZ + 2)
			var id: int = FactoryChain.place(s, "sawmill", CX + 8, CZ + 6, 0, "saw")
			start = Vector2i(CX, CZ + 2)
			goal = Vector2i(CX + 8, CZ + 6)
			var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
			for port: FactoryNet.Port in FactoryNet.ports_of(s.defs.factory3, w.map.part(id)):
				if port.is_input:
					goal = FactoryBuild.outside_cell(port)
	_pick(tool, "belt")
	_aim(build, start.x, start.y)
	tool.refresh()
	tool.press()
	tool.release()
	_aim(build, goal.x, goal.y)


## Band Klick → Klick: Anfang schon gesetzt, das Ziel setzt der Zustand per Fadenkreuz.
## `band_klick`: Annahme → Sägewerk, `band_kurve`: Band endet offen, die Fortsetzung biegt ab,
## `band_zusammenfuehrung`: das neue Band trifft seitlich auf ein Band.
static func _setup_belt_link(s: GameSession, build: BuildMode, spec: String) -> void:
	var tool: BuildTool = build.tool
	var start: Vector2i = Vector2i.ZERO
	var goal: Vector2i = Vector2i.ZERO
	match spec:
		"band_klick":
			FactoryChain.place(s, "intake", CX, CZ)
			FactoryChain.place(s, "sawmill", CX + 7, CZ + 5, 0, "saw")
			start = Vector2i(CX + 1, CZ)
			goal = Vector2i(CX + 7, CZ + 5)
		"band_kurve":
			_apply(s, GameCommand.f3_belt(CX, CZ + 2, CX + 5, CZ + 2, 0, 1, 0, 3, 3))
			start = Vector2i(CX + 5, CZ + 2)
			goal = Vector2i(CX + 5, CZ + 7)
		_:
			_apply(s, GameCommand.f3_belt(CX, CZ + 2, CX + 8, CZ + 2, 0, 1, 0, 3, 3))
			start = Vector2i(CX + 4, CZ + 8)
			goal = Vector2i(CX + 4, CZ + 2)
	_pick(tool, "belt")
	_aim(build, start.x, start.y)
	tool.refresh()
	tool.press()
	tool.release()
	_aim(build, goal.x, goal.y)
