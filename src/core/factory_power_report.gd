class_name FactoryPowerReport
extends RefCounted
## Strom-Auskunft für die Anzeige (M5.11 Teil 2; `docs/HOLZWIRTSCHAFT.md` 6.1): aus den Netzen
## von [FactoryPower] die Kreise (Kraftwerke, Verteilerkästen) mit ihrem Netz für die Ringe im
## Bau-Modus und der Netz-Chip „Netz 2: 112 % Bedarf – drosselt auf 89 %“. Liest nur, verändert
## nichts und rechnet ganzzahlig (Prozent), damit Anzeige und Tests nicht von Gleitkomma abhängen.
## Reine Logik ohne Nodes.

## Zustände eines Netzes.
const ST_IDLE: String = "idle"
const ST_OK: String = "ok"
const ST_THROTTLED: String = "throttled"
const ST_NO_FUEL: String = "no_fuel"
## Übersetzungs-Keys der Netz-Chips je Zustand.
const CHIP_KEYS: Dictionary[String, String] = {
	"idle": "POWER_CHIP_IDLE",
	"ok": "POWER_CHIP_OK",
	"throttled": "POWER_CHIP_THROTTLED",
	"no_fuel": "POWER_CHIP_NO_FUEL",
}


## Ein Kreis (Kraftwerk oder Verteilerkasten): Mitte in Metern (Karten-y, nicht Welt-z) und Radius.
class Circle:
	extends RefCounted
	var part_id: int = 0
	var type: String = ""
	var x: int = 0
	var y: int = 0
	var radius: int = 0
	var net: int = -1
	var is_plant: bool = false
	## Das Kraftwerk verbrennt gerade (Vorrat > 0 oder Diesel in Vertrag).
	var burning: bool = false


## Auskunft zu einem Netz.
class NetInfo:
	extends RefCounted
	var index: int = -1
	var state: String = ST_IDLE
	var plants: int = 0
	var machines: int = 0
	var supply_kw: int = 0
	var demand_kw: int = 0
	## Bedarf in Prozent des Angebots (Angebot 0 und Bedarf > 0: 999).
	var demand_pct: int = 0
	## φ in Prozent (100 = voll versorgt).
	var phi_pct: int = 100


## Alle Kreise des Werks in der Reihenfolge der Teil-IDs.
static func circles(
	map: FactoryMap, power: FactoryPower, fd: DefsFactory3.Factory3Def
) -> Array[Circle]:
	var out: Array[Circle] = []
	for p: FactoryMap.Part in map.parts_sorted():
		var def: DefsFactory3.PartDef = fd.part(p.type)
		if def == null or def.radius_m <= 0:
			continue
		if not (def.is_plant() or def.kind == DefsFactory3.KIND_NODE):
			continue
		var c: Circle = Circle.new()
		var m: Vector2i = FactoryMap.center_m(def, p)
		c.part_id = p.id
		c.type = p.type
		c.x = m.x
		c.y = m.y
		c.radius = def.radius_m
		c.net = power.net_index(p.id)
		c.is_plant = def.is_plant()
		var pi: int = power.plant_index(p.id)
		c.burning = pi >= 0 and (power.pl_pool[pi] > 0 or power.pl_don[pi] == 1)
		out.append(c)
	return out


## Auskunft zum Netz [param net] (null bei unbekanntem Netz).
static func net_info(power: FactoryPower, net: int) -> NetInfo:
	var nets: Array[FactoryPower.PowerNet] = power.nets()
	if net < 0 or net >= nets.size():
		return null
	var n: FactoryPower.PowerNet = nets[net]
	var info: NetInfo = NetInfo.new()
	info.index = net
	info.plants = n.plants.size()
	info.machines = n.machines
	info.supply_kw = n.supply_kw
	info.demand_kw = n.demand_kw
	info.phi_pct = FactoryNodes.idiv(n.phi * 100, 1024)
	if n.demand_kw <= 0:
		info.state = ST_IDLE
		info.demand_pct = 0
	elif n.supply_kw <= 0:
		info.state = ST_NO_FUEL
		info.demand_pct = 999
	else:
		info.demand_pct = mini(999, FactoryNodes.idiv(n.demand_kw * 100, n.supply_kw))
		info.state = ST_OK if n.phi >= 1024 else ST_THROTTLED
	return info


## Auskunft zum Netz des Teils [param part_id] (Kraftwerk, Kasten oder Maschine); null ohne Netz.
static func info_for_part(power: FactoryPower, part_id: int) -> NetInfo:
	return net_info(power, power.net_index(part_id))


## Zustand des Kraftwerks [param part_id] für die Leuchte: "ok", "throttled" (Netz überlastet),
## "no_fuel" (kein Brennstoff, Netz hat Bedarf) oder "idle".
static func plant_state(power: FactoryPower, part_id: int) -> String:
	var pi: int = power.plant_index(part_id)
	if pi < 0:
		return ST_IDLE
	var info: NetInfo = net_info(power, power.pl_net[pi])
	var burning: bool = power.pl_pool[pi] > 0 or power.pl_don[pi] == 1
	if burning:
		return ST_THROTTLED if info != null and info.state == ST_THROTTLED else ST_OK
	return ST_NO_FUEL if info != null and info.demand_kw > 0 else ST_IDLE


## Key des Chip-Texts zum Zustand (`POWER_CHIP_*`).
static func chip_key(state: String) -> String:
	return CHIP_KEYS.get(state, "POWER_CHIP_IDLE")
