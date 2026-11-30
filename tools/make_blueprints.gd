extends SceneTree
## Erzeugt die Musterwerke (M5.7 Holzwirtschaft Teil 1, `docs/HOLZWIRTSCHAFT.md` 4.6) und prüft
## sie mit dem echten Fluss-Rechner. Ausgabe: build/blueprints.json (nur der Abschnitt
## factory.blueprints); tools/splice_blueprints.py setzt ihn in data/balance.json ein.
##
## Aufbau: je Veredelungsstufe eigenständige Werkstraßen (Holzannahme -> Maschinenkette ->
## Verladerampe) mit eigener Stromversorgung aus der Brennstoffkette der Phase; jede Gruppe
## (eine oder zwei Straßen samt Kraftwerk) ist für sich stromautark, der Grundausbau sind die
## ersten Gruppen. Bänder verlegt ein Breitensuche-Router um alles Gesetzte herum; spätere
## Stufen setzen nur auf freie Felder (ersetzen nie etwas).
##
## Aufruf: godot --headless -s res://tools/make_blueprints.gd [-- --map]

const AREA: int = 128
const OUT: String = "res://build/blueprints.json"
const DIRS: Array[Vector2i] = [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]

var defs: Defs
var lay: FactoryLayout = FactoryLayout.new()
var blueprints: Array = []
var _groups: Array = []
var _cur: Array = []
var _fail: bool = false


func _init() -> void:
	defs = Defs.load_file()
	if not defs.is_valid():
		print("BP FEHLER: ", defs.errors)
		quit(1)
		return
	defs.factory.blueprints.clear()
	_stage1()
	_stage2()
	_stage3()
	_stage4()
	_stage5()
	_stage6()
	_stage7()
	_stage8()
	if _fail:
		_map()
		quit(1)
		return
	var f: FileAccess = FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(blueprints))
	f.close()
	_report()
	if "--map" in OS.get_cmdline_user_args():
		_map()
	quit(0)


# --- Werkzeuge -------------------------------------------------------------------------------


func _begin(_refinement: String) -> void:
	_groups = []


func _group() -> void:
	_cur = []
	_groups.append(_cur)


func _finish(refinement: String, base_groups: int) -> void:
	blueprints.append({"refinement": refinement, "base_groups": base_groups, "groups": _groups})


func put(type: String, x: int, y: int, rot: int = 0, recipe: String = "") -> FactoryLayout.Entity:
	var e: FactoryLayout.Entity = FactoryLayout.Entity.make(type, x, y, rot, recipe)
	var why: String = lay.can_place(defs.factory, e, 9, AREA)
	if why != "":
		print("BP FEHLER: %s bei (%d, %d) rot %d: %s" % [type, x, y, rot, why])
		_fail = true
		return e
	lay.add(e)
	_cur.append(e.to_array())
	return e


func port(e: FactoryLayout.Entity, name: String) -> FactoryLayout.Port:
	for p: FactoryLayout.Port in FactoryLayout.ports_of(defs.factory.part(e.type), e):
		if p.name == name:
			return p
	print("BP FEHLER: %s hat keinen Port %s" % [e.type, name])
	_fail = true
	return FactoryLayout.Port.new()


func _cell_before(p: FactoryLayout.Port) -> Vector2i:
	return Vector2i(
		floori((p.pos.x + p.normal.x - 1) / 2.0), floori((p.pos.y + p.normal.y - 1) / 2.0)
	)


func _free(c: Vector2i) -> bool:
	return (
		c.x >= 0
		and c.y >= 0
		and c.x < AREA
		and c.y < AREA
		and lay.index_at(defs.factory, c.x, c.y) < 0
	)


## Verbindet Ausgang [param out_name] von [param a] mit Eingang [param in_name] von [param b]
## über Bänder (Breitensuche um alles Gesetzte herum).
func link(
	a: FactoryLayout.Entity, out_name: String, b: FactoryLayout.Entity, in_name: String
) -> void:
	var po: FactoryLayout.Port = port(a, out_name)
	var pi: FactoryLayout.Port = port(b, in_name)
	if po.pos == pi.pos:
		return
	var s: Vector2i = _cell_before(po)
	var g: Vector2i = _cell_before(pi)
	if not _free(s) or not _free(g):
		print("BP FEHLER: kein Platz am Port %s.%s -> %s.%s" % [a.type, out_name, b.type, in_name])
		_fail = true
		return
	var prev: Dictionary[Vector2i, Vector2i] = {s: s}
	var queue: Array[Vector2i] = [s]
	var head: int = 0
	while head < queue.size() and not prev.has(g):
		var c: Vector2i = queue[head]
		head += 1
		for d: Vector2i in DIRS:
			var n: Vector2i = c + d
			if not prev.has(n) and _free(n):
				prev[n] = c
				queue.append(n)
	if not prev.has(g):
		print("BP FEHLER: kein Weg %s.%s -> %s.%s" % [a.type, out_name, b.type, in_name])
		_fail = true
		return
	var path: Array[Vector2i] = [g]
	while path[0] != s:
		path.insert(0, prev[path[0]])
	var specs: Array[Vector2i] = FactoryLayout.belt_cells(
		path, Vector2i(po.normal.x, po.normal.y), Vector2i(-pi.normal.x, -pi.normal.y)
	)
	for i: int in path.size():
		put("belt", path[i].x, path[i].y, specs[i].x, FactoryLayout.BELT_VARIANTS[specs[i].y])


## Setzt ein Bauteil [param type] so, dass sein Eingang [param in_name] dem Ausgang
## [param out_name] von [param a] gegenübersteht, [param gap] Felder entfernt (dazwischen Bänder);
## die Drehung ergibt sich aus der Richtung des Ausgangs.
func attach(
	a: FactoryLayout.Entity,
	out_name: String,
	type: String,
	in_name: String = "in",
	gap: int = 1,
	recipe: String = ""
) -> FactoryLayout.Entity:
	var po: FactoryLayout.Port = port(a, out_name)
	var m: DefsFactory.PartDef = defs.factory.part(type)
	var rot: int = 0
	for r: int in 4:
		if FactoryLayout.rotate(DefsFactory.normal_of(m, in_name), r) == -po.normal:
			rot = r
	var target: Vector2i = Vector2i(po.pos.x, po.pos.y) + po.normal * 2 * gap
	var local: Vector2i = FactoryLayout.rotate(m.ports[in_name], rot)
	var center: Vector2i = target - local
	var sz: Vector2i = FactoryLayout.rotated_size(m, rot)
	var e: FactoryLayout.Entity = put(
		type, floori((center.x - sz.x) / 2.0), floori((center.y - sz.y) / 2.0), rot, recipe
	)
	if not _fail:
		link(a, out_name, e, in_name)
	return e


## Kette: hängt [param types] ([typ, rezept]) nacheinander an out_main an (je ein Band Abstand).
func chain(first: FactoryLayout.Entity, types: Array) -> Array[FactoryLayout.Entity]:
	var out: Array[FactoryLayout.Entity] = [first]
	for t: Variant in types:
		var spec: Array = t
		var type: String = spec[0]
		var recipe: String = spec[1] if spec.size() > 1 else ""
		out.append(attach(out[out.size() - 1], "out_main", type, "in", 1, recipe))
	return out


# --- Stufen ----------------------------------------------------------------------------------


## Stufe 1 (Bauholz, P2): 4 Straßen Annahme -> Säge -> Rampe, je ein Heizwerk am Späne-Ausgang.
func _stage1() -> void:
	_begin("lumber")
	for i: int in 4:
		_group()
		var c: Array[FactoryLayout.Entity] = chain(
			put("intake", 4 * i, 30), [["sawmill"], ["dock"]]
		)
		attach(c[1], "out_side", "power_wood", "in", 0)
	_finish("lumber", 2)


## Stufe 2 (Tropenedelholz, P3): je Gruppe Straße A (Annahme -> Entrinder -> Säge -> Rampe),
## Rinde in die Leimküche, Leim an in_2 der Tischlerei von Straße B (Annahme -> Säge ->
## Tischlerei (Tisch) -> Lackiererei -> Rampe); zwei Heizwerke an den Späne-Ausgängen.
func _stage2() -> void:
	_begin("tropical")
	for i: int in 4:
		_group()
		var x: int = 8 * i
		var y: int = 0
		var a: Array[FactoryLayout.Entity] = chain(
			put("intake", x, y), [["debarker"], ["sawmill"], ["dock"]]
		)
		var glue: FactoryLayout.Entity = attach(a[1], "out_side", "glue_kitchen", "in", 0)
		var b: Array[FactoryLayout.Entity] = chain(
			put("intake", x + 4, y), [["sawmill"], ["carpentry", "table"], ["paint"], ["dock"]]
		)
		link(glue, "out_main", b[2], "in_2")
		attach(b[1], "out_side", "power_wood", "in", 0)
		var h: FactoryLayout.Entity = put("power_wood", x + 2, y + 13, 0)
		link(a[2], "out_side", h, "in")
	_finish("tropical", 2)


## Stufe 3 (Palmöl-Flächen, P4): je Gruppe zwei Straßen Annahme -> Säge -> Rampe; Späne über
## eine Weiche in Papiermühle -> Druckerei (Pacht) -> Rampe und in einen Köhlerofen; die
## Holzkohle der ersten Straße feuert ein Kohlekraftwerk.
func _stage3() -> void:
	_begin("palmoil")
	for gi: int in 2:
		_group()
		var coal: FactoryLayout.Entity = null
		for j: int in 2:
			var x: int = 16 * gi + 8 * j
			var y: int = 16
			var c: Array[FactoryLayout.Entity] = chain(put("intake", x, y), [["sawmill"], ["dock"]])
			var sp: FactoryLayout.Entity = attach(c[1], "out_side", "splitter", "in", 0)
			var p: FactoryLayout.Entity = attach(sp, "out_left", "pulp", "in", 1)
			chain(p, [["print"], ["dock"]])
			var kiln: FactoryLayout.Entity = attach(sp, "out_main", "charcoal_kiln", "in", 1)
			if j == 0:
				coal = put("power_coal", x + 4, y + 9, 0)
				link(kiln, "out_main", coal, "in")
			else:
				attach(kiln, "out_main", "dock", "in", 1)
	_finish("palmoil", 1)


## Papierstraße bei (x, y): Annahme -> Säge -> Rampe (Bretter); Späne nach oben in die
## Papierkette Papiermühle -> Druckerei (Pacht, dann [param papers]) -> [param end]. Links über
## der Rampe stehen die Zutaten: ein Köhlerofen mit eigener Annahme (Stämme -> Holzkohle) gibt
## Asche direkt an in_2 der CO₂-Vorlage. Rückgabe: [säge, köhlerofen, papiermühle, pacht,
## weitere Vorlagen …, ende].
func paper_line(x: int, y: int, papers: Array, end: String = "dock") -> Array[FactoryLayout.Entity]:
	var c: Array[FactoryLayout.Entity] = chain(put("intake", x, y), [["sawmill"], ["dock"]])
	var pulp: FactoryLayout.Entity = put("pulp", x + 2, y + 6, 0)
	var specs: Array = [["print", "tpl_lease"]]
	for r: Variant in papers:
		specs.append(["print", r])
	if end != "":
		specs.append([end])
	if end == "bourse":
		specs.append(["dock"])
	var p: Array[FactoryLayout.Entity] = chain(pulp, specs)
	link(c[1], "out_side", pulp, "in")
	var kiln: FactoryLayout.Entity = null
	if papers.size() > 0:
		var ik: Array[FactoryLayout.Entity] = chain(put("intake", x, y + 8), [["charcoal_kiln"]])
		kiln = ik[1]
	var out: Array[FactoryLayout.Entity] = [c[1], kiln]
	out.append_array(p)
	return out


## Stufe 4 (CO₂-Zertifikate, P5, Baureihe II): zwei Straßen; Köhlerofen (Stämme) gibt Asche an
## die CO₂-Vorlage, Holzkohle über eine Weiche ins Kohlekraftwerk und auf eine Rampe.
func _stage4() -> void:
	_begin("co2")
	for i: int in 2:
		_group()
		var x: int = 35 + 14 * i
		var l: Array[FactoryLayout.Entity] = paper_line(x, 0, ["tpl_co2"])
		var sp: FactoryLayout.Entity = attach(l[1], "out_main", "splitter", "in", 1)
		attach(sp, "out_main", "dock", "in", 1)
		var coal: FactoryLayout.Entity = put("power_coal", x + 5, 10, 0)
		link(sp, "out_left", coal, "in")
	_finish("co2", 1)


## Stufe 5 (Biomasse, P6, Baureihe II): zwei Straßen Annahme -> Entrinder -> Säge -> Rampe;
## Rinde in die Pelletpresse, Späne einer zweiten Säge links direkt an in_2; Späne der ersten
## Säge in die Pyrolyse-Anlage, Holzöl ins Ölkraftwerk, Rohgas an die Fackel.
func _stage5() -> void:
	_begin("biomass")
	for i: int in 2:
		_group()
		var x: int = 35 + 16 * i
		var y: int = 19
		var c: Array[FactoryLayout.Entity] = chain(
			put("intake", x, y), [["debarker"], ["sawmill"], ["dock"]]
		)
		var pyro: FactoryLayout.Entity = put("pyrolysis_plant", x + 3, y + 5, 3)
		link(c[2], "out_side", pyro, "in")
		var oil: FactoryLayout.Entity = put("power_oil", x + 8, y + 4, 0)
		link(pyro, "out_main", oil, "in")
		var s2: Array[FactoryLayout.Entity] = chain(put("intake", x, y + 11), [["sawmill"]])
		var pel: FactoryLayout.Entity = attach(s2[1], "out_side", "pellet", "in_2", 0)
		attach(s2[1], "out_main", "dock", "in", 1)
		attach(pel, "out_main", "dock", "in", 1)
		link(c[1], "out_side", pel, "in")
	_finish("biomass", 1)


## Stufe 6 (Bodenschatzrechte, P7, Baureihe II): Papierkette bis zum Schürfrecht; Holzkohle
## über eine Weiche an das Schürfrecht und in die Pyrolyse; Rohgas über den Gasometer in die
## Gasturbine, Holzöl auf eine Rampe.
func _stage6() -> void:
	_begin("minerals")
	for i: int in 2:
		_group()
		var x: int = 7 + 16 * i
		var y: int = 38
		var l: Array[FactoryLayout.Entity] = paper_line(x, y, ["tpl_co2", "tpl_mining"])
		var sp: FactoryLayout.Entity = attach(l[1], "out_main", "splitter", "in", 1)
		link(sp, "out_main", l[5], "in_2")
		var pyro: FactoryLayout.Entity = attach(sp, "out_left", "pyrolysis_plant", "in", 2)
		attach(pyro, "out_main", "dock", "in", 1)
		var gh: FactoryLayout.Entity = attach(pyro, "out_side", "gas_holder", "in", 1)
		attach(gh, "out_main", "power_gas", "in", 1)
	_finish("minerals", 1)


## Späte Straße (Baureihe III): Papierkette bis zum Artenpunkt; Holzkohle an das Schürfrecht
## und in den Großblock, Setzlinge aus der Baumschule (Späne über eine Weiche) an den Artenpunkt.
func species_line(x: int, y: int, end: String) -> Array[FactoryLayout.Entity]:
	var l: Array[FactoryLayout.Entity] = paper_line(
		x, y, ["tpl_co2", "tpl_mining", "tpl_species"], end
	)
	var sp: FactoryLayout.Entity = attach(l[1], "out_main", "splitter", "in", 1)
	var s3: Array[FactoryLayout.Entity] = chain(put("intake", x - 3, y + 14), [["sawmill"]])
	var nur: FactoryLayout.Entity = attach(s3[1], "out_side", "nursery", "in", 1)
	attach(s3[1], "out_main", "dock", "in", 1)
	var mb: FactoryLayout.Entity = put("power_megablock", x - 11, y + 6, 0)
	link(sp, "out_side", l[5], "in_2")
	link(sp, "out_left", mb, "in")
	link(nur, "out_main", l[6], "in_2")
	return l


## Stufe 7 (Biodiversitätspunkte, P8, Baureihe III): eine Straße samt Großblock.
func _stage7() -> void:
	_begin("offsets")
	_group()
	species_line(39, 38, "dock")
	_finish("offsets", 1)


## Stufe 8 (Regenwald-Futures, P9): eine Straße wie Stufe 7, am Ende die Waldbörse.
func _stage8() -> void:
	_begin("futures")
	_group()
	species_line(55, 38, "bourse")
	_finish("futures", 1)


# --- Bericht ---------------------------------------------------------------------------------


func _cells(bp: Dictionary, groups: int) -> FactoryLayout:
	var l: FactoryLayout = FactoryLayout.new()
	var gs: Array = bp["groups"]
	for g: int in mini(groups, gs.size()):
		for c: Variant in gs[g]:
			l.add(FactoryLayout.Entity.from_array(c))
	return l


func _report() -> void:
	var all: FactoryLayout = FactoryLayout.new()
	for bp: Dictionary in blueprints:
		var ref: String = bp["refinement"]
		var level: int = _level(ref)
		if (bp["groups"] as Array).is_empty():
			continue
		for size: String in ["base", "full"]:
			var n: int = bp["base_groups"] if size == "base" else (bp["groups"] as Array).size()
			var l: FactoryLayout = _cells(bp, n)
			var r: FactoryFlow.Result = FactoryFlow.solve(
				defs.factory, l, FactoryFlow.Context.for_level(defs.factory, level)
			)
			print(
				(
					"BP %-9s %-4s %3d Teile  cap_%d = %6.1f  D %7.1f A %7.1f phi %.3f  bbox %s"
					% [
						bp["refinement"],
						size,
						l.entities.size(),
						level,
						r.cap(level),
						r.demand_mw,
						r.supply_mw,
						r.phi,
						_bbox(l)
					]
				)
			)
		for c: Variant in (bp["groups"] as Array).reduce(
			func(acc: Array, g: Array) -> Array: return acc + g, []
		):
			all.add(FactoryLayout.Entity.from_array(c))
	var rall: FactoryFlow.Result = FactoryFlow.solve(
		defs.factory, all, FactoryFlow.Context.for_level(defs.factory, 9)
	)
	print(
		(
			"BP gesamt %d Teile, bbox %s, phi %.3f, D %.0f A %.0f"
			% [all.entities.size(), _bbox(all), rall.phi, rall.demand_mw, rall.supply_mw]
		)
	)
	for k: int in range(1, 10):
		print("BP   cap_%d = %.1f" % [k, rall.cap(k)])
	print("BP   spill ", rall.spill, " flare ", rall.flare)


func _level(id: String) -> int:
	for i: int in defs.refinements.size():
		if defs.refinements[i].id == id:
			return i
	return -1


func _bbox(l: FactoryLayout) -> String:
	var lo: Vector2i = Vector2i(9999, 9999)
	var hi: Vector2i = Vector2i(-1, -1)
	for e: FactoryLayout.Entity in l.entities:
		for c: Vector3i in FactoryLayout.cells_of(defs.factory.part(e.type), e):
			lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
			hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	return "%s..%s" % [lo, hi]


func _map() -> void:
	var sym: Dictionary[String, String] = {
		"intake": "I",
		"dock": "D",
		"belt": "=",
		"splitter": "Y",
		"merger": "M",
		"sawmill": "S",
		"debarker": "E",
		"glue_kitchen": "G",
		"carpentry": "T",
		"paint": "L",
		"pulp": "P",
		"print": "R",
		"charcoal_kiln": "K",
		"briquette_press": "B",
		"pellet": "Q",
		"pyrolysis_plant": "Z",
		"gas_holder": "O",
		"nursery": "N",
		"bourse": "X",
		"power_wood": "h",
		"power_diesel": "d",
		"power_coal": "c",
		"power_oil": "o",
		"power_gas": "g",
		"power_megablock": "m",
		"fuel_bunker": "t",
		"splitter_overflow": "y",
	}
	var hi: int = 0
	for e: FactoryLayout.Entity in lay.entities:
		hi = maxi(hi, e.y + 6)
	for y: int in range(mini(hi, AREA) - 1, -1, -1):
		var row: String = "%3d " % y
		for x: int in AREA:
			var e: FactoryLayout.Entity = lay.entity_at(defs.factory, x, y)
			row += "." if e == null else sym.get(e.type, "?")
		print(row.rstrip("."))
