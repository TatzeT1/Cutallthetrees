class_name CasinoText
extends RefCounted
## Texte des Kasino-Fensters: Ablehnungsgründe der Befehle ([CasinoCommands]) und Geldbeträge.
## Alle Texte kommen als Keys (`CASINO_ERR_*`) aus `data/i18n/strings.csv`.

const ERR_PREFIX: String = "CASINO_ERR_"
const ERR_GENERIC: String = "CASINO_ERR_GENERIC"
## Gründe ohne Zahl im Text.
const PLAIN: PackedStringArray = [
	CasinoCommands.BAD_BET,
	CasinoCommands.TOO_POOR,
	CasinoCommands.HAND_ACTIVE,
	CasinoCommands.NO_HAND,
	CasinoCommands.NO_DOUBLE,
	CasinoCommands.ROOM_CLOSED,
	CasinoCommands.NOT_IN_BASE,
	CasinoCommands.NOT_IN_ROOM,
]


static func money(v: float) -> String:
	return GameManager.number_format.money(v)


## Klartext zu einem Ablehnungsgrund; Einsatzgrenzen nennen ihre Beträge.
static func error(reason: String, c: DefsCasino.CasinoDef, capital: float) -> String:
	match reason:
		CasinoCommands.BET_LOW:
			return TranslationServer.translate(ERR_PREFIX + "BET_TOO_LOW") % money(c.min_bet)
		CasinoCommands.BET_HIGH:
			return (
				TranslationServer.translate(ERR_PREFIX + "BET_TOO_HIGH") % money(c.max_bet(capital))
			)
		_:
			if PLAIN.has(reason):
				return TranslationServer.translate(ERR_PREFIX + reason.to_upper())
	return TranslationServer.translate(ERR_GENERIC)
