class_name ScreenshotMap
extends RefCounted
## Screenshot-Zustände der großen Karte und der Minimap (M6 Teil 4, ausgelagert aus
## `tools/screenshot.gd`, Dateigrenze). `--map=<art>`:
## - `big`     große Karte (M) offen, Ausgangsansicht: das ganze Konzessionsgebiet,
## - `markers` große Karte nah am Basislager, Markierungen gesetzt, Art „Rodung geplant“ gewählt,
##             Zeiger auf einer Markierung,
## - `mini`    nur das HUD mit der Minimap, der Spieler steht im Werksgelände.
## Der Spielstand bekommt dafür ein Werk (Annahme, Säge, Lager, Verladestation mit Lkw-Route),
## Plantage-Chunks, einen Kollegen und Markierungen.

const ARTS: PackedStringArray = ["big", "markers", "mini"]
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


## Stellt Werk, Plantage, Kollegen und Markierungen her (vor dem Schnappschuss).
static func prepare(session: GameSession, mode: String) -> void:
	if mode == "":
		return
	var st: GameState = session.state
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
