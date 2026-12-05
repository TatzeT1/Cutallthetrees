class_name DefsFactory3Check
extends RefCounted
## Validator und Manifest-Abgleich für [DefsFactory3] (ausgelagert wegen der Dateigröße).
## Reine Logik ohne Nodes; Fehler landen in [member Defs.errors].


## Prüft den ganzen Abschnitt [param f].
static func run(d: Defs, f: DefsFactory3.Factory3Def) -> void:
	_settings(d, f)
	_belts_markets(d, f)
	_items(d, f)
	_parts(d, f)
	_recipes(d, f)


static func _settings(d: Defs, f: DefsFactory3.Factory3Def) -> void:
	var p: String = "factory3.settings"
	d._in_range(float(f.tick_hz), 1.0, 60.0, p + ".tick_hz")
	d._positive(float(f.cell_units), p + ".cell_units")
	d._positive(float(f.min_gap_u), p + ".min_gap_u")
	d._in_range(float(f.chunk_cells), 4.0, 256.0, p + ".chunk_cells")
	d._at_least(float(f.lot_stems), 1.0, p + ".lot_stems")
	d._at_least(float(f.tag_steps_per_octave), 1.0, p + ".tag_steps_per_octave")
	d._at_least(float(f.intake_buffer), 1.0, p + ".intake_buffer")
	d._in_range(f.shift_power_exp, 1.0, 3.0, p + ".shift_power_exp")
	d._at_least(float(f.spill_radius_m), 1.0, p + ".spill_radius_m")
	if f.shift_steps.is_empty() or not f.shift_steps.has(100):
		d._err(p + ".shift_steps", "muss 100 enthalten")
	if not _ascending(f.shift_steps):
		d._err(p + ".shift_steps", "aufsteigend und ≥ 1")
	if f.diesel_contracts.is_empty() or not _ascending(f.diesel_contracts):
		d._err(p + ".diesel_contracts", "mindestens ein Vertrag, aufsteigend und ≥ 1")
	if f.stage_price.size() != DefsFactory3.STAGES:
		d._err(p + ".stage_price", "braucht %d Werte" % DefsFactory3.STAGES)
	for i: int in f.stage_price.size():
		if not f.stage_price[i] > 0.0 or (i > 0 and f.stage_price[i] <= f.stage_price[i - 1]):
			d._err(p + ".stage_price", "positiv und aufsteigend")
	if f.outsourcing.size() != DefsFactory3.STAGES:
		d._err(p + ".outsourcing", "braucht %d Werte" % DefsFactory3.STAGES)
	for i: int in f.outsourcing.size():
		d._in_range(f.outsourcing[i], 0.0, 1.0, "%s.outsourcing[%d]" % [p, i])
	d._at_least(f.van_cost, 0.0, p + ".van_cost")
	d._at_least(f.van_growth, 1.0, p + ".van_growth")
	d._positive(f.money_scale, p + ".money_scale")
	# Die Tabelle gilt nur noch für Bestandsschutz und Simulator-Bot (Knoten, die es vor dem Pfad
	# „Fabrik“ schon gab); neue Knoten haben keine Stufe (`stage_of` = 99, nie geschenkt).
	for u: String in f.unlock_stage:
		if not f.unlocks.has(u):
			d._err(p + ".unlock_stage", "Knoten '%s' fehlt in factory3.unlocks" % u)
		var st: int = f.unlock_stage[u]
		if st < 0 or st >= DefsFactory3.STAGES:
			d._err(p + ".unlock_stage", "Knoten '%s' braucht eine Stufe 0 bis 9" % u)
	var bp: String = p + ".build"
	d._in_range(float(f.max_slope_cm), 0.0, 500.0, bp + ".max_slope_cm")
	d._in_range(
		float(f.max_slope_foundation_cm),
		float(f.max_slope_cm),
		1000.0,
		bp + ".max_slope_foundation_cm"
	)
	d._positive(float(f.foundation_cm), bp + ".foundation_cm")
	d._positive(float(f.storey_cm), bp + ".storey_cm")
	d._in_range(float(f.max_level), 1.0, 8.0, bp + ".max_level")
	d._in_range(float(f.max_belt_path), 2.0, 256.0, bp + ".max_belt_path")
	if f.limits.size() != DefsFactory3.LIMIT_KEYS.size():
		d._err(p + ".limits", "alle Grenzen nötig")
	for i: int in f.limits.size():
		d._at_least(float(f.limits[i]), 1.0, "%s.limits.%s" % [p, DefsFactory3.LIMIT_KEYS[i]])


## Streng aufsteigend und alle ≥ 1.
static func _ascending(v: PackedInt32Array) -> bool:
	for i: int in v.size():
		if v[i] < 1 or (i > 0 and v[i] <= v[i - 1]):
			return false
	return true


static func _unlock_ok(d: Defs, f: DefsFactory3.Factory3Def, id: String, p: String) -> void:
	if id != "" and not f.unlocks.has(id):
		d._err(p + ".unlock", "Knoten '%s' fehlt in factory3.unlocks" % id)


static func _belts_markets(d: Defs, f: DefsFactory3.Factory3Def) -> void:
	if f.belts.is_empty():
		d._err("factory3.belts", "mindestens Mk1")
	for i: int in f.belts.size():
		var b: DefsFactory3.BeltDef = f.belts[i]
		var p: String = "factory3.belts[%d]" % i
		if b.mk != i + 1:
			d._err(p + ".mk", "Stufen 1, 2, 3 … in Reihenfolge")
		if b.speed_u < 1 or b.speed_u >= f.min_gap_u:
			d._err(p + ".speed_u", "muss in [1, min_gap_u) liegen (höchstens ein Teil je Takt)")
		if i > 0 and b.speed_u <= f.belts[i - 1].speed_u:
			d._err(p + ".speed_u", "muss mit der Stufe wachsen")
		_unlock_ok(d, f, b.unlock, p)
	var ids: Dictionary[String, String] = {}
	for i: int in f.markets.size():
		var m: DefsFactory3.MarketDef = f.markets[i]
		var p: String = "factory3.markets[%d]" % i
		d._unique(m.id, p, ids)
		if not (m.finance_factor > 0.0 and m.finance_factor <= 1.0):
			d._err(p + ".finance_factor", "muss in (0, 1] liegen")
		_unlock_ok(d, f, m.unlock, p)
	if f.market("trader") == null:
		d._err("factory3.markets", "Markt 'trader' fehlt")


static func _items(d: Defs, f: DefsFactory3.Factory3Def) -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in f.items.size():
		var it: DefsFactory3.ItemDef = f.items[i]
		var p: String = "factory3.items[%d]" % i
		d._unique(it.id, p, ids)
		d._in_range(float(it.stage), 0.0, float(DefsFactory3.STAGES - 1), p + ".stage")
		d._positive(it.wood, p + ".wood")
		d._at_least(it.value, 0.0, p + ".value")
		d._positive(it.value_weight, p + ".value_weight")
		d._at_least(float(it.fuel_mws), 0.0, p + ".fuel_mws")
		if not DefsFactory3.ROLES.has(it.role):
			d._err(p + ".role", "unbekannte Rolle '%s'" % it.role)
		if it.role == "fuel" and it.fuel_mws <= 0:
			d._err(p + ".fuel_mws", "Brennstoff braucht einen Brennwert")
		if it.role == "finance" and it.stage < 4:
			d._err(p + ".role", "Finanzwaren haben Stufe ≥ 4")
		if (
			(it.role == "sale" or it.role == "finance")
			and f.stage_price.size() == DefsFactory3.STAGES
		):
			var ref: float = it.wood * f.stage_price[clampi(it.stage, 0, DefsFactory3.STAGES - 1)]
			ref *= it.value_weight
			if absf(it.value - ref) > DefsFactory3.VALUE_TOL * ref:
				d._err(
					p + ".value",
					(
						"V %s weicht über 30 %% von Holzanteil × Stufenpreis × Gewicht (%s) ab"
						% [it.value, ref]
					)
				)


static func _parts(d: Defs, f: DefsFactory3.Factory3Def) -> void:
	var ids: Dictionary[String, String] = {}
	for i: int in f.parts.size():
		var m: DefsFactory3.PartDef = f.parts[i]
		var p: String = "factory3.parts[%d]" % i
		d._unique(m.id, p, ids)
		if not DefsFactory3.KINDS.has(m.kind):
			d._err(p + ".kind", "unbekannte Art '%s'" % m.kind)
			continue
		var want_group: String = DefsFactory3.KIND_GROUPS[m.kind]
		if m.group != want_group:
			d._err(p + ".group", "Art '%s' gehört in Gruppe '%s'" % [m.kind, want_group])
		if (
			m.size.x < 1
			or m.size.y < 1
			or m.size.x > DefsFactory3.MAX_SIZE
			or m.size.y > DefsFactory3.MAX_SIZE
		):
			d._err(p + ".size", "1 bis %d Felder je Seite" % DefsFactory3.MAX_SIZE)
			continue
		d._at_least(m.base_cost, 0.0, p + ".base_cost")
		d._at_least(m.cost_growth, 1.0, p + ".cost_growth")
		d._at_least(float(m.levels), 1.0, p + ".levels")
		d._at_least(float(m.power_kw), 0.0, p + ".power_kw")
		_unlock_ok(d, f, m.unlock, p)
		_ports(d, m, p)
		_kind_rules(d, f, m, p)
	if f.limit("parts") < f.limit("machines"):
		d._err("factory3.settings.limits.parts", "mindestens so groß wie machines")


static func _ports(d: Defs, m: DefsFactory3.PartDef, p: String) -> void:
	var seen: Dictionary[Vector2i, String] = {}
	for name: String in m.ports:
		var local: Vector2i = m.ports[name]
		var pp: String = "%s.ports.%s" % [p, name]
		if not (DefsFactory3.INPUT_PORTS.has(name) or DefsFactory3.OUTPUT_PORTS.has(name)):
			d._err(pp, "unbekannter Port-Name")
			continue
		var n: Vector2i = DefsFactory3.normal_of(m.size, local)
		if n == Vector2i.ZERO:
			d._err(pp, "%s liegt nicht auf einer Kante der Grundfläche %s" % [local, m.size])
			continue
		var along: int = local.y if n.x != 0 else local.x
		var span: int = m.size.y if n.x != 0 else m.size.x
		if posmod(span + along, 2) != 1:
			d._err(pp, "%s liegt nicht auf der Mitte einer Feldkante" % local)
		if seen.has(local):
			d._err(pp, "gleiche Lage wie Port '%s'" % seen[local])
		seen[local] = name
	for name: String in m.port_dh_cm:
		if not m.ports.has(name):
			d._err("%s.port_dh_cm.%s" % [p, name], "kein solcher Port")


static func _need_ports(
	d: Defs, m: DefsFactory3.PartDef, p: String, names: PackedStringArray
) -> void:
	for port: String in names:
		if not m.ports.has(port):
			d._err(p + ".ports", "'%s' braucht Port '%s'" % [m.id, port])


static func _kind_rules(
	d: Defs, f: DefsFactory3.Factory3Def, m: DefsFactory3.PartDef, p: String
) -> void:
	if m.group != "" and f.limit(m.group) <= 0:
		d._err(p + ".group", "keine Grenze '%s'" % m.group)
	if m.unpowered_pct != 0 and m.kind != DefsFactory3.KIND_MACHINE:
		d._err(p + ".unpowered_pct", "nur für Maschinen (kind = machine)")
	if m.market != "" and m.kind != DefsFactory3.KIND_STORAGE:
		d._err(p + ".market", "nur für Lager (kind = storage)")
	match m.kind:
		DefsFactory3.KIND_BELT:
			_belt(d, m, p)
		DefsFactory3.KIND_SPLITTER, DefsFactory3.KIND_OVERFLOW, DefsFactory3.KIND_SORTER:
			_need_ports(d, m, p, ["in", "out_main", "out_left", "out_side"])
		DefsFactory3.KIND_MERGER:
			_need_ports(d, m, p, ["in", "in_left", "in_side", "out_main"])
		DefsFactory3.KIND_MACHINE:
			_need_ports(d, m, p, ["in", "out_main"])
			if f.recipes_for(m.id).is_empty():
				d._err(p, "Maschine ohne Rezept")
			d._in_range(float(m.unpowered_pct), 0.0, 100.0, p + ".unpowered_pct")
		DefsFactory3.KIND_PLANT:
			_plant(d, f, m, p)
		DefsFactory3.KIND_INTAKE:
			d._positive(float(m.buffer), p + ".buffer")
			_need_ports(d, m, p, ["out_main"])
		DefsFactory3.KIND_STORAGE:
			d._positive(float(m.stacks), p + ".stacks")
			d._positive(float(m.stack_size), p + ".stack_size")
			if m.market == "":
				_need_ports(d, m, p, ["in", "out_main"])
			else:
				_need_ports(d, m, p, ["in"])
				if f.market(m.market) == null:
					d._err(p + ".market", "unbekannter Markt '%s'" % m.market)
		DefsFactory3.KIND_STATION:
			d._positive(float(m.buffer), p + ".buffer")
			_need_ports(d, m, p, ["in", "out_main"])
		DefsFactory3.KIND_NODE:
			d._positive(float(m.radius_m), p + ".radius_m")
		DefsFactory3.KIND_PIECE:
			if not DefsFactory3.PIECES.has(m.piece):
				d._err(p + ".piece", "unbekannte Bauteil-Art '%s'" % m.piece)


static func _belt(d: Defs, m: DefsFactory3.PartDef, p: String) -> void:
	if m.lanes.is_empty():
		d._err(p + ".lanes", "Band braucht mindestens eine Spur")
	for lane: PackedStringArray in m.lanes:
		if not (m.ports.has(lane[0]) and DefsFactory3.is_input_port(lane[0])):
			d._err(p + ".lanes", "Eingang '%s' fehlt oder ist kein Eingang" % lane[0])
		if not (m.ports.has(lane[1]) and not DefsFactory3.is_input_port(lane[1])):
			d._err(p + ".lanes", "Ausgang '%s' fehlt oder ist kein Ausgang" % lane[1])
	d._positive(float(m.len_u), p + ".len_u")


static func _plant(
	d: Defs, f: DefsFactory3.Factory3Def, m: DefsFactory3.PartDef, p: String
) -> void:
	d._positive(float(m.radius_m), p + ".radius_m")
	if m.solar:
		# Fake-Solar: 0,0003 MW sind in ganzen kW 0; kein Brennstoff, kein Diesel.
		if m.power_kw != 0 or not m.fuels.is_empty() or m.diesel:
			d._err(p, "Fake-Solar hat keine Leistung, keinen Brennstoff und ist kein Diesel")
		return
	d._positive(float(m.power_kw), p + ".power_kw")
	d._in_range(float(m.efficiency_pct), 50.0, 300.0, p + ".efficiency_pct")
	d._at_least(float(m.ash_every), 0.0, p + ".ash_every")
	if m.diesel:
		if not m.fuels.is_empty():
			d._err(p + ".fuels", "Diesel-Aggregat hat keine Band-Brennstoffe")
		return
	if m.fuels.is_empty():
		d._err(p + ".fuels", "Kraftwerk braucht Brennstoffe")
	_need_ports(d, m, p, ["in"])
	for g: String in m.fuels:
		var it: DefsFactory3.ItemDef = f.item(g)
		if it == null or it.fuel_mws <= 0:
			d._err(p + ".fuels", "'%s' ist kein Gut mit Brennwert" % g)


static func _recipes(d: Defs, f: DefsFactory3.Factory3Def) -> void:
	var ids: Dictionary[String, String] = {}
	var produced: Dictionary[String, bool] = {}
	for i: int in f.recipes.size():
		var r: DefsFactory3.RecipeDef = f.recipes[i]
		var p: String = "factory3.recipes[%d]" % i
		d._unique(r.id, p, ids)
		_unlock_ok(d, f, r.unlock, p)
		for g: String in r.out_goods:
			produced[g] = true
		for g: String in r.side_goods:
			produced[g] = true
		var m: DefsFactory3.PartDef = f.part(r.machine)
		if m == null or not m.is_machine():
			d._err(p + ".machine", "'%s' ist keine Maschine" % r.machine)
			continue
		if r.has_in2() and not m.ports.has("in_2"):
			d._err(p, "zwei Zutaten, aber '%s' hat keinen Port in_2" % m.id)
		if not r.side_goods.is_empty():
			if not m.ports.has("out_side"):
				d._err(p + ".side", "'%s' hat keinen Port out_side" % m.id)
			if r.side_sink != DefsFactory3.SINK_SPILL and r.side_sink != DefsFactory3.SINK_FLARE:
				d._err(p + ".side_sink", "'spill' oder 'flare' nötig")
		elif r.side_sink != "":
			d._err(p + ".side_sink", "nur mit side")
	for i: int in f.items.size():
		var it: DefsFactory3.ItemDef = f.items[i]
		if it.role != "raw" and not produced.has(it.id):
			d._err("factory3.items[%d]" % i, "kein Rezept erzeugt '%s'" % it.id)


# --- Abgleich mit den Modell-Manifesten (nur Tests) -----------------------------------------


## Prüft Bauteile und Güter mit manifest = true gegen `<root>/<ordner>/manifest.json`: Modell
## vorhanden, Grundfläche = Größe × 2 m, jeder Port entspricht einem Empty gleichen Namens auf
## Bandhöhe + port_dh_cm. Gibt die Fehler zurück.
static func manifests(d: Defs, root: String = "res://assets/models") -> PackedStringArray:
	var errs: PackedStringArray = []
	var cache: Dictionary[String, Dictionary] = {}
	for m: DefsFactory3.PartDef in d.factory3.parts:
		if m.manifest:
			_check_part(m, root, cache, errs)
	for it: DefsFactory3.ItemDef in d.factory3.items:
		if it.manifest and it.model != "":
			if manifest_model(root, it.model, cache).is_empty():
				errs.append("%s: Modell '%s' fehlt im Manifest" % [it.id, it.model])
	return errs


static func _check_part(
	m: DefsFactory3.PartDef,
	root: String,
	cache: Dictionary[String, Dictionary],
	errs: PackedStringArray
) -> void:
	var model: Dictionary = manifest_model(root, m.model, cache)
	if model.is_empty():
		errs.append("%s: Modell '%s' fehlt im Manifest" % [m.id, m.model])
		return
	var fp: Variant = model.get("footprint", [])
	if typeof(fp) == TYPE_ARRAY and (fp as Array).size() == 4:
		var a: Array = fp
		var x0: float = a[0]
		var x1: float = a[1]
		var z0: float = a[2]
		var z1: float = a[3]
		var w: float = (x1 - x0) / DefsFactory3.CELL_M
		var h: float = (z1 - z0) / DefsFactory3.CELL_M
		if not is_equal_approx(w, m.size.x) or not is_equal_approx(h, m.size.y):
			errs.append("%s: Größe %s passt nicht zur Grundfläche %s" % [m.id, m.size, a])
	else:
		errs.append("%s: Manifest ohne Grundfläche" % m.id)
	var empties: Dictionary = model.get("empties", {})
	for port: String in m.ports:
		var e: Variant = empties.get(port)
		if typeof(e) != TYPE_ARRAY or (e as Array).size() != 3:
			errs.append("%s: Port '%s' fehlt als Empty" % [m.id, port])
			continue
		var ev: Array = e
		var want: Vector2i = m.ports[port]
		var want_z: float = DefsFactory3.PORT_HEIGHT + float(m.port_dh(port)) / 100.0
		var ex: float = ev[0]
		var ey: float = ev[1]
		var ez: float = ev[2]
		if (
			absf(ex - want.x) > DefsFactory3.MANIFEST_TOL
			or absf(ey - want.y) > DefsFactory3.MANIFEST_TOL
			or absf(ez - want_z) > DefsFactory3.MANIFEST_TOL
		):
			errs.append("%s: Port '%s' %s ≠ Empty %s" % [m.id, port, want, ev])


## Modell-Eintrag aus `<root>/<ordner>/manifest.json` (leer, wenn nicht vorhanden).
static func manifest_model(
	root: String, model: String, cache: Dictionary[String, Dictionary]
) -> Dictionary:
	var slash: int = model.rfind("/")
	if slash <= 0:
		return {}
	var folder: String = model.left(slash)
	if not cache.has(folder):
		var path: String = root.path_join(folder).path_join("manifest.json")
		var parsed: Variant = null
		if FileAccess.file_exists(path):
			var json: JSON = JSON.new()
			if json.parse(FileAccess.get_file_as_string(path)) == OK:
				parsed = json.data
		cache[folder] = parsed if typeof(parsed) == TYPE_DICTIONARY else {}
	var models: Variant = cache[folder].get("models", {})
	if typeof(models) != TYPE_DICTIONARY:
		return {}
	var v: Variant = (models as Dictionary).get(model.substr(slash + 1), {})
	return v if typeof(v) == TYPE_DICTIONARY else {}
