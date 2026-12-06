class_name BaseTutorial
extends RefCounted
## Einstiegs-Aufgabenliste ab Spielstart in der Basis (Paket B15, `docs/PLAN_BASIS.md` 5.1):
## Basis -> Teleporter -> Landepad -> Fällen -> Annahme/Röhre -> Heimkehr (H) -> Schacht ->
## Sägebock -> Verkaufsklappe -> Umrüsten. Acht Schritte, jeder an Tatsachen des Spielstands
## festgemacht (kein eigener Spielstand-Eintrag, nichts im Digest): Ort, Fällungen, Röhre,
## Hand-Stationen. Ein späterer erledigter Schritt zieht die früheren nach. Danach übernimmt die
## Leiter Hand -> Automatisierung ([HandLadder]). Reine Logik ohne Nodes.

enum Step { TRAVEL, FELL, INTAKE, HOME, CHUTE, SAW, HATCH, REFIT }
const STEP_COUNT: int = 8
## Stationen der Schritte „Sägebock“ und „Verkaufsklappe“ (IDs in `base.hand.stations`).
const SAW_STATION: String = "saw_bench"
const HATCH_STATION: String = "sell_hatch"
## Übersetzungs-Keys (wörtlich, damit der Test auf tote Keys sie findet).
const STEP_KEYS: PackedStringArray = [
	"TUT_STEP_1",
	"TUT_STEP_2",
	"TUT_STEP_3",
	"TUT_STEP_4",
	"TUT_STEP_5",
	"TUT_STEP_6",
	"TUT_STEP_7",
	"TUT_STEP_8",
]
const HOW_KEYS: PackedStringArray = [
	"TUT_HOW_1",
	"TUT_HOW_2",
	"TUT_HOW_3",
	"TUT_HOW_4",
	"TUT_HOW_5",
	"TUT_HOW_6",
	"TUT_HOW_7",
	"TUT_HOW_8",
]


class Result:
	extends RefCounted
	var done: Array[bool] = []
	## Erster offener Schritt (STEP_COUNT = alles erledigt).
	var current: int = 0

	func is_done() -> bool:
		return current >= STEP_COUNT

	func count_done() -> int:
		var n: int = 0
		for d: bool in done:
			if d:
				n += 1
		return n


static func step_key(step: int) -> String:
	return STEP_KEYS[clampi(step, 0, STEP_COUNT - 1)]


static func how_key(step: int) -> String:
	return HOW_KEYS[clampi(step, 0, STEP_COUNT - 1)]


## Stand der Einführung für den Host-Spieler von [param s].
static func evaluate(s: GameSession) -> Result:
	var r: Result = Result.new()
	r.done.resize(STEP_COUNT)
	r.done.fill(false)
	var st: GameState = s.state
	var me: PlayerState = st.host()
	var d: Array[bool] = r.done
	var in_base: bool = me.in_base()
	var felled: bool = me.felled > 0.0
	for run: WorldRun in st.worlds.values():
		felled = felled or run.felled > 0.0
	var tube_has: bool = st.base.tube.lot_count() > 0 or st.base.tube.acc_stems > 0
	# Stämme, die schon im Schacht-Teil liegen, zählen wie eine Lieferung (die Röhre gab sie ab).
	var chute_has: bool = ChuteTake.stock(s.defs, st) > 0
	var delivered: bool = tube_has or chute_has or st.total_earned > 0.0
	# „Aufstellen und sägen“: Kaufen allein genügt nicht, ein Arbeitsgang muss gelaufen sein.
	var saw: bool = GameState._int(HandStations.record(st, SAW_STATION), "n", 0) > 0
	var hatch: bool = HandStations.is_owned(st, HATCH_STATION)
	var refit: bool = false
	for sd: DefsHandStations.StationDef in s.defs.base.hand.stations:
		refit = refit or HandStations.is_automated(st, sd.id)
	d[Step.TRAVEL] = not in_base or felled or delivered
	d[Step.FELL] = felled or delivered
	d[Step.INTAKE] = delivered
	d[Step.HOME] = delivered and in_base
	d[Step.CHUTE] = d[Step.HOME] and (not me.logs.is_empty() or saw)
	d[Step.SAW] = saw
	d[Step.HATCH] = hatch
	d[Step.REFIT] = refit
	# Fortschritt zieht nach: Sägebock oder später setzt Heimkehr und Schacht voraus.
	for i: int in range(STEP_COUNT - 1, 0, -1):
		if d[i] and i >= Step.SAW:
			d[i - 1] = true
	if d[Step.SAW]:
		for i: int in range(Step.SAW):
			d[i] = true
	r.current = STEP_COUNT
	for i: int in STEP_COUNT:
		if not d[i]:
			r.current = i
			break
	return r
