class_name HaulMods
extends RefCounted
## Logistik- und Forst-Multiplikatoren aus gekauften Knoten (M5.8 B2, `docs/FORTSCHRITT.md`
## 3.4/4.4). Ein Feld von [Economy.Modifiers]; sammelt nur, die Wirkung rechnen `log_piles.gd`,
## `plantation.gd` und der Händler. Reine Logik ohne Nodes.

## Typen, die dieses Objekt annimmt.
const TYPES: PackedStringArray = [
	Defs.EFFECT_HAULER_MULT,
	Defs.EFFECT_CARRIER_LOAD_MULT,
	Defs.EFFECT_RUSH_AFTER_ADD,
	Defs.EFFECT_PLANT_GROWTH_MULT,
	Defs.EFFECT_PLANTATION_PRICE_MULT,
	Defs.EFFECT_PLANTATION_AUTO,
	Defs.EFFECT_STUMP_GRINDER,
	Defs.EFFECT_TRADER_MULT,
	Defs.EFFECT_GARDENER_ACCESS,
	Defs.EFFECT_HAULER_ACCESS,
	Defs.EFFECT_SOIL_WEAR_MULT,
	Defs.EFFECT_SOIL_RECOVERY,
]
## Schalter ohne Zahl (Wert 1).
const SWITCHES: PackedStringArray = [
	Defs.EFFECT_PLANTATION_AUTO,
	Defs.EFFECT_STUMP_GRINDER,
	Defs.EFFECT_GARDENER_ACCESS,
	Defs.EFFECT_HAULER_ACCESS,
]

## Abholer-Kapazität H (Disposition I–III, je Rang ×1,25).
var hauler_mult: float = 1.0
## Ladung der Träger je Weg (Knoten `carrier_cart`: Karre, mehr Stämme je Weg).
var carrier_load_mult: float = 1.0
## Sekunden, um die die Notabholung später einsetzt (Holzplatz-Ordnung).
var rush_after_add: float = 0.0
## Faktor auf alle Wuchszeiten der Plantage (Turbo-Setzling, kleiner als 1 = schneller).
var plant_growth_mult: float = 1.0
## Faktor auf den Plantagenpreis (Zertifizierte Plantage).
var plantation_price_mult: float = 1.0
## Plantagen-Vollautomatik: Geerntetes wird sofort nachgepflanzt.
var plantation_auto: bool = false
## Stubbenfräse: Pflanzen ohne Verrottungs-Wartezeit.
var stump_grinder: bool = false
## Faktor auf den Händler-Aufschlag für eigene Lieferungen (Direktvermarktung).
var trader_mult: float = 1.0
## Gärtner dürfen angeheuert werden (Knoten `hire_gardener`).
var gardener_access: bool = false
## Träger dürfen angeheuert werden (Knoten `log_pickup`, „Träger anheuern“).
var hauler_access: bool = false
## Bodenermüdung: Faktor auf den Verschleiß je Ernte (Dünger, kleiner als 1 = weniger) und
## Wiederherstellung der Bodenqualität in Prozentpunkten je Minute (Bodensanierung).
var soil_wear_mult: float = 1.0
var soil_recovery: float = 0.0


## Nimmt [param fx] auf; false, wenn der Typ nicht zu diesem Objekt gehört.
func add_effect(fx: Defs.EffectDef) -> bool:
	match fx.type:
		Defs.EFFECT_HAULER_MULT:
			hauler_mult *= fx.value
		Defs.EFFECT_CARRIER_LOAD_MULT:
			carrier_load_mult *= fx.value
		Defs.EFFECT_RUSH_AFTER_ADD:
			rush_after_add += fx.value
		Defs.EFFECT_PLANT_GROWTH_MULT:
			plant_growth_mult *= fx.value
		Defs.EFFECT_PLANTATION_PRICE_MULT:
			plantation_price_mult *= fx.value
		Defs.EFFECT_PLANTATION_AUTO:
			plantation_auto = true
		Defs.EFFECT_STUMP_GRINDER:
			stump_grinder = true
		Defs.EFFECT_TRADER_MULT:
			trader_mult *= fx.value
		Defs.EFFECT_GARDENER_ACCESS:
			gardener_access = true
		Defs.EFFECT_HAULER_ACCESS:
			hauler_access = true
		Defs.EFFECT_SOIL_WEAR_MULT:
			soil_wear_mult *= fx.value
		Defs.EFFECT_SOIL_RECOVERY:
			soil_recovery += fx.value
		_:
			return false
	return true
