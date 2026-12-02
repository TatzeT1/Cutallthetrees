class_name SkyState
extends RefCounted
## Zustand von Tageszeit und Wetter einer Partie (M5.13 Punkt 4, `docs/HOLZWIRTSCHAFT.md` 17.5,
## `docs/MULTIPLAYER.md` R5): nur Ganzzahlen, ein geseedeter Zufallsgenerator mit seinem
## Zustand und wenige Fließkommawerte aus Addition und Vergleich; alles steht im Spielstand
## (Block `sky`, JSON) und im Digest. Fortgeschrieben wird er von [method SkyCycle.tick] im
## 10-Hz-Takt
## ([constant Simulation.TICK_HZ]); die Darstellung ([SkyLook]) wird daraus abgeleitet.
## Reine Logik ohne Nodes. Fehlt der Block (Spielstand von vor M5.13), gelten die Startwerte –
## eine Migration ist nicht nötig.

const DEFAULT_SEED: int = 20261203
## Einer der Werte von [constant DefsSky.KIND_IDS]: 0 klar, 1 Tropenregen, 2 Gewitter.
const CLEAR: int = 0
const RAIN: int = 1
const STORM: int = 2
## Obergrenze des Blitzalters (Takte), damit der Zähler nie überläuft.
const AGE_CAP: int = 1_000_000
const MAX_DAY: int = 1_000_000_000

## Takt innerhalb des Tages (0 .. Tageslänge − 1) und Nummer des Tages.
var time_tick: int = 4050
var day: int = 0
## Aktuelle Wetter-Episode: Art, verbleibende und gesamte Takte (−1 = noch nicht begonnen),
## Stärke in Promille.
var kind: int = CLEAR
var left_ticks: int = -1
var total_ticks: int = 0
var strength_pm: int = 0
## Vorherige Art samt Stärke (Überblendung am Anfang) und nächste Art (Überblendung am Ende).
var prev_kind: int = CLEAR
var prev_pm: int = 0
var next_kind: int = CLEAR
## Morgennebel an diesem Tag (beim Tageswechsel gewürfelt).
var mist_today: bool = false
## Nässe 0..1 (steigt im Regen schnell, trocknet langsam).
var wet: float = 0.0
## Gewitter: Takte bis zum nächsten Blitz (−1 = keins geplant), Alter des letzten Blitzes, laufende
## Nummer, Richtung (Grad, 0..359) und Entfernung (m). Die Darstellung spielt Blitz und Donner
## nach `strike_seq`; M6 („Gewitter-Stromausfall“) hängt sich an dieselbe Nummer.
var strike_left: int = -1
var strike_age: int = AGE_CAP
var strike_seq: int = 0
var strike_az: int = 0
var strike_dist: int = 0
## Zufall des Wetters (R5): Seed und laufender Zustand.
var rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	rng.seed = DEFAULT_SEED


## Startzustand eines neuen Spiels mit den Daten [param sk].
static func initial(sk: DefsSky.SkyDef, p_seed: int = DEFAULT_SEED) -> SkyState:
	var s: SkyState = SkyState.new()
	s.rng.seed = p_seed
	s.time_tick = clampi(roundi(sk.start_phase * float(sk.day_ticks())), 0, sk.day_ticks() - 1)
	s.mist_today = sk.start_mist
	return s


func to_dict() -> Dictionary:
	return {
		"time_tick": time_tick,
		"day": day,
		"kind": kind,
		"left": left_ticks,
		"total": total_ticks,
		"strength": strength_pm,
		"prev_kind": prev_kind,
		"prev_strength": prev_pm,
		"next_kind": next_kind,
		"mist": mist_today,
		"wet": wet,
		"strike":
		{
			"left": strike_left,
			"age": strike_age,
			"seq": strike_seq,
			"az": strike_az,
			"dist": strike_dist,
		},
		"rng_seed": _hex64(rng.seed),
		"rng_state": _hex64(rng.state),
	}


## Tolerant gegenüber fehlenden Feldern und falschen Typen (Startwerte).
static func from_dict(d: Dictionary) -> SkyState:
	var s: SkyState = SkyState.new()
	s.time_tick = _int(d, "time_tick", s.time_tick, 0, 100_000_000)
	s.day = _int(d, "day", 0, 0, MAX_DAY)
	s.kind = _int(d, "kind", CLEAR, 0, STORM)
	s.left_ticks = _int(d, "left", -1, -1, 100_000_000)
	s.total_ticks = _int(d, "total", 0, 0, 100_000_000)
	s.strength_pm = _int(d, "strength", 0, 0, 1000)
	s.prev_kind = _int(d, "prev_kind", CLEAR, 0, STORM)
	s.prev_pm = _int(d, "prev_strength", 0, 0, 1000)
	s.next_kind = _int(d, "next_kind", CLEAR, 0, STORM)
	s.mist_today = d.get("mist", false) == true
	var w: Variant = d.get("wet", 0.0)
	var wf: float = 0.0
	if typeof(w) == TYPE_FLOAT or typeof(w) == TYPE_INT:
		wf = w
	s.wet = clampf(wf, 0.0, 1.0) if is_finite(wf) else 0.0
	var st: Variant = d.get("strike", {})
	var sd: Dictionary = st if typeof(st) == TYPE_DICTIONARY else {}
	s.strike_left = _int(sd, "left", -1, -1, 100_000_000)
	s.strike_age = _int(sd, "age", AGE_CAP, 0, AGE_CAP)
	s.strike_seq = _int(sd, "seq", 0, 0, MAX_DAY)
	s.strike_az = _int(sd, "az", 0, 0, 359)
	s.strike_dist = _int(sd, "dist", 0, 0, 1_000_000)
	s.rng.seed = _from_hex64(d.get("rng_seed", ""), DEFAULT_SEED)
	if typeof(d.get("rng_state")) == TYPE_STRING:
		s.rng.state = _from_hex64(d["rng_state"], s.rng.state)
	return s


func copy() -> SkyState:
	return SkyState.from_dict(to_dict())


static func _int(d: Dictionary, key: String, default: int, lo: int, hi: int) -> int:
	var v: Variant = d.get(key, default)
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return default
	var f: float = v
	if not is_finite(f):
		return default
	return clampi(int(f), lo, hi)


static func _hex64(v: int) -> String:
	var b: PackedByteArray = PackedByteArray()
	b.resize(8)
	b.encode_s64(0, v)
	return b.hex_encode()


static func _from_hex64(v: Variant, fallback: int) -> int:
	if typeof(v) != TYPE_STRING:
		return fallback
	var t: String = v
	if t.length() != 16 or not t.is_valid_hex_number(false):
		return fallback
	return t.hex_decode().decode_s64(0)
