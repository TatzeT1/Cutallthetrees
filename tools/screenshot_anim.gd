class_name ScreenshotAnim
extends RefCounted
## Screenshot-Zustände für die Betriebsanimation des Werks (Paket K3, Ursache F6), ausgelagert aus
## `tools/screenshot.gd` (Dateigrenze). Argument `--hand=anim:<art>` (verteilt von
## [ScreenshotHand]); die Zustände heißen in der Suite `werk_saege_*`:
## - `laeuft`  Annahme → Band → Säge → Band → Lager im Handbetrieb (kein Kraftwerk), Säge läuft:
##   Blatt in Bewegung, Sägemehl an der Ausgabe, Leuchte grün,
## - `steht`   dieselbe Kette ohne Stämme: Annahme leer, die Säge steht still (kein Sägemehl).
## Der Spieler steht westlich der Säge und blickt nach Osten.

const CX: int = 60
const CZ: int = -38
## Abstand (m) der Kamera westlich der Säge, Höhe, Neigung und Versatz nach Süden.
const BACK_M: float = 4.5
const EYE_M: float = 2.3
const SIDE_M: float = 4.5
const LOOK_Y: float = 1.3


## Spielstand vor dem Start: Geld und der Pfad „Bauholz“ (Stufe 1), wie bei den Aufgaben.
static func prepare_state(_spec: String, st: GameState) -> void:
	st.capital = 5.0e4
	st.refinement_level = 1


## Welt einrichten. false bei einem Fehler (Meldung per push_error).
static func setup(spec: String, world: GameWorld) -> bool:
	var s: GameSession = GameManager.session
	match spec:
		"laeuft":
			if not ScreenshotTasks._hand_line(s):
				return false
			# Die Kette hat 40 s gelaufen; ein paar Sekunden Vorrat in der Annahme genügen.
			FactoryChain.feed(s, _intake_id(s), 40)
		"steht":
			if not _idle_line(s):
				return false
		_:
			push_error("SCREENSHOT: unbekannter --hand=anim:%s" % spec)
			return false
	world.sync(true)
	# Blick schräg von Südwesten auf die Säge (Blatt und Ausgabe sichtbar).
	var saw: Vector2 = FactoryWorks.cell_world(CX, CZ + 6)
	world.teleport(saw.x - BACK_M, saw.y + SIDE_M, 0.0)
	world.rig.set_height(EYE_M)
	world.renderer.flush()
	ScreenshotHand._look_at(world, saw.x, LOOK_Y, saw.y)
	world.get_viewport().warp_mouse(Vector2(6.0, 360.0))
	return true


## Teil-ID der Annahme der Kette bei (CX, CZ).
static func _intake_id(s: GameSession) -> int:
	var p: FactoryMap.Part = s.state.works.map.part_at(CX, CZ)
	return p.id if p != null else -1


## Dieselbe Kette wie im Handbetrieb, aber ohne Stämme.
static func _idle_line(s: GameSession) -> bool:
	var why: Array[String] = []
	var intake: int = FactoryChain.place(s, "intake", CX, CZ, 0, "", why)
	var saw: int = FactoryChain.place(s, "sawmill", CX, CZ + 6, 0, "saw", why)
	var store: int = FactoryChain.place(s, "storage_s", CX, CZ + 12, 0, "", why)
	if intake < 0 or saw < 0 or store < 0:
		push_error("SCREENSHOT: Säge-Kette: %s" % why[0])
		return false
	var a: String = FactoryChain.link(s, intake, "out_main", saw, "in")
	var b: String = FactoryChain.link(s, saw, "out_main", store, "in")
	if a != "" or b != "":
		push_error("SCREENSHOT: Säge-Bänder: %s %s" % [a, b])
		return false
	var t: float = 0.0
	while t < 5.0:
		s.advance(0.5)
		t += 0.5
	return true
