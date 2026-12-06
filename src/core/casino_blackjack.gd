class_name CasinoBlackjack
extends RefCounted
## Blackjack: reine Regeln auf [member CasinoState.bj]. Karten sind 0..51 (Rang = c % 13, 0 = Ass,
## 10..12 = Bube, Dame, König; Farbe = c / 13). Der Geber zieht bis [member
## DefsCasino.CasinoDef.dealer_stand] und steht auf allen 17ern; Blackjack zahlt 3:2, Double
## verdoppelt den Einsatz für genau eine Karte. Jede Hand bekommt einen frisch gemischten Stapel
## (Fisher-Yates mit dem Zufall des Spielstands).

const WIN: String = "win"
const LOSE: String = "lose"
const PUSH: String = "push"
const BLACKJACK: String = "blackjack"
const BUST: String = "bust"
const DECK_SIZE: int = 52


## Wert einer Karte (Ass = 11, Bild = 10).
static func card_value(c: int) -> int:
	var r: int = c % 13
	if r == 0:
		return 11
	return mini(r + 1, 10)


## Bester Wert einer Hand (Asse zählen 11, solange es nicht über 21 geht).
static func value(cards: Array) -> int:
	var total: int = 0
	var aces: int = 0
	for c: int in cards:
		total += card_value(c)
		if c % 13 == 0:
			aces += 1
	while total > 21 and aces > 0:
		total -= 10
		aces -= 1
	return total


static func is_blackjack(cards: Array) -> bool:
	return cards.size() == 2 and value(cards) == 21


## Frisch gemischter Stapel (Fisher-Yates mit [param rng]).
static func shuffled(rng: RandomNumberGenerator) -> Array:
	var deck: Array = []
	for i: int in DECK_SIZE:
		deck.append(i)
	for i: int in range(DECK_SIZE - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = deck[i]
		deck[i] = deck[j]
		deck[j] = t
	return deck


## Neue Hand mit Einsatz [param stake]: je zwei Karten. Entscheidet sich die Hand schon an einem
## Blackjack, wird sie sofort abgerechnet.
static func deal(st: CasinoState, c: DefsCasino.CasinoDef, stake: float) -> void:
	var deck: Array = shuffled(st.rng)
	var player: Array = [deck.pop_back(), deck.pop_back()]
	var dealer: Array = [deck.pop_back(), deck.pop_back()]
	st.bj = {
		"stake": stake,
		"player": player,
		"dealer": dealer,
		"deck": deck,
		"doubled": false,
		"done": false,
		"outcome": "",
		"returned": 0.0,
	}
	if is_blackjack(player) or is_blackjack(dealer):
		_settle(st, c)


## Eine Karte für den Spieler. Über 21 verliert die Hand, bei 21 steht der Spieler.
static func hit(st: CasinoState, c: DefsCasino.CasinoDef) -> void:
	(st.bj["player"] as Array).append((st.bj["deck"] as Array).pop_back())
	var v: int = value(st.bj["player"] as Array)
	if v > 21:
		_finish(st, BUST, 0.0)
	elif v == 21:
		stand(st, c)


## Der Spieler steht: der Geber zieht und die Hand wird abgerechnet.
static func stand(st: CasinoState, c: DefsCasino.CasinoDef) -> void:
	var dealer: Array = st.bj["dealer"]
	while value(dealer) < c.dealer_stand:
		dealer.append((st.bj["deck"] as Array).pop_back())
	_settle(st, c)


## Kann der Spieler verdoppeln? (Zwei Karten, noch nicht verdoppelt, Regel erlaubt es.)
static func can_double(st: CasinoState, c: DefsCasino.CasinoDef) -> bool:
	return (
		c.allow_double
		and st.hand_active()
		and st.bj_cards("player").size() == 2
		and not st.bj_b("doubled")
	)


## Double: der Einsatz wird verdoppelt (das Nachlegen bucht der Aufrufer), eine Karte, dann Stand.
static func double_down(st: CasinoState, c: DefsCasino.CasinoDef) -> void:
	st.bj["stake"] = st.bj_f("stake") * 2.0
	st.bj["doubled"] = true
	(st.bj["player"] as Array).append((st.bj["deck"] as Array).pop_back())
	if value(st.bj["player"] as Array) > 21:
		_finish(st, BUST, 0.0)
	else:
		stand(st, c)


static func _settle(st: CasinoState, c: DefsCasino.CasinoDef) -> void:
	var p: Array = st.bj["player"]
	var d: Array = st.bj["dealer"]
	var stake: float = st.bj["stake"]
	var pv: int = value(p)
	var dv: int = value(d)
	if is_blackjack(p) and is_blackjack(d):
		_finish(st, PUSH, stake)
	elif is_blackjack(p):
		_finish(st, BLACKJACK, stake + stake * float(c.pay_num) / float(c.pay_den))
	elif is_blackjack(d):
		_finish(st, LOSE, 0.0)
	elif pv > 21:
		_finish(st, BUST, 0.0)
	elif dv > 21 or pv > dv:
		_finish(st, WIN, stake * 2.0)
	elif pv == dv:
		_finish(st, PUSH, stake)
	else:
		_finish(st, LOSE, 0.0)


static func _finish(st: CasinoState, outcome: String, returned: float) -> void:
	st.bj["done"] = true
	st.bj["outcome"] = outcome
	st.bj["returned"] = returned
