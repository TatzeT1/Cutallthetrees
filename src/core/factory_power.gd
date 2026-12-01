class_name FactoryPower
extends RefCounted
## Strom im Umkreis (M5.9 Teil 1, Paket B; `docs/HOLZWIRTSCHAFT.md` 6.1, 6.2): Kraftwerke und
## Verteilerkästen bilden Kreise; sich überlappende Kreise sind ein Netz (Union-Find über die
## sortierte ID-Liste), jede Maschine gehört zum Netz, in dessen Kreis ihr Mittelpunkt liegt.
## Je Netz und Takt: Bedarf D (Summe der arbeitenden Maschinen, Schichtmodell ^1,6) aus dem
## VORIGEN Takt, Angebot A (Kraftwerke mit Brennstoff), φ = min(1, A/D) in 1/1024; die Kraftwerke
## verbrennen anteilig zur Last min(1, D/A). Brennstoff liegt als Energievorrat (1/1024 kJ) im
## Kraftwerk; Asche fällt je `ash_every` Teilen an. Diesel-Aggregate laufen nach Liefervertrag
## ([method set_diesel_level]). Ganzzahlig, ohne Nodes.

## Energie-Vorrat: Zeit in Takten, die ein Kraftwerk bei Volllast puffern darf.
const POOL_TICKS: int = 200
## Asche-Puffer je Kraftwerk, danach nimmt es keinen Brennstoff mehr an.
const ASH_MAX: int = 4


## Ein Netz.
class PowerNet:
	extends RefCounted
	var index: int = 0
	## Teil-IDs der Kraftwerke und Verteilerkästen (aufsteigend).
	var plants: PackedInt32Array = []
	var nodes: PackedInt32Array = []
	var machines: int = 0
	var supply_kw: int = 0
	var demand_kw: int = 0
	var phi: int = 1024
	var burn_load: int = 0


## Netz-Index je Maschinen-/Kraftwerks-/Kasten-ID.
var net_of: Dictionary[int, int] = {}
var phi_arr: PackedInt32Array = []
## Bedarf der laufenden Maschinen im aktuellen Takt (kW), wird im nächsten Takt gelesen.
var dem: PackedInt32Array = []
## Aufeinanderfolgende Takte mit φ < 1 je Netz (W5).
var low_ticks: PackedInt32Array = []
var pl_id: PackedInt32Array = []
var pl_kw: PackedInt32Array = []
var pl_net: PackedInt32Array = []
var pl_pool: PackedInt64Array = []
var pl_cap: PackedInt64Array = []
var pl_ash_every: PackedInt32Array = []
var pl_ash_acc: PackedInt32Array = []
var pl_ash_out: PackedInt32Array = []
var pl_eff: PackedInt32Array = []
var pl_diesel: PackedByteArray = []
var pl_don: PackedByteArray = []
var pl_mask: Array[PackedByteArray] = []

var _fd: DefsFactory3.Factory3Def
var _nets: Array[PowerNet] = []
var _net_plants: Array[PackedInt32Array] = []
var _plant_idx: Dictionary[int, int] = {}
var _diesel_level: int = 0
## Gibt es ein Tanklager? Ohne läuft kein Diesel-Aggregat (6.2), auch mit Liefervertrag.
var _has_tank: bool = false


func _init(fd: DefsFactory3.Factory3Def) -> void:
	_fd = fd


## Alle Netze (nach kleinster Kreis-ID aufsteigend).
func nets() -> Array[PowerNet]:
	return _nets


## φ des Netzes [param net] in 1/1024 (Netz unbekannt: 0 = kein Strom).
func phi(net: int) -> int:
	return phi_arr[net] if net >= 0 and net < phi_arr.size() else 0


## Index des Netzes von Teil [param part_id] oder −1.
func net_index(part_id: int) -> int:
	return net_of.get(part_id, -1)


## Index des Kraftwerks [param part_id] oder −1.
func plant_index(part_id: int) -> int:
	return _plant_idx.get(part_id, -1)


func plant_count() -> int:
	return pl_id.size()


func set_diesel_level(level: int) -> void:
	_diesel_level = clampi(level, 0, _fd.diesel_contracts.size())
	_apply_diesel()


func diesel_level() -> int:
	return _diesel_level


func _apply_diesel() -> void:
	var allowed: int = 0
	if _diesel_level > 0 and _has_tank:
		allowed = _fd.diesel_contracts[_diesel_level - 1]
	var n: int = 0
	for pi: int in pl_id.size():
		if pl_diesel[pi] == 1:
			pl_don[pi] = 1 if n < allowed else 0
			n += 1


## Kosten-Leistung einer Maschine mit Schicht [param shift] in kW (Nennleistung · s^1,6).
func machine_kw(base_kw: int, shift: int) -> int:
	if shift == 100:
		return base_kw
	return roundi(float(base_kw) * pow(float(shift) / 100.0, _fd.shift_power_exp))


## Baut Kreise und Netze aus den Teilen von [param map] neu auf; Vorräte bleiben je Kraftwerk.
func rebuild(map: FactoryMap) -> void:
	var old_idx: Dictionary[int, int] = _plant_idx
	var old_pool: PackedInt64Array = pl_pool
	var old_acc: PackedInt32Array = pl_ash_acc
	var old_out: PackedInt32Array = pl_ash_out
	pl_id = PackedInt32Array()
	pl_kw = PackedInt32Array()
	pl_net = PackedInt32Array()
	pl_pool = PackedInt64Array()
	pl_cap = PackedInt64Array()
	pl_ash_every = PackedInt32Array()
	pl_ash_acc = PackedInt32Array()
	pl_ash_out = PackedInt32Array()
	pl_eff = PackedInt32Array()
	pl_diesel = PackedByteArray()
	pl_don = PackedByteArray()
	pl_mask = []
	_plant_idx = {}
	var cid: PackedInt32Array = []
	var cx: PackedInt32Array = []
	var cz: PackedInt32Array = []
	var cr: PackedInt32Array = []
	var mach_id: PackedInt32Array = []
	var mach_x: PackedInt32Array = []
	var mach_z: PackedInt32Array = []
	_has_tank = false
	for p: FactoryMap.Part in map.parts_sorted():
		var def: DefsFactory3.PartDef = _fd.part(p.type)
		if def == null:
			continue
		var c: Vector2i = FactoryMap.center_m(def, p)
		if def.kind == DefsFactory3.KIND_TANK:
			_has_tank = true
		if def.is_plant():
			var pi: int = pl_id.size()
			_plant_idx[p.id] = pi
			pl_id.append(p.id)
			pl_kw.append(def.power_kw)
			pl_net.append(-1)
			var oi: int = old_idx.get(p.id, -1)
			pl_pool.append(old_pool[oi] if oi >= 0 else 0)
			pl_cap.append(FactoryNodes.idiv(def.power_kw, 10) * 1024 * POOL_TICKS)
			pl_ash_every.append(def.ash_every)
			pl_ash_acc.append(old_acc[oi] if oi >= 0 else 0)
			pl_ash_out.append(old_out[oi] if oi >= 0 else 0)
			pl_eff.append(def.efficiency_pct)
			pl_diesel.append(1 if def.diesel else 0)
			pl_don.append(0)
			var mask: PackedByteArray = PackedByteArray()
			mask.resize(_fd.items.size())
			for f: String in def.fuels:
				var fi: int = _fd.item_index(f)
				if fi >= 0:
					mask[fi] = 1
			pl_mask.append(mask)
			cid.append(p.id)
			cx.append(c.x)
			cz.append(c.y)
			cr.append(def.radius_m)
		elif def.kind == DefsFactory3.KIND_NODE and def.radius_m > 0:
			cid.append(p.id)
			cx.append(c.x)
			cz.append(c.y)
			cr.append(def.radius_m)
		elif def.is_machine():
			mach_id.append(p.id)
			mach_x.append(c.x)
			mach_z.append(c.y)
	_apply_diesel()
	_build_nets(cid, cx, cz, cr, mach_id, mach_x, mach_z)


func _build_nets(
	cid: PackedInt32Array,
	cx: PackedInt32Array,
	cz: PackedInt32Array,
	cr: PackedInt32Array,
	mach_id: PackedInt32Array,
	mach_x: PackedInt32Array,
	mach_z: PackedInt32Array
) -> void:
	var n: int = cid.size()
	var parent: PackedInt32Array = PackedInt32Array()
	for i: int in n:
		parent.append(i)
	for i: int in n:
		for j: int in range(i + 1, n):
			var dx: int = cx[i] - cx[j]
			var dz: int = cz[i] - cz[j]
			var rr: int = cr[i] + cr[j]
			if dx * dx + dz * dz <= rr * rr:
				var a: int = _find(parent, i)
				var b: int = _find(parent, j)
				if a != b:
					parent[maxi(a, b)] = mini(a, b)
	var net_of_root: Dictionary[int, int] = {}
	_nets = []
	_net_plants = []
	net_of = {}
	var circle_net: PackedInt32Array = PackedInt32Array()
	for i: int in n:
		var root: int = _find(parent, i)
		if not net_of_root.has(root):
			net_of_root[root] = _nets.size()
			var pn: PowerNet = PowerNet.new()
			pn.index = _nets.size()
			_nets.append(pn)
			_net_plants.append(PackedInt32Array())
		var ni: int = net_of_root[root]
		circle_net.append(ni)
		net_of[cid[i]] = ni
		var pi: int = _plant_idx.get(cid[i], -1)
		if pi >= 0:
			pl_net[pi] = ni
			_nets[ni].plants.append(cid[i])
			_net_plants[ni].append(pi)
		else:
			_nets[ni].nodes.append(cid[i])
	var grid: Dictionary[Vector2i, PackedInt32Array] = {}
	for i: int in n:
		for gz: int in range(
			floori(float(cz[i] - cr[i]) / 32.0), floori(float(cz[i] + cr[i]) / 32.0) + 1
		):
			for gx: int in range(
				floori(float(cx[i] - cr[i]) / 32.0), floori(float(cx[i] + cr[i]) / 32.0) + 1
			):
				var key: Vector2i = Vector2i(gx, gz)
				var list: PackedInt32Array = grid.get(key, PackedInt32Array())
				list.append(i)
				grid[key] = list
	for k: int in mach_id.size():
		var key: Vector2i = Vector2i(
			floori(float(mach_x[k]) / 32.0), floori(float(mach_z[k]) / 32.0)
		)
		var found: int = -1
		for i: int in grid.get(key, PackedInt32Array()):
			var dx: int = mach_x[k] - cx[i]
			var dz: int = mach_z[k] - cz[i]
			if dx * dx + dz * dz <= cr[i] * cr[i]:
				found = circle_net[i]
				break
		if found >= 0:
			net_of[mach_id[k]] = found
			_nets[found].machines += 1
	var old_dem: PackedInt32Array = dem
	dem = PackedInt32Array()
	phi_arr = PackedInt32Array()
	low_ticks = PackedInt32Array()
	for i: int in _nets.size():
		dem.append(old_dem[i] if i < old_dem.size() else 0)
		phi_arr.append(1024)
		low_ticks.append(0)


func _find(parent: PackedInt32Array, i: int) -> int:
	var r: int = i
	while parent[r] != r:
		r = parent[r]
	while parent[i] != r:
		var nx: int = parent[i]
		parent[i] = r
		i = nx
	return r


## Ein Takt: φ und Last je Netz aus dem Bedarf des vorigen Takts, Kraftwerke verbrennen.
func step() -> void:
	for ni: int in _nets.size():
		var plants: PackedInt32Array = _net_plants[ni]
		var a: int = 0
		for pi: int in plants:
			if pl_pool[pi] > 0 or pl_don[pi] == 1:
				a += pl_kw[pi]
		var d: int = dem[ni]
		dem[ni] = 0
		var ph: int = 1024
		var ld: int = 0
		if d > 0:
			if a > 0:
				ph = mini(1024, FactoryNodes.idiv(a * 1024, d))
				ld = mini(1024, FactoryNodes.idiv(d * 1024, a))
			else:
				ph = 0
		phi_arr[ni] = ph
		if ph < 1024:
			low_ticks[ni] += 1
		else:
			low_ticks[ni] = 0
		var net: PowerNet = _nets[ni]
		net.supply_kw = a
		net.demand_kw = d
		net.phi = ph
		net.burn_load = ld
		if ld > 0:
			for pi: int in plants:
				if pl_pool[pi] > 0:
					pl_pool[pi] = maxi(pl_pool[pi] - FactoryNodes.idiv(pl_kw[pi], 10) * ld, 0)


## true, wenn das Kraftwerk [param pi] das Gut [param g] annimmt (Brennstoff, Platz, Asche).
func can_fuel(pi: int, g: int) -> bool:
	return pl_mask[pi][g] == 1 and pl_pool[pi] < pl_cap[pi] and pl_ash_out[pi] < ASH_MAX


## Nimmt ein Teil mit [param fuel_kj] kJ Brennwert an (vorher [method can_fuel]).
func add_fuel(pi: int, fuel_kj: int) -> void:
	pl_pool[pi] += FactoryNodes.idiv(fuel_kj * 1024 * pl_eff[pi], 100)
	var every: int = pl_ash_every[pi]
	if every > 0:
		pl_ash_acc[pi] += 1
		if pl_ash_acc[pi] >= every:
			pl_ash_acc[pi] -= every
			pl_ash_out[pi] += 1


## Zeilen `[id, vorrat, aschezähler, asche]` je Kraftwerk, dazu Bedarf und Zähler je Netz.
func to_dict() -> Dictionary:
	var rows: Array = []
	for pi: int in pl_id.size():
		rows.append([pl_id[pi], pl_pool[pi], pl_ash_acc[pi], pl_ash_out[pi]])
	return {
		"plants": rows,
		"dem": Array(dem),
		"low": Array(low_ticks),
		"diesel": _diesel_level,
	}


## Lädt die Zustände (nach [method rebuild] mit demselben Werk).
func load_dict(v: Variant) -> void:
	if typeof(v) != TYPE_DICTIONARY:
		return
	var d: Dictionary = v
	var rows: Variant = d.get("plants", [])
	if typeof(rows) == TYPE_ARRAY:
		for r: Variant in rows as Array:
			if typeof(r) != TYPE_ARRAY or (r as Array).size() != 4:
				continue
			var a: Array = r
			var pi: int = _plant_idx.get(FactoryMap.as_int(a[0]), -1)
			if pi < 0:
				continue
			pl_pool[pi] = maxi(FactoryMap.as_int(a[1]), 0)
			pl_ash_acc[pi] = maxi(FactoryMap.as_int(a[2]), 0)
			pl_ash_out[pi] = clampi(FactoryMap.as_int(a[3]), 0, ASH_MAX)
	_load_ints(d.get("dem", []), dem)
	_load_ints(d.get("low", []), low_ticks)
	set_diesel_level(maxi(FactoryMap.as_int(d.get("diesel", 0)), 0))


func _load_ints(src: Variant, dst: PackedInt32Array) -> void:
	if typeof(src) != TYPE_ARRAY:
		return
	var a: Array = src
	for i: int in mini(a.size(), dst.size()):
		var n: int = FactoryMap.as_int(a[i])
		dst[i] = maxi(n, 0) if n != FactoryMap.BAD_INT else 0
