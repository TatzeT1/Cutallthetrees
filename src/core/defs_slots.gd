class_name DefsSlots
extends RefCounted
## Fabrik-Umbau Paket C (B6): Plätze je Produzentenstufe. Parsen und Prüfen des Blocks
## "producer_slots" von balance.json für [Defs]. Eine Stufe lässt sich nur bis zu den freien
## Plätzen kaufen (`base` plus Ausbau-Upgrades mit Effekt [constant
## Defs.EFFECT_PRODUCER_SLOTS_ADD]); Entlassen gibt Plätze frei. Reine Logik ohne Nodes.
##
## Fehlt der Block (kleine Test-Daten), gibt es kein Limit.

const KEYS: PackedStringArray = ["base"]


## Der Block "producer_slots".
class SlotsDef:
	extends RefCounted
	## Plätze je Stufe zu Beginn; 0 = kein Limit.
	var base: int = 0

	## true, wenn es ein Limit gibt.
	func limited() -> bool:
		return base > 0


## Liest den optionalen Block "producer_slots" in [param data].
static func parse(d: Defs, data: Dictionary) -> void:
	d.producer_slots = SlotsDef.new()
	if not data.has("producer_slots"):
		return
	var e: Dictionary = d._req_dict(data, "producer_slots", "")
	d._check_keys(e, KEYS, "producer_slots")
	d.producer_slots.base = d._req_int(e, "base", "producer_slots")


## Wertebereiche: `base` 1..1000 (wenn gesetzt), Platz-Upgrades mit ganzzahligem Wert.
static func validate(d: Defs) -> void:
	if d.producer_slots.base != 0:
		d._in_range(float(d.producer_slots.base), 1.0, 1000.0, "producer_slots.base")
	for i: int in d.upgrades.size():
		for j: int in d.upgrades[i].effects.size():
			var fx: Defs.EffectDef = d.upgrades[i].effects[j]
			if fx.type != Defs.EFFECT_PRODUCER_SLOTS_ADD:
				continue
			var p: String = "upgrades[%d].effects[%d].value" % [i, j]
			if fx.value != floorf(fx.value):
				d._err(p, "Plätze müssen ganzzahlig sein (ist %s)" % fx.value)
			if not d.producer_slots.limited():
				d._err(p, "Platz-Upgrade ohne Block producer_slots")
