class_name ScreenshotMap
extends RefCounted
## Screenshot-Zustände der großen Karte und der Minimap (M6 Teil 4, ausgelagert aus
## `tools/screenshot.gd`, Dateigrenze). `--map=<art>`:
## - `big`     große Karte (M) offen, Ausgangsansicht: das ganze Konzessionsgebiet,
## - `markers` große Karte nah am Basislager, Markierungen gesetzt, Art „Rodung geplant“ gewählt,
##             Zeiger auf einer Markierung,
## - `mini`    nur das HUD mit der Minimap, der Spieler steht im Werksgelände,
## - `staff`   Reiter „Personal“ (M6 Teil 3): Liste der Belegschaft und des Werks-Personals,
## - `staffdeploy` dasselbe, die Liste bis zu den Einsätzen gescrollt,
## - `staffzone` Karte nah am Rodungsrand mit den Gebieten der Einsätze, eine Art gewählt und ein
##             Rechteck halb aufgezogen.
## Der Spielstand bekommt dafür ein Werk (Annahme, Säge, Lager, Verladestation mit Lkw-Route),
## Plantage-Chunks, einen Kollegen und Markierungen.

const ARTS: PackedStringArray = ["big", "markers", "mini", "staff", "staffdeploy", "staffzone"]
## Markierungen: [Art, x, z] in Weltmetern.
const MARKS: Array = [
	["pin", -34.0, -46.0],
	["cut", 150.0, -70.0],
	["cut", 175.0, -40.0],
	["stock", 36.0, 92.0],
	["build", 118.0, 78.0],
	["avoid", -130.0, -90.0],
	["pin", 210.0, 150.0],
]


static func handles(mode: String) -> bool:
	return ARTS.has(mode)


## true, wenn die große Karte in diesem Zustand das ganze Bild deckt (Ticker bleibt leer).
static func covers(mode: String) -> bool:
	return mode != "" and mode != "mini"


## Stellt Werk, Plantage, Kollegen und Markierungen her (vor dem Schnappschuss).
static func prepare(session: GameSession, mode: String) -> void:
	if mode == "":
		return
	var st: GameState = session.state
	if mode.begins_with("staff"):
		_prepare_staff(st)
	st.progress.piles.crews = {"carrier": 6}
	st.progress.piles.backlog_st = 420.0
	st.progress.piles.backlog_value = 126.0
	for c: Vector2i in [
		Vector2i(-4, 2), Vector2i(-3, 1), Vector2i(-3, 2), Vector2i(-2, 1), Vector2i(-2, 2)
	]:
		st.progress.plantation.lots.append([c.x, c.y, 0, "hand", Plantation.bits_empty(), 1000])
	var join: Dictionary = GameCommand.join("Kollegin")
	join["player"] = "p-kollegin"
	session.apply(join)
	var mate: PlayerState = st.player("p-kollegin")
	if mate != null:
		mate.x = 92.0
		mate.z = -22.0
		mate.yaw = 2.2
	for m: Array in MARKS:
		var r: CommandResult = session.apply(
			GameCommand.map_mark(m[0] as String, m[1] as float, m[2] as float)
		)
		if not r.ok:
			push_error("SCREENSHOT: Markierung abgelehnt: %s" % r.reason)
	print("SCREENSHOT: Karte %s, %d Markierungen" % [mode, st.progress.markers.count()])


## Baut das Werk (nach dem Laden des Spielstands: ein geladenes Werk prüft jedes Teil gegen
## Bauland und Freischaltung, das Demo-Werk liegt auf Wald).
static func _build_works(st: GameState) -> void:
	var fd: DefsFactory3.Factory3Def = GameManager.defs.factory3
	var w: FactoryWorks = FactoryWorks.new(fd)
	w.map.add(FactoryMap.Part.make("intake", 60, -40))
	w.map.add(FactoryMap.Part.make("sawmill", 66, -40))
	w.map.add(FactoryMap.Part.make("storage_s", 76, -40))
	w.map.add(FactoryMap.Part.make("storage_s", 76, -34))
	var station: int = w.map.add(FactoryMap.Part.make("truck_station", 86, -40))
	w.set_route(station, FactoryLogistics.MARKET_TRADER, 2)
	var path: FactoryLogistics.Path = FactoryLogistics.Path.new()
	path.off_cm = 6000
	path.road_cm = 24000
	w.set_path(station, path)
	st.works = w


## Rechnet die Geländebilder fertig (in jedem Zustand) und öffnet bei `big`/`markers` die Karte in
## [param inst].
static func setup(inst: Node, mode: String) -> void:
	# Das Hintergrund-Backen soll in jedem Zustand fertig sein, damit die Minimap im HUD das
	# Gelände zeigt (im Spiel dauert es unter einer Sekunde).
	var ui: MapUi = inst.find_child("MapUi", true, false) as MapUi
	if ui == null:
		if mode != "":
			push_error("SCREENSHOT: Karte fehlt in der Szene")
		return
	MapTexture.bake_now()
	ui.hud.minimap().redraw_content()
	if mode == "":
		return
	_build_works(GameManager.session.state)
	if mode == "mini":
		ui.refresh_minimap()
		return
	ui.view.set_open(true)
	if mode.begins_with("staff"):
		_setup_staff(ui.view, mode)
		return
	if mode == "markers":
		var v: MapView = ui.view
		v.palette.select("cut")
		v.canvas.set_view(Vector2(60.0, 10.0), 0.85)
		var hot: MapMarkers.Marker = v.canvas.markers[1]
		# Der echte Mauszeiger soll den gestellten Zeiger nicht überschreiben.
		v.canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.canvas.hot_marker = hot.id
		v._on_hovered(hot.pos(), v.tr("MAP_MARK_CUT"))
		v.canvas.queue_redraw()


## Personal für die Staff-Zustände: Köpfe aller Arten, angeheuertes Werks-Personal, Budget.
static func _prepare_staff(st: GameState) -> void:
	st.capital = 4.0e7
	for id: String in ["p5", "p6", "p7"]:
		st.bought[id] = 12
	st.bought["p8"] = 2
	st.progress.plantation.staff = {"gardener": 8, "crawler": 1, "harvest": 3}
	st.progress.roster.hired = {"dispatcher": 2, "wildlife": 2, "security": 3}


## Karte im Personal-Reiter: Einsätze erteilen (über die Befehle) und die Ansicht stellen.
static func _setup_staff(v: MapView, mode: String) -> void:
	var session: GameSession = GameManager.session
	var snap: MapModel.Snapshot = v.provider.call()
	var rho: float = session.eco.concession(session.state).front_radius(session.state.felled)
	var part: Dictionary[String, Variant] = {}
	for f: MapModel.Feature in snap.features:
		if f.part_id >= 0 and not part.has(f.kind):
			part[f.kind] = f
	var edge: float = rho * 0.5
	var cmds: Array[Dictionary] = [
		GameCommand.staff_assign("p5", 6, "clear", _zone(Vector2(rho * 0.95, -30.0), 50, 40)),
		GameCommand.staff_assign("gardener", 5, "plant", _zone(Vector2(-rho * 0.6, 90.0), 40, 30)),
		GameCommand.staff_assign("harvest", 2, "tend", _zone(Vector2(-rho * 0.3, 20.0), 36, 26)),
		GameCommand.staff_assign(
			"wildlife", 1, "habitat", _zone(Vector2(-rho * 0.6, -40.0), 44, 34)
		),
		GameCommand.staff_assign("pr", 1, "narrative"),
	]
	var intake: MapModel.Feature = part.get(MapModel.K_INTAKE) as MapModel.Feature
	var station: MapModel.Feature = part.get(MapModel.K_STATION) as MapModel.Feature
	if intake != null:
		cmds.append(GameCommand.staff_assign("carrier", 4, "deliver", {"target": intake.part_id}))
		cmds.append(GameCommand.staff_assign("security", 1, "guard", _zone(intake.pos, 56, 40)))
	if station != null:
		cmds.append(
			GameCommand.staff_assign("dispatcher", 1, "dispatch", {"target": station.part_id})
		)
	session.state.bought["p8"] = 2
	session.state.progress.roster.hired["pr"] = 1
	for c: Dictionary in cmds:
		var r: CommandResult = session.apply(c)
		if not r.ok:
			push_error("SCREENSHOT: Einsatz abgelehnt: %s (%s)" % [r.reason, c["args"]])
	v.set_staff_mode(true)
	v.refresh()
	v.canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.canvas.set_view(Vector2(rho * 0.3, 20.0), maxf(rho / 330.0, 0.5))
	if mode == "staffdeploy":
		v.staff_panel.fit_height(520.0)
		v.staff_panel.scroll_to_end()
		return
	if mode == "staffzone":
		var edge_pt: Vector2 = Vector2(edge, 0.0)
		v.canvas.set_view(Vector2(rho * 0.74, 0.0), maxf(rho / 700.0, 0.4))
		v.staff_panel.arm("p6")
		v.canvas.hot_staff = session.state.progress.roster.all()[0].id
		var from: Vector2 = Vector2(rho * 0.55, 50.0)
		v.canvas.staff_preview = Rect2(from.snapped(Vector2(2, 2)), Vector2(110.0, 70.0))
		v.canvas.queue_redraw()
		v._on_hovered(edge_pt, "")


## Gebiet mit Mittelpunkt [param c] und Seitenlängen [param w] × [param h] Feldern (2-m-Raster).
static func _zone(c: Vector2, w: int, h: int) -> Dictionary:
	var cx: int = roundi(c.x / 2.0)
	var cz: int = roundi(c.y / 2.0)
	return {
		"cx0": cx - floori(w / 2.0),
		"cz0": cz - floori(h / 2.0),
		"cx1": cx - floori(w / 2.0) + w - 1,
		"cz1": cz - floori(h / 2.0) + h - 1,
	}
