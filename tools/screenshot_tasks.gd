class_name ScreenshotTasks
extends RefCounted
## Screenshot-Zustände für die erste Kette (Fabrik-Umbau Paket B, `docs/PLAN_FABRIK_UMBAU.md`
## 3.5), ausgelagert aus `tools/screenshot.gd` (Dateigrenze). Argument `--hand=aufgabe:<art>`
## (verteilt von [ScreenshotHand]); die Zustände heißen in der Suite `aufgaben_*`, `einlegen_*`,
## `werk_handbetrieb`:
## - `start`        nach dem Kauf „Bauholz“, zu Fuß: Aufgabenliste, Hinweis „B“, Pfeil,
## - `annahme`      Bau-Modus offen, leeres Werk: Ghost der Annahme auf geprüftem Bauland, Pfeil,
## - `laeuft`       Kette ohne Heizwerk läuft (Handbetrieb), Schritt „erstes Brett“,
## - `einlegen`     Trage mit Stämmen vor der Annahme: „E – Stämme einlegen“,
## - `handbetrieb`  Säge ohne Kraftwerk mit Bändern und Teilen, Bretter laufen ins Lager.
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
static func prepare_state(_spec: String, st: GameState) -> void:
	st.capital = 5.0e4
	st.refinement_level = 1


## Welt einrichten. false bei einem Fehler (Meldung per push_error).
static func setup(spec: String, world: GameWorld) -> bool:
	var s: GameSession = GameManager.session
	var build: BuildMode = world.get_node_or_null("BuildMode") as BuildMode
	var list: FactoryTaskList = _list(world)
	if list == null or build == null:
		push_error("SCREENSHOT: --hand=aufgabe:%s: Liste oder Bau-Modus fehlt" % spec)
		return false
	match spec:
		"start":
			var at: Vector2i = FactoryTasks.START_CELL
			_view(world, at, 12.0, 1.7, -0.12, 0.0)
		"annahme":
			_view(world, FactoryTasks.START_CELL, 12.0, 1.7, -0.12, 0.0)
			build.require_captured_mouse = false
			if not build.set_active(true):
				push_error("SCREENSHOT: --hand=aufgabe:annahme: Bau-Modus nicht möglich")
				return false
			var cell: Vector2i = FactoryTasks.suggest_cell(
				s, s.state.works, FactoryTasks.INTAKE, FactoryTasks.START_CELL
			)
			build.tool.select_group(1)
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
		_:
			push_error("SCREENSHOT: unbekannter Aufgaben-Zustand: %s" % spec)
			return false
	world.sync(true)
	# Liste und Pfeil sofort auswerten (sonst erst nach dem ersten Zeitschritt).
	list.build_seen = list.build_seen or build.active
	list.refresh()
	return true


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
