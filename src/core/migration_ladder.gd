class_name MigrationLadder
extends RefCounted
## Spielstand-Bestandsschutz für den Umbau der Produzenten-Leiter (2026-12-02): Die Stufen
## behalten ihre IDs und ihren Besitz (`bought`, pN bleibt pN), nur Name und Bild ändern sich
## (P1 Termiten … P10 Kettenrodung). Was an den entfallenen Mechaniken hing, wird umgesetzt:
## - `p5_charcoal` (Holzkohle der Brandrodung) wird `p9_charcoal` (die Brandrodung sitzt jetzt
##   auf P9),
## - `p8_factory` (Drohnen-Sonderschicht) entfällt, der Kaufpreis wird gutgeschrieben,
## - wer `p9_m4` (Widerstand −50 %) besaß, erhält `p9_permit` (der Effekt wanderte dorthin),
## - erzeugte Einheiten der Replikation (`produced.p10`) entfallen: Die Kettenrodung vermehrt
##   sich nicht.
## Alles ist idempotent. Reine Logik ohne Nodes; tolerant gegenüber Typfehlern.

const RENAMED_UPGRADES: Dictionary[String, String] = {"p5_charcoal": "p9_charcoal"}
const REMOVED_UPGRADES: Dictionary[String, float] = {"p8_factory": 10600000000000.0}
## Besitz einer alten Aufwertung gibt zusätzlich diese neue.
const GRANTS: Dictionary[String, String] = {"p9_m4": "p9_permit"}
const DROPPED_PRODUCED: PackedStringArray = ["p10"]


## Wendet die Umstellung auf das rohe Spielstand-Dictionary [param d] an (liefert [param d]).
static func migrate(d: Dictionary) -> Dictionary:
	var refund: float = 0.0
	var up: Variant = d.get("upgrades", null)
	if typeof(up) == TYPE_ARRAY:
		var out: Array = []
		for v: Variant in up as Array:
			if typeof(v) != TYPE_STRING:
				out.append(v)
				continue
			var id: String = v
			if REMOVED_UPGRADES.has(id):
				refund += REMOVED_UPGRADES[id]
				continue
			id = RENAMED_UPGRADES.get(id, id) as String
			if not out.has(id):
				out.append(id)
			if GRANTS.has(id) and not out.has(GRANTS[id]):
				out.append(GRANTS[id])
		d["upgrades"] = out
	if refund > 0.0:
		var cap: Variant = d.get("capital", 0.0)
		var is_num: bool = typeof(cap) == TYPE_FLOAT or typeof(cap) == TYPE_INT
		var base: float = cap if is_num else 0.0
		d["capital"] = base + refund
	var pr: Variant = d.get("produced", null)
	if typeof(pr) == TYPE_DICTIONARY:
		for k: String in DROPPED_PRODUCED:
			(pr as Dictionary).erase(k)
	return d
