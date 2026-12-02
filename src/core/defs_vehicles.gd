class_name DefsVehicles
extends RefCounted
## Parsen und Prüfen des Abschnitts "vehicles" von balance.json (Fuhrpark, M5.5 Teil 3,
## Konzept `docs/FREIE_WELT.md` 2.2) für [Defs]. Ausgelagert wie [DefsEvents], weil gdlint
## höchstens 1.000 Zeilen je Datei erlaubt. Reine Logik ohne Nodes.

## Steuerungsarten (Konzept 2.1): Bodenfahrzeug, Schweber, Flügler. Zu Fuß ist kein Fahrzeug.
const CONTROLLERS: PackedStringArray = ["drive", "hover", "wing"]
## Fahrzeug-Werkzeuge (Konzept 3.2): keins, Schild (Berührung), Fällkopf (Reichweite),
## Hängesäge (unter dem Hubschrauber), Abwurf (Zielpunkt voraus), Lasthaken (unter dem
## Lasten-Hubschrauber, größerer Kreis).
const TOOLS: PackedStringArray = ["none", "blade", "grapple", "hanging_saw", "drop", "hook"]
const KEYS: PackedStringArray = [
	"id",
	"name_key",
	"desc_key",
	"cost",
	"req",
	"controller",
	"speed_ground",
	"speed_ref_height",
	"ceiling",
	"tool",
	"tool_reach",
	"tool_trees",
]


## Ein Fahrzeug des Fuhrparks.
class VehicleDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	## Gate (M5.8, `docs/FORTSCHRITT.md` 2): voriges Fahrzeug der Reihe ("" = keins) + Preis.
	var req: String = ""
	## "drive", "hover" oder "wing".
	var controller: String = "drive"
	## Höchstgeschwindigkeit am Boden (m/s); in der Höhe h gilt
	## v_max(h) = speed_ground · (1 + h / speed_ref_height) ([method Fleet.v_max]).
	var speed_ground: float = 1.0
	## 0 = Geschwindigkeit unabhängig von der Höhe (Bodenfahrzeuge).
	var speed_ref_height: float = 0.0
	## Gipfelhöhe über Grund (m); 0 = Bodenfahrzeug.
	var ceiling: float = 0.0
	## Fahrzeug-Werkzeug ([constant TOOLS]) und seine Reichweite (m).
	var tool: String = "none"
	var tool_reach: float = 0.0
	## h des Fahrzeug-Werkzeugs: Weltbäume (Ä) je Treffer, arbeitet ab Kauf (FORTSCHRITT 3.4).
	var tool_trees: float = 0.0

	func is_ground() -> bool:
		return controller == "drive"


## Liest den optionalen Abschnitt "vehicles" in [param d].
static func parse(d: Defs, list: Array) -> void:
	for item: Variant in list:
		var e: Dictionary = item
		var p: String = "vehicles[%d]" % d.vehicles.size()
		d._check_keys(e, KEYS, p)
		var v: VehicleDef = VehicleDef.new()
		v.id = d._req_id(e, p)
		v.name_key = d._req_key(e, "name_key", p)
		v.desc_key = d._req_key(e, "desc_key", p)
		v.cost = d._req_num(e, "cost", p)
		v.req = d._opt_str(e, "req", p, "")
		v.controller = d._req_str(e, "controller", p)
		v.speed_ground = d._req_num(e, "speed_ground", p)
		v.speed_ref_height = d._opt_num(e, "speed_ref_height", p, 0.0)
		v.ceiling = d._opt_num(e, "ceiling", p, 0.0)
		v.tool = d._opt_str(e, "tool", p, "none")
		v.tool_reach = d._opt_num(e, "tool_reach", p, 0.0)
		v.tool_trees = d._opt_num(e, "tool_trees", p, 0.0)
		d.vehicles.append(v)


## Wertebereiche und Querverweise.
static func validate(d: Defs) -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in d.vehicles.size():
		var v: VehicleDef = d.vehicles[i]
		var p: String = "vehicles[%d]" % i
		d._unique(v.id, p, ids)
		d._positive(v.cost, p + ".cost")
		if i == 0 and v.req != "":
			d._err(p + ".req", "das erste Fahrzeug hat keinen Vorgänger")
		if i > 0 and v.req != d.vehicles[i - 1].id:
			d._err(
				p + ".req", "Vorgänger muss das vorige Fahrzeug sein (%s)" % d.vehicles[i - 1].id
			)
		if not (v.controller in CONTROLLERS):
			d._err(p + ".controller", "unbekannt '%s' (erlaubt: %s)" % [v.controller, CONTROLLERS])
		d._positive(v.speed_ground, p + ".speed_ground")
		d._at_least(v.speed_ref_height, 0.0, p + ".speed_ref_height")
		d._at_least(v.ceiling, 0.0, p + ".ceiling")
		if v.controller == "drive" and v.ceiling != 0.0:
			d._err(p + ".ceiling", "Bodenfahrzeuge haben keine Gipfelhöhe (ist %s)" % v.ceiling)
		if v.controller in ["hover", "wing"]:
			d._positive(v.ceiling, p + ".ceiling")
			d._positive(v.speed_ref_height, p + ".speed_ref_height")
		if not (v.tool in TOOLS):
			d._err(p + ".tool", "unbekannt '%s' (erlaubt: %s)" % [v.tool, TOOLS])
		d._at_least(v.tool_reach, 0.0, p + ".tool_reach")
		if v.tool == "none":
			if v.tool_trees != 0.0:
				d._err(p + ".tool_trees", "ohne Werkzeug kein tool_trees")
			continue
		d._positive(v.tool_reach, p + ".tool_reach")
		d._positive(v.tool_trees, p + ".tool_trees")
