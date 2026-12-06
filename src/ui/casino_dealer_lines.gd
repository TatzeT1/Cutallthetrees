class_name CasinoDealerLines
extends RefCounted
## Sprüche des Croupiers („RISK OFFICER“) für das Kasino-Fenster. Die Texte stehen als Keys
## `CASINO_DEALER_<ANLASS>_<n>` in `data/i18n/strings.csv` (DE und EN je eigens geschrieben);
## hier wird nur der nächste Key je Anlass gewählt. Die Auswahl dreht sich reihum und startet
## je Anlass versetzt, hat aber keinen Einfluss auf den Spielstand oder den Zufall des Kerns.

const GREET: String = "GREET"
const SHUFFLE: String = "SHUFFLE"
const WIN: String = "WIN"
const LOSE: String = "LOSE"
const PUSH: String = "PUSH"
const BLACKJACK: String = "BLACKJACK"
const BUST: String = "BUST"
const ZERO: String = "ZERO"
const BROKE: String = "BROKE"
## Anzahl der Sprüche je Anlass.
const COUNTS: Dictionary[String, int] = {
	GREET: 2,
	SHUFFLE: 3,
	WIN: 3,
	LOSE: 3,
	PUSH: 2,
	BLACKJACK: 2,
	BUST: 2,
	ZERO: 2,
	BROKE: 2,
}

var _next: Dictionary[String, int] = {}


## Nächster Key für [param event] (ein Anlass aus [constant COUNTS]).
func pick(event: String) -> String:
	var n: int = COUNTS.get(event, 1)
	var i: int = _next.get(event, 0)
	_next[event] = (i + 1) % n
	return "CASINO_DEALER_%s_%d" % [event, i + 1]


## Anlass für den Ausgang einer Blackjack-Hand ([constant CasinoBlackjack.WIN] usw.).
static func event_for_outcome(outcome: String) -> String:
	match outcome:
		CasinoBlackjack.WIN:
			return WIN
		CasinoBlackjack.BLACKJACK:
			return BLACKJACK
		CasinoBlackjack.PUSH:
			return PUSH
		CasinoBlackjack.BUST:
			return BUST
	return LOSE


## Alle Keys (für Prüfungen).
static func all_keys() -> PackedStringArray:
	var out: PackedStringArray = []
	for event: String in COUNTS:
		for i: int in COUNTS[event]:
			out.append("CASINO_DEALER_%s_%d" % [event, i + 1])
	return out
