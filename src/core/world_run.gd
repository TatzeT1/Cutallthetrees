class_name WorldRun
extends RefCounted
## Ein Welt-Lauf (Paket B2, `docs/PLAN_BASIS.md` 3.10 und 4.2): der Zustand **einer** Welt in
## ihrer aktuellen Konzession: gefällte Bäume, Crews (gekaufte und erzeugte Produzenten), von Hand
## gefällte Bäume, Handholz, Polter, HR-Tafel, Annahmestellen, Umweltprüfer-Ort und
## Gelände-Änderungen. Der Kern simuliert alle Läufe immer ([Simulation]), unabhängig davon, in
## welcher Szene ein Spieler steht. Firma und Basis stehen in [CompanyState] bzw. [BaseState].
## Reine Daten, keine Logik außer (De-)Serialisierung (Topf Konzern/Welt, Block `worlds.<id>`).
##
## [member run_base_felled] ist der Lauf-Offset: die Statistik-Bäume vor diesem Lauf. Die
## Konzession ([method Concession.apply_run]) zieht ihn von der Front ab, so beginnt jede
## Konzession wieder bei null, obwohl [member felled] der Zähler der Welt bleibt (kumulativ).

## Höchste Konzessionsnummer beim Laden.
const MAX_RUN: int = 1_000_000
## Obergrenze der Annahmestellen-Liste beim Laden (Schutz vor absurden Werten).
const MAX_INTAKES: int = 64

var id: String = DefsWorlds.DEFAULT_ID
## Nummer der Konzession (1 = erste, ein Reset zählt hoch).
var run: int = 1
## Statistik-Bäume vor diesem Lauf (Lauf-Offset).
var run_base_felled: float = 0.0
## Gefällte Bäume dieser Welt insgesamt (Statistik, Zähler der Welt).
var felled: float = 0.0
## Waldlayout, Gelände und Muster dieser Welt ([member DefsWorlds.WorldEntry.seed]).
var seed_value: int = ForestState.DEFAULT_SEED
## Konzessions-Erweiterungen (vorbereitet, [method Concession.world_trees]).
var expansions: int = 0
## Gekaufte Einheiten je Produzent (nur diese zählen für Kosten und Meilensteine).
var bought: Dictionary[String, int] = {}
## Zusätzlich erzeugte Einheiten je Produzent (P8 -> P7, P10-Replikation).
var produced: Dictionary[String, float] = {}
## Von Hand gefällte Bäume abseits der Front ([HandFelled]).
var hand: HandFelled = HandFelled.new()
## Handholz ([HandLogs]) und rohe Gelände-Deltas.
var hand_logs: HandLogs = HandLogs.new()
var terrain_edits: Array = []
## Holzlogistik: Rückstand, Abholer, Hand-Polter ([LogPiles]) und HR-Tafel ([HrBoard]).
var piles: LogPiles = LogPiles.new()
var hr: HrBoard = HrBoard.new()
## Annahmestellen der Welt (Paket B3; roh: `{id, x, z, level}`).
var intakes: Array = []
## Umweltprüfer in der Welt (R3/R5): Ort (Weltmeter), Blickrichtung und Bezugsspieler;
## [member inspector_count] zählt die Auftritte (Hash-Eingabe für den Ort).
var inspector_x: float = 0.0
var inspector_z: float = 0.0
var inspector_yaw: float = 0.0
var inspector_player: String = ""
var inspector_count: int = 0


static func create(p_id: String, p_seed: int = ForestState.DEFAULT_SEED) -> WorldRun:
	var w: WorldRun = WorldRun.new()
	w.id = p_id
	w.seed_value = p_seed
	return w


## Statistik-Bäume seit Beginn der Konzession.
func felled_in_run() -> float:
	return maxf(felled - run_base_felled, 0.0)


## JSON-taugliche Darstellung (Block `worlds.<id>`).
func to_dict() -> Dictionary:
	var bought_out: Dictionary = {}
	for k: String in bought:
		bought_out[k] = bought[k]
	var produced_out: Dictionary = {}
	for k: String in produced:
		# Wie beim Laden: nur positive Bestände (sonst wiche der Hash nach dem Rundlauf ab).
		if produced[k] > 0.0:
			produced_out[k] = produced[k]
	var hp: Dictionary = piles.to_dict()
	var hand_piles: Variant = hp["hand_piles"]
	hp.erase("hand_piles")
	var out: Dictionary = {
		"run": run,
		"run_base_felled": run_base_felled,
		"felled": felled,
		"seed": seed_value,
		"expansions": expansions,
		"bought": bought_out,
		"produced": produced_out,
		"hand_felled": hand.to_dict(),
		"hand_logs": hand_logs.to_dict(),
		"terrain_edits": terrain_edits.duplicate(true),
		"haul": hp,
		"piles": hand_piles,
		"intakes": intakes.duplicate(true),
		"inspector_at":
		{
			"x": inspector_x,
			"z": inspector_z,
			"yaw": inspector_yaw,
			"player": inspector_player,
			"count": inspector_count,
		},
	}
	var hd: Dictionary = hr.to_dict()
	if not hd.is_empty():
		out["hr"] = hd
	return out


## Liest einen Lauf tolerant (fehlende oder kaputte Felder fallen auf Standardwerte).
static func from_dict(p_id: String, v: Variant) -> WorldRun:
	var w: WorldRun = WorldRun.create(p_id)
	if typeof(v) != TYPE_DICTIONARY:
		return w
	var d: Dictionary = v
	w.run = clampi(GameState._int(d, "run", 1), 1, MAX_RUN)
	w.run_base_felled = GameState._num(d, "run_base_felled")
	w.felled = GameState._num(d, "felled")
	w.seed_value = GameState._int(d, "seed", ForestState.DEFAULT_SEED)
	w.expansions = mini(GameState._int(d, "expansions", 0), HandFelled.MAX_ROTATION)
	var b: Dictionary = GameState._dict(d, "bought")
	for k: Variant in b:
		var n: int = GameState._int(b, k, 0)
		if n > 0:
			w.bought[str(k)] = n
	var pr: Dictionary = GameState._dict(d, "produced")
	for k: Variant in pr:
		var f: float = GameState._num(pr, k)
		if f > 0.0:
			w.produced[str(k)] = f
	w.hand = HandFelled.from_dict(d.get("hand_felled", {}))
	w.hand_logs = HandLogs.from_dict(d.get("hand_logs", {}))
	var te: Variant = d.get("terrain_edits", [])
	w.terrain_edits = GameState._ints(te) if typeof(te) == TYPE_ARRAY else []
	var haul: Dictionary = ProgressState.clean_haul(GameState._dict(d, "haul"))
	haul["hand_piles"] = ProgressState.clean_piles(d.get("piles", []))
	w.piles = LogPiles.from_dict(haul)
	w.hr = HrBoard.from_dict(d.get("hr", null))
	var ia: Variant = d.get("intakes", [])
	if typeof(ia) == TYPE_ARRAY:
		var arr: Array = GameState._ints(ia)
		w.intakes = arr.slice(0, MAX_INTAKES)
	var at: Dictionary = GameState._dict(d, "inspector_at")
	w.inspector_x = GameState._signed(at, "x", GameState.MAX_COORD)
	w.inspector_z = GameState._signed(at, "z", GameState.MAX_COORD)
	w.inspector_yaw = wrapf(GameState._signed(at, "yaw", 1e6), -PI, PI)
	w.inspector_player = GameState._str(at.get("player", ""))
	w.inspector_count = GameState._int(at, "count", 0)
	return w
