class_name FrontLog
extends RefCounted
## Front-Zeitleiste und Hand-Fällungen (FORTSCHRITT 7.2). Reine Logik, keine Nodes.
##
## `buf` ist ein Ringpuffer aus Einträgen `[takt:int, c:float]` (alle 15 s einer, höchstens 64).
## Das Alter eines Front-Stumpfs folgt aus dem Rang r: er fiel beim ersten Eintrag mit C >= r
## (linear interpoliert). Ist schon der älteste Eintrag >= r, ist der Stumpf älter als der Puffer
## und damit weg.

const INTERVAL_TICKS: int = 150
const MAX_ENTRIES: int = 64
const MAX_HAND: int = 1024
const TICK_S: float = 0.1
## Rückgabe von `fell_tick`: älter als der Puffer (Stumpf weg).
const GONE: float = -1.0
## Rückgabe von `fell_tick`: Rang ist noch nicht gefallen.
const NOT_FALLEN: float = -2.0


## True, wenn ein neuer Eintrag fällig ist (leer oder >= 150 Ticks seit dem letzten).
static func due(buf: Array, tick: int) -> bool:
	if buf.is_empty():
		return true
	var last: Array = buf[buf.size() - 1]
	return tick - (last[0] as int) >= INTERVAL_TICKS


## Hängt `[tick, c]` an, wenn fällig; die ältesten Einträge fallen über 64 hinaus heraus.
static func push(buf: Array, tick: int, c: float) -> void:
	if not due(buf, tick):
		return
	buf.append([tick, c])
	while buf.size() > MAX_ENTRIES:
		buf.pop_front()


## Takt, an dem Rang `rank` fiel (interpoliert); `GONE` wenn älter als der Puffer,
## `NOT_FALLEN` wenn noch nicht gefallen.
static func fell_tick(buf: Array, rank: float) -> float:
	for i: int in buf.size():
		var e: Array = buf[i]
		var c1: float = e[1] as float
		if c1 < rank:
			continue
		if i == 0:
			return GONE
		var p: Array = buf[i - 1]
		var t0: float = p[0] as float
		var c0: float = p[1] as float
		var t1: float = e[0] as float
		return t0 + (rank - c0) / (c1 - c0) * (t1 - t0)
	return NOT_FALLEN


## Alter des Stumpfs von Rang `rank` in Sekunden; INF = weg (älter als der Puffer),
## 0 = noch nicht gefallen.
static func age_s(buf: Array, rank: float, now_tick: int) -> float:
	var t: float = fell_tick(buf, rank)
	if t == GONE:
		return INF
	if t == NOT_FALLEN:
		return 0.0
	return maxf(0.0, (float(now_tick) - t) * TICK_S)


## Verrottungsstufe: 0 frisch, 1 morsch, 2 zerfällt, 3 weg (Obergrenzen `rot_s`).
static func rot_stage(f: DefsProgress.ForestryDef, age: float) -> int:
	for i: int in 3:
		if age < f.rot_s[i]:
			return i
	return 3


## Hand-Fällung `[key, takt]` merken (höchstens 1.024, älteste fallen heraus).
static func push_hand(rot: Array, key: int, tick: int) -> void:
	rot.append([key, tick])
	while rot.size() > MAX_HAND:
		rot.pop_front()
