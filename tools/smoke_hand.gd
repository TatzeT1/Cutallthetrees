class_name SmokeHand
extends RefCounted
## Smoke-Test-Schritt „Hand-Station“ (Basis-Umbau B10): in der Basis die Richtplatz-Marke anschauen
## und kaufen, am Sägebock mit dem Minigame einen Gang arbeiten (Perfekt-Treffer, Befehl `hand_work`
## nach der Mindestdauer), dann per F umrüsten und die Kamerafahrt überspringen. Läuft innerhalb von
## [SmokeBase] (Basis aktiv), der Raum-Zwang wird dafür kurz eingeschaltet.

var smoke: Node
var base: BaseWorld


func _init(p_smoke: Node, p_base: BaseWorld) -> void:
	smoke = p_smoke
	base = p_base


func _c(cond: bool, what: String) -> bool:
	return smoke.call("_check", cond, what) as bool


func _frames(n: int) -> void:
	for _i: int in n:
		await smoke.get_tree().process_frame


func _aim(from: Vector2, at: Vector2, look_y: float) -> void:
	var d: Vector2 = at - from
	var pitch: float = atan2(look_y - 1.7, d.length())
	base.rig.place(Vector3(from.x, 0.0, from.y), atan2(-d.x, -d.y), pitch)
	base.report_body()


func run() -> void:
	var s: GameSession = GameManager.session
	var st: GameState = s.state
	var defs: Defs = s.defs
	var old_enforce: bool = defs.base.enforce_rooms
	defs.base.enforce_rooms = true
	st.capital = 1.0e6
	st.refinement_level = 1
	var stations: BaseStations = base.stations
	await _frames(3)
	stations.hand.sync()
	if not _c(stations.hand.spot_id == "saw_bench", "Hand: Richtplatz der ersten Stufe"):
		defs.base.enforce_rooms = old_enforce
		return
	# Marke anschauen: Hinweis „Aufstellen“.
	var g: Vector2 = stations.hand.ghost_center()
	_aim(g + Vector2(0.0, 4.0), g, 0.1)
	stations.probe()
	_c(
		stations.prompt.action == Interaction.Action.HAND_BUY,
		"Hand: Hinweis Aufstellen an der Marke"
	)
	_c(stations.press(), "Hand: E kauft die Station")
	await _frames(2)
	_c(HandStations.is_owned(st, "saw_bench"), "Hand: Sägebock gehört der Basis")
	_c(stations.hand.nodes.has("saw_bench"), "Hand: Sägebock steht in der Szene")
	# Arbeiten: ein Stamm auf der Trage, Station anschauen, E, Perfekt-Treffer.
	st.host().logs = PackedInt32Array([HandLogs.code(1, false)])
	var sd: DefsHandStations.StationDef = defs.base.hand.station("saw_bench")
	var rec: Dictionary = HandStations.record(st, "saw_bench")
	var c: Vector2 = HandStations.center_world(defs, rec, sd)
	var from: Vector2 = c + (-c).normalized() * 2.4
	_aim(from, c, 0.8)
	await _frames(2)
	stations.probe()
	_c(stations.prompt.action == Interaction.Action.HAND_WORK, "Hand: Hinweis Arbeiten am Sägebock")
	_c(stations.press(), "Hand: E startet das Minigame")
	var work: HandWorkControl = stations.work
	if not _c(work.using() and work.game != null, "Hand: Minigame läuft"):
		defs.base.enforce_rooms = old_enforce
		return
	work.paused = true
	var m: Minigame = work.game
	m.advance(m.marks[0] * m.cycle_s)
	work.paused = false
	m.press()
	_c(m.done and m.result == Minigame.RESULT_PERFECT, "Hand: Perfekt-Treffer im Minigame")
	# Mindestdauer abwarten: der Gang geht als Befehl an den Kern.
	var n0: int = GameState._int(HandStations.record(st, "saw_bench"), "n", 0)
	for _i: int in 80:
		st.sim_tick += 1
		work.step(0.05)
		if GameState._int(HandStations.record(st, "saw_bench"), "n", 0) > n0:
			break
	rec = HandStations.record(st, "saw_bench")
	_c(GameState._int(rec, "n", 0) == n0 + 1, "Hand: hand_work vom Kern angenommen")
	_c(GameState._int(rec, "streak", 0) == 1, "Hand: Akkord zählt den Perfekt-Gang")
	_c(st.host().logs.is_empty() and FactoryCarry.count(st.host()) > 0, "Hand: Stamm zu Brettern")
	work.stop()
	_c(not work.using(), "Hand: Arbeit beendet")
	# Umrüsten: F, Kamerafahrt, überspringen.
	_aim(from, c, 0.8)
	await _frames(2)
	stations.probe()
	_c(stations.prompt.alt_action == Interaction.Action.HAND_UPGRADE, "Hand: F-Hinweis Umrüsten")
	_c(stations.press_alt(), "Hand: F rüstet um")
	_c(stations.cinematic.active, "Hand: Kamerafahrt läuft")
	_c(HandStations.is_automated(st, "saw_bench"), "Hand: Kern hat umgerüstet")
	stations.cinematic.step(UpgradeCinematic.MORPH_AT_S + 0.1)
	_c(stations.hand.nodes["saw_bench"].automated, "Hand: Verwandlung zeigt die Maschine")
	stations.cinematic.finish()
	_c(not stations.cinematic.active, "Hand: Kamerafahrt beendet")
	_c(
		smoke.get_viewport().get_camera_3d() == base.rig.camera(),
		"Hand: Kamera der Basis wieder aktiv"
	)
	defs.base.enforce_rooms = old_enforce
	smoke.call("_ok", "Hand: Station gekauft, Minigame-Gang, Umrüsten mit Kamerafahrt")
