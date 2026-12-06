class_name CasinoRoulette
extends RefCounted
## Roulette (europäisch, eine Null): reine Regeln. Wetten sind {"kind", "arg", "stake"}; Arten:
## number (arg 0..36, Auszahlung 35:1), red, black, even, odd, low (1-18), high (19-36) mit 1:1 und
## dozen (arg 1..3, 2:1). Die Null verliert alles außer der Wette auf die Zahl 0. Der Dreh nimmt
## den Zufall des Spielstands ([member CasinoState.rng]); dieselbe Folge von Befehlen gibt dieselben
## Zahlen.

const NUMBER: String = "number"
const RED: String = "red"
const BLACK: String = "black"
const EVEN: String = "even"
const ODD: String = "odd"
const LOW: String = "low"
const HIGH: String = "high"
const DOZEN: String = "dozen"
const KINDS: PackedStringArray = [NUMBER, RED, BLACK, EVEN, ODD, LOW, HIGH, DOZEN]
const POCKETS: int = 37
const REDS: PackedInt32Array = [1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]


## Einsatz ($), Zahl und Art einer Wette (Dictionary aus Befehl oder Fenster).
static func stake_of(bet: Dictionary) -> float:
	var v: float = bet.get("stake", 0.0)
	return v


static func arg_of(bet: Dictionary) -> int:
	var v: int = bet.get("arg", 0)
	return v


static func kind_of(bet: Dictionary) -> String:
	var v: String = bet.get("kind", "")
	return v


static func is_red(n: int) -> bool:
	return REDS.has(n)


## Dreht die Kugel: eine Zahl 0..36 aus dem Zufall des Spielstands.
static func spin(st: CasinoState) -> int:
	return st.rng.randi_range(0, POCKETS - 1)


## Gewinnt die Wette ([param kind], [param arg]) bei Zahl [param n]?
static func wins(kind: String, arg: int, n: int) -> bool:
	match kind:
		NUMBER:
			return n == arg
		RED:
			return n > 0 and is_red(n)
		BLACK:
			return n > 0 and not is_red(n)
		EVEN:
			return n > 0 and n % 2 == 0
		ODD:
			return n % 2 == 1
		LOW:
			return n >= 1 and n <= 18
		HIGH:
			return n >= 19
		DOZEN:
			return n >= 1 and floori(float(n - 1) / 12.0) == arg - 1
	return false


## Auszahlungsverhältnis (Gewinn je Einsatz) der Art [param kind].
static func ratio(c: DefsCasino.CasinoDef, kind: String) -> int:
	match kind:
		NUMBER:
			return c.pay_number
		DOZEN:
			return c.pay_dozen
	return c.pay_even


## Prüft eine Wette formal: bekannte Art, passendes arg, Einsatz > 0. "" = in Ordnung.
static func problem(bet: Dictionary) -> String:
	var kind: String = kind_of(bet)
	if not KINDS.has(kind):
		return "bad_bet"
	var arg: int = arg_of(bet)
	if kind == NUMBER and (arg < 0 or arg > 36):
		return "bad_bet"
	if kind == DOZEN and (arg < 1 or arg > 3):
		return "bad_bet"
	if not stake_of(bet) > 0.0:
		return "bad_bet"
	return ""


## Rückzahlung (Einsatz plus Gewinn) für alle Gewinnwetten bei Zahl [param n].
static func returned(c: DefsCasino.CasinoDef, bets: Array, n: int) -> float:
	var total: float = 0.0
	for b: Dictionary in bets:
		var stake: float = stake_of(b)
		if wins(kind_of(b), arg_of(b), n):
			total += stake * float(1 + ratio(c, kind_of(b)))
	return total


## Summe der Einsätze.
static func staked(bets: Array) -> float:
	var total: float = 0.0
	for b: Dictionary in bets:
		total += stake_of(b)
	return total
