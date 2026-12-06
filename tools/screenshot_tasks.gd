class_name ScreenshotTasks
extends RefCounted
## Screenshot-Zustände für die erste Kette (Fabrik-Umbau Paket B, `docs/PLAN_FABRIK_UMBAU.md`
## 3.5), ausgelagert aus `tools/screenshot.gd` (Dateigrenze). Argument `--hand=aufgabe:<art>`
## (verteilt von [ScreenshotHand]); die Zustände heißen in der Suite `aufgaben_*`, `einlegen_*`,
## `werk_handbetrieb`:
## - `start`        nach dem Kauf „Bauholz“, zu Fuß: Aufgabenliste, Hinweis „B“, Pfeil,
## - `ereigniskarte` wie `start` mit offener Prüfer-Karte (Liste rückt darunter, R3-02),
## - `annahme`      Bau-Modus offen, leeres Werk: Ghost der Annahme auf geprüftem Bauland, Pfeil,
## - `laeuft`       Kette ohne Heizwerk läuft (Handbetrieb), Schritt „erstes Brett“,
## - `einlegen`     Trage mit Stämmen vor der Annahme: „E – Stämme einlegen“,
## - `handbetrieb`  Säge ohne Kraftwerk mit Bändern und Teilen, Bretter laufen ins Lager.
## Paket K1 (Zustände `verkauf_*`, `aufgaben_verkauf`, `annahme_*`):
## - `verkauf_station`   Kette mit Verkaufsstelle (umgefärbte Verladestation), Bretter laufen,
## - `verkauf_lager`     Lager mit Brettern, zwei auf der Trage: „E – Entnehmen“, „F – einlegen“,
## - `verkauf_haendler`  Bretter auf der Trage vor dem Holzankauf: „E – Waren verkaufen“,
## - `verkauf_liste`     Schritt 8 (Verkaufsstelle) mit Wie-Zeile und Pfeil,
## - `annahme_info`      Werks-Karte der Annahme mit Zulauf (Abholer da, eine Lieferung),
## - `annahme_lieferung` Meldung „+n Stämme von den Abholern“ über der Annahme.
## Intake-HR (W2/W3, Zustände `rueckezug_annahme`, `hr_tafel`):
## - `rueckezug_annahme`  Rückezüge laden in Abladebuchten an der Annahme ab, Träger bringen Stämme,
## - `hr_tafel`           HR-Tafel offen: Gruppen mit Zielen (Händler, Annahme, Lager).
## Der Spieler steht westlich der Teile und blickt nach Osten.

## Feld der Annahme (Betriebsgelände, immer Bauland) und Blick der Kamera.
const CX: int = 60
const CZ: int = -38
const EYE_M: float = 1.7
const PITCH: float = -0.2
const BACK_M: float = 10.0
## Stämme auf der Trage im Zustand `einlegen`.
const CARRY_LOGS: int = 5


## Spielstand vor dem Start: Geld und der Pfad „Bauholz“ (Stufe 1).
static func prepare_state(spec: String, st: GameState) -> void:
	st.capital = 5.0e4
	st.refinement_level = 1
	if spec == "ereigniskarte":
		# Prüfer-Karte offen: die Aufgabenliste muss darunter stehen (R3-02).
		st.inspector_visible_s = 600.0
	if spec == "verkauf_haendler":
		st.host().goods = {"planks": [3, 4.2]}
	if spec == "annahme_info" or spec == "annahme_lieferung":
		st.progress.piles.crews = {"carrier": 6}
	if spec == "rueckezug_annahme":
		st.progress.piles.backlog_st = ScreenshotLogs.BACKLOG
		st.progress.piles.backlog_value = ScreenshotLogs.BACKLOG * 0.3
		st.progress.piles.crews = {"carrier": 6, "forwarder": 5}
	if spec == "hr_tafel":
		st.progress.piles.crews = {"carrier": 12, "forwarder": 4, "truck": 2}


## Welt einrichten. false bei einem Fehler (Meldung per push_error).
static func setup(spec: String, world: GameWorld) -> bool:
	var s: GameSession = GameManager.session
	var build: BuildMode = world.get_tree().root.find_child("BuildMode", true, false) as BuildMode
	var list: FactoryTaskList = _list(world)
	if list == null or build == null:
		push_error("SCREENSHOT: --hand=aufgabe:%s: Liste oder Bau-Modus fehlt" % spec)
		return false
	ScreenshotBuild.bind_world(build, world)
	match spec:
		"start", "ereigniskarte":
			var at: Vector2i = FactoryTasks.START_CELL
			_view(world, at, 12.0, 1.7, -0.12, 0.0)
			var cards: EventPanel = _cards(world)
			if cards != null:
				cards.refresh()
		"annahme":
			_view(world, FactoryTasks.START_CELL, 12.0, 1.7, -0.12, 0.0)
			build.require_captured_mouse = false
			if not build.set_active(true):
				push_error("SCREENSHOT: --hand=aufgabe:annahme: Bau-Modus nicht möglich")
				return false
			var cell: Vector2i = FactoryTasks.suggest_cell(
				s, s.state.works, FactoryTasks.INTAKE, FactoryTasks.START_CELL
			)
			build.tool.select_type("intake")
			build.forced_aim = cell
			build.tool.set_aim(cell.x, cell.y)
		"laeuft":
			if not _chain(s, 24, 3.0):
				return false
			_view(world, Vector2i(CX, CZ), BACK_M, EYE_M, PITCH, 0.0)
		"einlegen":
			if not _chain(s, 0, 0.0):
				return false
			var line: FactoryMap.Part = s.state.works.map.part_at(CX, CZ)
			var me: PlayerState = s.state.host()
			me.logs = _stems(CARRY_LOGS)
			var c: Vector2i = FactoryMap.center_m(s.defs.factory3.part("intake"), line)
			var wp: Vector2 = FactoryWorks.to_world(Vector2(c))
			world.teleport(wp.x - 4.4, wp.y, -PI / 2.0)
			world.sync(true)
			ScreenshotHand._look_at(world, wp.x, 0.9, wp.y)
			return ScreenshotHand._expect(world, Interaction.Action.WORKS_INSERT, "einlegen")
		"handbetrieb":
			if not _hand_line(s):
				return false
			_view(world, Vector2i(CX, CZ), 16.0, 4.0, -0.3, 6.0)
		"verkauf_station", "verkauf_modell", "verkauf_lager", "verkauf_haendler", "verkauf_liste":
			if not _sales(spec, s, world):
				return false
		"annahme_info", "annahme_lieferung":
			if not _intake(spec, s, world, build):
				return false
		"rueckezug_annahme", "hr_tafel":
			if not _hr(spec, s, world):
				return false
		_:
			push_error("SCREENSHOT: unbekannter Aufgaben-Zustand: %s" % spec)
			return false
	world.sync(true)
	# Liste und Pfeil sofort auswerten (sonst erst nach dem ersten Zeitschritt).
	list.build_seen = list.build_seen or build.active
	list.refresh()
	return true


## Zustände rund um Lager, Verkaufsstelle und Holzankauf (Paket K1).
static func _sales(spec: String, s: GameSession, world: GameWorld) -> bool:
	if spec == "verkauf_haendler":
		return ScreenshotHand._setup_look_trader(world, false)
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	if line.error != "":
		push_error("SCREENSHOT: erste Kette: %s" % line.error)
		return false
	FactoryChain.feed(s, line.intake, 36)
	var sell: int = -1
	if spec == "verkauf_station" or spec == "verkauf_modell":
		sell = FactoryChain.add_sell_point(s, line.store)
		if sell < 0:
			push_error("SCREENSHOT: Verkaufsstelle nicht anschließbar")
			return false
	_advance(s, 30.0 if spec == "verkauf_lager" or spec == "verkauf_liste" else 40.0)
	if spec == "verkauf_station":
		_view(world, Vector2i(CX, CZ + 4), 16.0, 4.0, -0.3, 8.0)
	elif spec == "verkauf_modell":
		# Nahansicht des Modells (Lesbarkeit als Verkauf, Port und Band am Lager).
		var sp: FactoryMap.Part = s.state.works.map.part(sell)
		var sc: Vector2i = FactoryMap.center_m(s.defs.factory3.part("sell_point"), sp)
		var sw: Vector2 = FactoryWorks.to_world(Vector2(sc))
		world.teleport(sw.x - 6.5, sw.y - 4.5, -PI / 2.0)
		world.rig.set_height(3.2)
		world.sync(true)
		ScreenshotHand._look_at(world, sw.x, 1.2, sw.y)
	elif spec == "verkauf_liste":
		_view(world, Vector2i(CX, CZ + 4), 14.0, 1.7, -0.15, 0.0)
	else:
		var part: FactoryMap.Part = s.state.works.map.part(line.store)
		var c: Vector2i = FactoryMap.center_m(s.defs.factory3.part("storage_s"), part)
		var wp: Vector2 = FactoryWorks.to_world(Vector2(c))
		var got: CommandResult = GameManager.submit(GameCommand.teleport(wp.x - 3.2, wp.y, 0.0))
		if not got.ok:
			return false
		var take: CommandResult = GameManager.submit(
			GameCommand.factory_take(line.store, FactoryTasks.GOOD, 2)
		)
		if not take.ok:
			push_error("SCREENSHOT: Entnehmen: %s" % take.reason)
			return false
		world.teleport(wp.x - 3.2, wp.y, -PI / 2.0)
		world.sync(true)
		ScreenshotHand._look_at(world, wp.x, 0.9, wp.y)
		return ScreenshotHand._expect(world, Interaction.Action.WORKS_TAKE, "verkauf_lager")
	return true


## Annahme mit Zulauf: Karte (`annahme_info`) bzw. die Meldung über der Annahme.
static func _intake(spec: String, s: GameSession, world: GameWorld, build: BuildMode) -> bool:
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	if line.error != "":
		push_error("SCREENSHOT: erste Kette: %s" % line.error)
		return false
	var w: FactoryWorks = s.state.works
	FactoryChain.feed(s, line.intake, 4)
	w.offer(12.0, 24.0)
	_advance(s, 6.0)
	if spec == "annahme_lieferung":
		w.offer(14.0, 28.0)
		var part: FactoryMap.Part = w.map.part(line.intake)
		var c: Vector2i = FactoryMap.center_m(s.defs.factory3.part("intake"), part)
		var wp: Vector2 = FactoryWorks.to_world(Vector2(c))
		world.teleport(wp.x - 9.0, wp.y - 3.0, -PI / 2.0)
		world.rig.set_height(1.7)
		world.rig.set_look(-PI / 2.0, -0.12)
		_advance(s, 0.5)
		return true
	var ui: BuildUi = world.get_parent().find_child("BuildUi", true, false) as BuildUi
	build.require_captured_mouse = false
	if ui == null or not build.set_active(true):
		push_error("SCREENSHOT: annahme_info: Bau-Modus nicht möglich")
		return false
	_view(world, Vector2i(CX, CZ), 12.0, 1.7, -0.12, 0.0)
	build.forced_aim = Vector2i(CX, CZ)
	return ui.card.open(line.intake)


## HR-Tafel und Rückezüge an der Annahme (W2/W3): Kette mit Annahme, Zuteilungen per Befehl.
static func _hr(spec: String, s: GameSession, world: GameWorld) -> bool:
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	if line.error != "":
		push_error("SCREENSHOT: erste Kette: %s" % line.error)
		return false
	var target: String = HrBoard.intake_target(line.intake)
	var plan: Array[Array] = [["forwarder", target, 3], ["carrier", target, 2]]
	if spec == "hr_tafel":
		plan = [
			["carrier", target, 5],
			["carrier", HrBoard.TRADER, 3],
			["carrier", HrBoard.STORE, 1],
			["forwarder", target, 2],
			["forwarder", HrBoard.STORE, 1],
			["truck", HrBoard.TRADER, 1],
		]
	for a: Array in plan:
		var r: CommandResult = GameManager.submit(
			GameCommand.hr_assign(a[0] as String, a[1] as String, a[2] as int)
		)
		if not r.ok:
			push_error("SCREENSHOT: hr_assign %s: %s" % [a[0], r.reason])
			return false
	world.sync(true)
	if spec == "hr_tafel":
		var panel: HrPanel = world.get_parent().find_child("HrPanel", true, false) as HrPanel
		if panel == null:
			push_error("SCREENSHOT: HR-Tafel fehlt")
			return false
		panel.set_open(true)
		return true
	var center: Vector2 = s.state.works.part_center(line.intake)
	var out: Vector2 = (-center).normalized()
	var hv: HaulerView = world.logs.haulers
	hv.paused = true
	var ok: bool = hv.pose_unit("forwarder", 0, HaulerView.Phase.UNLOAD, 1.0)
	ok = hv.pose_unit("forwarder", 1, HaulerView.Phase.APPROACH, 0.5) and ok
	ok = hv.pose_unit("forwarder", 2, HaulerView.Phase.TO_DEPOT, 0.97) and ok
	ok = hv.pose_unit("carrier", 0, HaulerView.Phase.TO_DEPOT, 0.99) and ok
	if not ok:
		push_error("SCREENSHOT: Rückezug an der Annahme: Einheit fehlt")
		return false
	var cam: Vector2 = center + out * 24.0 + Vector2(out.y, -out.x) * 14.0
	world.teleport(cam.x, cam.y, 0.0)
	world.sync(true)
	ScreenshotLogs.look(world, center + out * 9.0, 1.2)
	return true


static func _advance(s: GameSession, seconds: float) -> void:
	var t: float = 0.0
	while t < seconds:
		s.advance(0.5)
		t += 0.5


static func _cards(world: GameWorld) -> EventPanel:
	return world.get_parent().find_child("EventPanel", true, false) as EventPanel


static func _list(world: GameWorld) -> FactoryTaskList:
	return world.get_parent().find_child("FactoryTaskList", true, false) as FactoryTaskList


## Kamera: [param back] m westlich und [param side] m südlich des Felds, Blick nach Osten.
static func _view(
	world: GameWorld, at: Vector2i, back: float, eye: float, pitch: float, side: float
) -> void:
	var cell: Vector2 = FactoryWorks.cell_world(at.x, at.y)
	world.teleport(cell.x - back, cell.y - side, -PI / 2.0)
	world.rig.set_height(eye)
	world.rig.set_look(-PI / 2.0, pitch)
	world.renderer.flush()
	# Die Maus steht außerhalb der Tafeln.
	world.get_viewport().warp_mouse(Vector2(6.0, 360.0))


static func _stems(n: int) -> PackedInt32Array:
	var out: PackedInt32Array = []
	for i: int in n:
		out.append(HandLogs.code(i % 3, false))
	return out


## Annahme → Säge → Lager ohne Heizwerk, [param stems] Stämme eingelegt, [param seconds] gelaufen.
static func _chain(s: GameSession, stems: int, seconds: float) -> bool:
	var line: FactoryChain.Line = FactoryChain.basic_line(s, CX, CZ)
	if line.error != "":
		push_error("SCREENSHOT: erste Kette: %s" % line.error)
		return false
	if stems > 0:
		FactoryChain.feed(s, line.intake, stems)
	var t: float = 0.0
	while t < seconds:
		s.advance(0.5)
		t += 0.5
	return true


## Säge ohne Kraftwerk mit Bändern: Annahme → Band → Säge → Band → Lager, die Teile mit Abstand.
static func _hand_line(s: GameSession) -> bool:
	var why: Array[String] = []
	var intake: int = FactoryChain.place(s, "intake", CX, CZ, 0, "", why)
	var saw: int = FactoryChain.place(s, "sawmill", CX, CZ + 6, 0, "saw", why)
	var store: int = FactoryChain.place(s, "storage_s", CX, CZ + 12, 0, "", why)
	if intake < 0 or saw < 0 or store < 0:
		push_error("SCREENSHOT: Handbetrieb-Kette: %s" % why[0])
		return false
	var a: String = FactoryChain.link(s, intake, "out_main", saw, "in")
	var b: String = FactoryChain.link(s, saw, "out_main", store, "in")
	if a != "" or b != "":
		push_error("SCREENSHOT: Handbetrieb-Bänder: %s %s" % [a, b])
		return false
	FactoryChain.feed(s, intake, 120)
	var t: float = 0.0
	while t < 40.0:
		s.advance(0.5)
		t += 0.5
	return true
