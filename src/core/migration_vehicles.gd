class_name MigrationVehicles
extends RefCounted
## Spielstand-Bestandsschutz für die Fahrzeug-Umstellung (Leiter-Umbau 2026-12-02): Der
## Raumgleiter wird zum Wasserflugzeug, die Orbitalfähre zum Lasten-Hubschrauber. Besitz
## (`fleet.owned`) und aufgestellte Instanzen (`vehicles`, Modell-ID an Index 1) behalten ihre
## Stufe, nur die ID ändert sich. Reine Logik ohne Nodes; tolerant gegenüber Typfehlern.

## Alte → neue Fahrzeug-ID.
const RENAMED: Dictionary[String, String] = {
	"space_glider": "seaplane",
	"orbital_ferry": "skycrane",
}


## Neue ID zu [param id] (unbekannte IDs bleiben unverändert).
static func rename_id(id: String) -> String:
	return RENAMED.get(id, id) as String


## Wendet die Umbenennung auf das rohe Spielstand-Dictionary [param d] an (liefert [param d]).
static func migrate(d: Dictionary) -> Dictionary:
	var fl: Variant = d.get("fleet", null)
	if typeof(fl) == TYPE_DICTIONARY:
		var owned: Variant = (fl as Dictionary).get("owned", null)
		if typeof(owned) == TYPE_ARRAY:
			var out: Array = []
			for v: Variant in owned as Array:
				var id: Variant = rename_id(v as String) if typeof(v) == TYPE_STRING else v
				if not out.has(id):
					out.append(id)
			(fl as Dictionary)["owned"] = out
	var veh: Variant = d.get("vehicles", null)
	if typeof(veh) == TYPE_ARRAY:
		for e: Variant in veh as Array:
			if typeof(e) == TYPE_ARRAY and (e as Array).size() > 1:
				var entry: Array = e
				if typeof(entry[1]) == TYPE_STRING:
					entry[1] = rename_id(entry[1] as String)
	return d
