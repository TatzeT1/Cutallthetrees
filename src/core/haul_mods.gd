class_name HaulMods
extends RefCounted
## Logistik-Multiplikatoren aus gekauften Knoten (M5.8 B2, `docs/FORTSCHRITT.md` 3.4/4.4). Ein
## Feld von [Economy.Modifiers]; sammelt nur, die Wirkung rechnen `log_piles.gd` und der Händler.
## Reine Logik ohne Nodes.

## Typen, die dieses Objekt annimmt.
const TYPES: PackedStringArray = [
	Defs.EFFECT_HAULER_MULT,
	Defs.EFFECT_CARRIER_LOAD_MULT,
	Defs.EFFECT_RUSH_AFTER_ADD,
	Defs.EFFECT_TRADER_MULT,
	Defs.EFFECT_HAULER_ACCESS,
]
## Schalter ohne Zahl (Wert 1).
const SWITCHES: PackedStringArray = [
	Defs.EFFECT_HAULER_ACCESS,
]

## Abholer-Kapazität H (Disposition I–III, je Rang ×1,25).
var hauler_mult: float = 1.0
## Ladung der Träger je Weg (Knoten `carrier_cart`: Karre, mehr Stämme je Weg).
var carrier_load_mult: float = 1.0
## Sekunden, um die die Notabholung später einsetzt (Holzplatz-Ordnung).
var rush_after_add: float = 0.0
## Faktor auf den Händler-Aufschlag für eigene Lieferungen (Direktvermarktung).
var trader_mult: float = 1.0
## Träger dürfen angeheuert werden (Knoten `log_pickup`, „Träger anheuern“).
var hauler_access: bool = false


## Nimmt [param fx] auf; false, wenn der Typ nicht zu diesem Objekt gehört.
func add_effect(fx: Defs.EffectDef) -> bool:
	match fx.type:
		Defs.EFFECT_HAULER_MULT:
			hauler_mult *= fx.value
		Defs.EFFECT_CARRIER_LOAD_MULT:
			carrier_load_mult *= fx.value
		Defs.EFFECT_RUSH_AFTER_ADD:
			rush_after_add += fx.value
		Defs.EFFECT_TRADER_MULT:
			trader_mult *= fx.value
		Defs.EFFECT_HAULER_ACCESS:
			hauler_access = true
		_:
			return false
	return true
