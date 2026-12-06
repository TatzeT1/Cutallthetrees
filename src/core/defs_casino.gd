class_name DefsCasino
extends RefCounted
## Daten des Kasinos (Abschnitt `casino` in `balance.json`): Einsatzgrenzen, Roulette-Auszahlungen
## und Blackjack-Regeln. Fehlt der Abschnitt (kleine Test-Daten), gibt es kein Kasino
## ([member CasinoDef.enabled] = false). Reine Logik ohne Nodes.

const KEYS: PackedStringArray = [
	"room", "min_bet", "max_bet_frac", "max_bet_cap", "max_bets", "chips", "roulette", "blackjack"
]
const ROULETTE_KEYS: PackedStringArray = ["pay_number", "pay_dozen", "pay_even"]
const BLACKJACK_KEYS: PackedStringArray = ["dealer_stand", "pay_num", "pay_den", "allow_double"]
const MAX_BETS_LIMIT: int = 5


class CasinoDef:
	extends RefCounted
	var enabled: bool = false
	## Raum der Basis, in dem das Kasino steht (muss freigeschaltet sein).
	var room: String = "casino"
	## Kleinster Einsatz ($) je Wette bzw. Blackjack-Hand.
	var min_bet: float = 1000.0
	## Höchster Einsatz: Anteil des Kapitals, nach oben begrenzt durch [member max_bet_cap].
	var max_bet_frac: float = 0.1
	var max_bet_cap: float = 50000000.0
	## Höchstzahl Wetten je Roulette-Dreh (Befehls-Argumente begrenzen auf 5).
	var max_bets: int = 5
	## Chip-Stufen als Vielfache des Mindesteinsatzes.
	var chips: Array[int] = [1, 5, 25, 100, 500]
	var pay_number: int = 35
	var pay_dozen: int = 2
	var pay_even: int = 1
	var dealer_stand: int = 17
	## Blackjack zahlt pay_num : pay_den (3:2).
	var pay_num: int = 3
	var pay_den: int = 2
	var allow_double: bool = true

	## Höchster erlaubter Einsatz bei Kapital [param capital].
	func max_bet(capital: float) -> float:
		return maxf(min_bet, minf(max_bet_cap, floorf(capital * max_bet_frac)))


static func parse(d: Defs, data: Dictionary) -> CasinoDef:
	var out: CasinoDef = CasinoDef.new()
	if not data.has("casino"):
		return out
	var c: Dictionary = d._req_dict(data, "casino", "")
	d._check_keys(c, KEYS, "casino")
	out.enabled = true
	out.room = d._opt_str(c, "room", "casino", out.room)
	out.min_bet = d._opt_num(c, "min_bet", "casino", out.min_bet)
	out.max_bet_frac = d._opt_num(c, "max_bet_frac", "casino", out.max_bet_frac)
	out.max_bet_cap = d._opt_num(c, "max_bet_cap", "casino", out.max_bet_cap)
	out.max_bets = d._opt_int(c, "max_bets", "casino", out.max_bets)
	if c.has("chips") and typeof(c["chips"]) == TYPE_ARRAY:
		out.chips = []
		for v: Variant in c["chips"] as Array:
			if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
				var f: float = v
				out.chips.append(int(f))
	if c.has("roulette"):
		var r: Dictionary = d._req_dict(c, "roulette", "casino")
		d._check_keys(r, ROULETTE_KEYS, "casino.roulette")
		out.pay_number = d._opt_int(r, "pay_number", "casino.roulette", out.pay_number)
		out.pay_dozen = d._opt_int(r, "pay_dozen", "casino.roulette", out.pay_dozen)
		out.pay_even = d._opt_int(r, "pay_even", "casino.roulette", out.pay_even)
	if c.has("blackjack"):
		var b: Dictionary = d._req_dict(c, "blackjack", "casino")
		d._check_keys(b, BLACKJACK_KEYS, "casino.blackjack")
		out.dealer_stand = d._opt_int(b, "dealer_stand", "casino.blackjack", out.dealer_stand)
		out.pay_num = d._opt_int(b, "pay_num", "casino.blackjack", out.pay_num)
		out.pay_den = d._opt_int(b, "pay_den", "casino.blackjack", out.pay_den)
		out.allow_double = d._opt_bool(b, "allow_double", "casino.blackjack", true)
	return out


static func validate(d: Defs) -> void:
	var c: CasinoDef = d.base.casino
	if not c.enabled:
		return
	d._at_least(c.min_bet, 1.0, "casino.min_bet")
	d._in_range(c.max_bet_frac, 0.001, 1.0, "casino.max_bet_frac")
	d._at_least(c.max_bet_cap, c.min_bet, "casino.max_bet_cap")
	d._in_range(float(c.max_bets), 1.0, float(MAX_BETS_LIMIT), "casino.max_bets")
	if c.chips.is_empty() or c.chips.size() > 8:
		d._err("casino.chips", "1 bis 8 Chip-Stufen nötig")
	for k: int in c.chips:
		if k < 1:
			d._err("casino.chips", "Chip-Stufen müssen >= 1 sein")
	d._in_range(float(c.pay_number), 1.0, 100.0, "casino.roulette.pay_number")
	d._in_range(float(c.pay_dozen), 1.0, 100.0, "casino.roulette.pay_dozen")
	d._in_range(float(c.pay_even), 1.0, 100.0, "casino.roulette.pay_even")
	d._in_range(float(c.dealer_stand), 12.0, 21.0, "casino.blackjack.dealer_stand")
	d._in_range(float(c.pay_num), 1.0, 10.0, "casino.blackjack.pay_num")
	d._in_range(float(c.pay_den), 1.0, 10.0, "casino.blackjack.pay_den")
	if d.base.room(c.room) == null:
		d._err("casino.room", "unbekannter Raum '%s'" % c.room)
