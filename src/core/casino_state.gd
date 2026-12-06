class_name CasinoState
extends RefCounted
## Spielstand des Kasinos (Block `company.casino`): eigener deterministischer Zufall (Muster der
## Waldbörse, [member CompanyState.bourse_rng]), die laufende Blackjack-Hand und Zähler. Alles
## läuft über Befehle ([CasinoCommands]); die Simulation, der Simulator und der Bot spielen nie.

## Startwert des Zufalls der Kasino-Spiele.
const DEFAULT_SEED: int = 0x4341534E
const HISTORY_MAX: int = 12
const MAX_CARDS: int = 52

var rng: RandomNumberGenerator = RandomNumberGenerator.new()
## Gedrehte Zahlen, neueste zuletzt (höchstens [constant HISTORY_MAX]).
var history: Array[int] = []
## Zähler: Drehs, Hände, Gewinn minus Einsätze ($, kann negativ sein).
var spins: int = 0
var hands: int = 0
var net: float = 0.0
## Blackjack-Hand: {"stake", "player", "dealer", "deck", "doubled", "done", "outcome", "returned"};
## leer = noch nie gespielt. Eine Hand läuft, solange "done" false ist.
var bj: Dictionary = {}

var _start_state: int = 0


func _init() -> void:
	rng.seed = DEFAULT_SEED
	_start_state = rng.state


## Unberührt: nie gespielt (Zufall am Start, keine Hand, keine Zähler). Dann bleibt der Block aus
## dem Spielstand und dem Zustands-Hash heraus.
func is_pristine() -> bool:
	return (
		rng.state == _start_state
		and rng.seed == DEFAULT_SEED
		and spins == 0
		and hands == 0
		and bj.is_empty()
		and history.is_empty()
		and net == 0.0
	)


## Zahl [param key] der Hand (0, wenn sie fehlt).
func bj_f(key: String) -> float:
	var v: float = bj.get(key, 0.0)
	return v


## Wahrheitswert [param key] der Hand.
func bj_b(key: String) -> bool:
	var v: bool = bj.get(key, false)
	return v


## Karten [param key] der Hand (Spieler, Geber, Stapel; leer, wenn es sie nicht gibt).
func bj_cards(key: String) -> Array:
	var v: Array = bj.get(key, [])
	return v


## Läuft gerade eine Blackjack-Hand?
func hand_active() -> bool:
	return not bj.is_empty() and not bj_b("done")


func to_dict() -> Dictionary:
	return {
		"rng_seed": GameState.hex64(rng.seed),
		"rng_state": GameState.hex64(rng.state),
		"history": history.duplicate(),
		"spins": spins,
		"hands": hands,
		"net": net,
		"bj": bj.duplicate(true),
	}


static func from_dict(d: Dictionary) -> CasinoState:
	var s: CasinoState = CasinoState.new()
	s.rng.seed = GameState.from_hex64(d.get("rng_seed", ""), DEFAULT_SEED)
	if typeof(d.get("rng_state")) == TYPE_STRING:
		s.rng.state = GameState.from_hex64(d["rng_state"], 0)
	var h: Variant = d.get("history", [])
	if typeof(h) == TYPE_ARRAY:
		for v: Variant in h as Array:
			if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
				var f: float = v
				if is_finite(f):
					s.history.append(clampi(int(f), 0, 36))
		while s.history.size() > HISTORY_MAX:
			s.history.pop_front()
	s.spins = GameState._int(d, "spins", 0)
	s.hands = GameState._int(d, "hands", 0)
	var nv: Variant = d.get("net", 0.0)
	if typeof(nv) == TYPE_FLOAT or typeof(nv) == TYPE_INT:
		var nf: float = nv
		if is_finite(nf):
			s.net = nf
	s.bj = _read_hand(GameState._dict(d, "bj"))
	return s


## Hand aus rohen Daten: Karten 0..51, Einsatz >= 0; kaputte Hände entfallen (leer).
static func _read_hand(raw: Dictionary) -> Dictionary:
	if raw.is_empty():
		return {}
	var out: Dictionary = {}
	for k: String in ["player", "dealer", "deck"]:
		var arr: Array = []
		var v: Variant = raw.get(k, [])
		if typeof(v) != TYPE_ARRAY or (v as Array).size() > MAX_CARDS:
			return {}
		for c: Variant in v as Array:
			if typeof(c) != TYPE_FLOAT and typeof(c) != TYPE_INT:
				return {}
			var cf: float = c
			if not is_finite(cf) or cf < 0.0 or cf > 51.0:
				return {}
			arr.append(int(cf))
		out[k] = arr
	out["stake"] = GameState._num(raw, "stake")
	out["returned"] = GameState._num(raw, "returned")
	out["doubled"] = raw.get("doubled", false) == true
	out["done"] = raw.get("done", true) != false
	out["outcome"] = GameState._str(raw.get("outcome", ""))
	if (out["player"] as Array).size() < 2 or (out["dealer"] as Array).size() < 2:
		return {}
	return out
