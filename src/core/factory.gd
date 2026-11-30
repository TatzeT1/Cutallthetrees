class_name Factory
extends RefCounted
## Kopplung von Werk und Ökonomie (M5.7 Holzwirtschaft Teil 1, `docs/HOLZWIRTSCHAFT.md` 2.2,
## 2.5, 4.6, 9): Preisformel mit Fremdvergabe, Weltstämme über die Konzernstatistik,
## Schichtmeldung (Latch), Kauf und Erstattung von Bauteilen, Musterwerke und Bestandsschutz.
## Reine Logik ohne Nodes; alle Änderungen laufen über die Befehle der [GameSession].
##
## Preis = price_mult · (P_L − Σ_(k=1..L) ΔP_k · (1 − o_k) · (1 − u_k))
## (gleichbedeutend mit Σ ΔP_k · (o_k + (1 − o_k) · u_k), aber bei allen u = 1 bitgleich mit
## dem alten Preis price_mult · P_L). u_k = min(1, cap_k / wS) wird nur bei der Schichtmeldung
## gesetzt (alle [member DefsFactory.FactoryDef.latch_s] Sekunden Spielzeit, bei jedem Kauf und
## jeder Werksänderung); dazwischen ist der Preis konstant, die geschlossenen Formen der
## [Simulation] gelten unverändert.

## Musterwerk-IDs: "model:<veredelung>:base" bzw. ":full".
const MODEL_PREFIX: String = "model:"
const SIZE_BASE: String = "base"
const SIZE_FULL: String = "full"
## Weitere Ablehnungsgründe (zusätzlich zu denen aus [FactoryLayout]).
const DISABLED: String = "disabled"
const TOO_EXPENSIVE: String = "too_expensive"
const NOT_FOUND: String = "not_found"
const NOTHING_TO_DO: String = "nothing_to_do"
## Kleinste Weltrate für die Auslastung (gegen Division durch 0).
const MIN_WORLD_RATE: float = 1e-9
## Interim-Ausbau (bis Teil 4): Vollausbau, sobald er höchstens diesen Anteil des Kapitals kostet.
const FULL_CAPITAL_SHARE: float = 0.2


## true, wenn die Spieldaten ein Werk haben.
static func enabled(defs: Defs) -> bool:
	return defs.factory.enabled


## Rahmen des Fluss-Rechners für den aktuellen Ausbaustand.
static func context(defs: Defs, state: GameState) -> FactoryFlow.Context:
	return FactoryFlow.Context.for_level(defs.factory, state.refinement_level)


## Kantenlänge des Werksgeländes in Feldern (0 = noch kein Werk).
static func area(defs: Defs, state: GameState) -> int:
	return defs.factory.phase(state.refinement_level).area


## Rechnet den Fluss neu und legt Kapazitäten und Strom im Zustand ab (ohne Schichtmeldung).
static func refresh(defs: Defs, state: GameState) -> FactoryFlow.Result:
	var r: FactoryFlow.Result = FactoryFlow.solve(defs.factory, state.factory, context(defs, state))
	state.factory.cap = r.stage_cap
	state.factory.demand_mw = r.demand_mw
	state.factory.supply_mw = r.supply_mw
	state.factory.phi = r.phi
	return r


## Weltstämme je Sekunde wS: [param base_rate] Statistik-Bäume/s (automatisch, ohne Ereignisse
## und Klicks) in Weltbäumen der Konzession.
static func world_stems(conc: Concession, base_rate: float, felled: float) -> float:
	return conc.world_rate(base_rate, felled)


## Schichtmeldung: u_k = min(1, cap_k / wS) für k = 1 … 8, u_9 = u_8, u_0 = 1; die nächste
## Meldung folgt nach latch_s Sekunden Spielzeit.
static func latch(defs: Defs, state: GameState, world_rate: float) -> void:
	var fl: FactoryLayout = state.factory
	var ws: float = maxf(world_rate, MIN_WORLD_RATE)
	fl.u[0] = 1.0
	var last: int = DefsFactory.STAGES - 1
	for k: int in range(1, last):
		var c: float = fl.cap[k] if k < fl.cap.size() else 0.0
		fl.u[k] = clampf(c / ws, 0.0, 1.0)
	fl.u[last] = fl.u[last - 1]
	fl.latch_left_s = defs.factory.latch_s


## Preis je Baum mit Fremdvergabe und Auslastung (siehe Klassenbeschreibung).
static func price(defs: Defs, state: GameState, price_mult: float) -> float:
	var level: int = clampi(state.refinement_level, 0, defs.refinements.size() - 1)
	var full: float = defs.refinements[level].price_per_tree
	var lost: float = 0.0
	var fd: DefsFactory.FactoryDef = defs.factory
	for k: int in range(1, level + 1):
		var miss: float = 1.0 - state.factory.u[k]
		if miss > 0.0:
			var dp: float = (
				defs.refinements[k].price_per_tree - defs.refinements[k - 1].price_per_tree
			)
			lost += dp * (1.0 - fd.outsourcing[k]) * miss
	return (full - lost) * price_mult


## Preis ohne jedes Werk (alle u_k = 0 für k ≥ 1), ohne Preis-Multiplikatoren.
static func price_without_factory(defs: Defs, level: int) -> float:
	var lv: int = clampi(level, 0, defs.refinements.size() - 1)
	var p: float = defs.refinements[0].price_per_tree
	for k: int in range(1, lv + 1):
		var dp: float = defs.refinements[k].price_per_tree - defs.refinements[k - 1].price_per_tree
		p += dp * defs.factory.outsourcing[k]
	return p


## Wertschöpfungstiefe (Anzeige): realisierter Anteil am vollen Veredelungspreis (0 … 1).
static func depth(defs: Defs, state: GameState) -> float:
	var level: int = clampi(state.refinement_level, 0, defs.refinements.size() - 1)
	var full: float = defs.refinements[level].price_per_tree
	return price(defs, state, 1.0) / full if full > 0.0 else 1.0


# --- Kosten ----------------------------------------------------------------------------------


## Preis eines Bauteils vom Typ [param type], wenn schon [param owned] Stück stehen.
static func unit_price(m: DefsFactory.PartDef, owned: int) -> float:
	if m.free_first:
		return 0.0 if owned <= 0 else m.base_cost * pow(m.cost_growth, owned - 1)
	return m.base_cost * pow(m.cost_growth, owned)


## Preis des nächsten Stücks vom Typ [param type] (INF bei unbekanntem Typ).
static func next_cost(defs: Defs, state: GameState, type: String) -> float:
	var m: DefsFactory.PartDef = defs.factory.part(type)
	return INF if m == null else unit_price(m, state.factory.count(type))


## Erstattung beim Abriss eines Stücks vom Typ [param type] (= zuletzt gezahlter Stückpreis).
static func refund_value(defs: Defs, state: GameState, type: String) -> float:
	var m: DefsFactory.PartDef = defs.factory.part(type)
	var n: int = state.factory.count(type)
	return 0.0 if m == null or n <= 0 else unit_price(m, n - 1)


## Summe der Preise, wenn [param cells] in dieser Reihenfolge gesetzt würden.
static func cells_cost(defs: Defs, state: GameState, cells: Array[FactoryLayout.Entity]) -> float:
	var counts: Dictionary[String, int] = {}
	var total: float = 0.0
	for e: FactoryLayout.Entity in cells:
		var m: DefsFactory.PartDef = defs.factory.part(e.type)
		if m == null:
			return INF
		if not counts.has(e.type):
			counts[e.type] = state.factory.count(e.type)
		total += unit_price(m, counts[e.type])
		counts[e.type] += 1
	return total


# --- Bauen -----------------------------------------------------------------------------------


## Setzt [param e] und bezahlt es. "" bei Erfolg, sonst der Grund.
static func place(defs: Defs, state: GameState, e: FactoryLayout.Entity) -> String:
	if not enabled(defs):
		return DISABLED
	var why: String = state.factory.can_place(
		defs.factory, e, state.refinement_level, area(defs, state)
	)
	if why != FactoryLayout.OK:
		return why
	var cost: float = next_cost(defs, state, e.type)
	if cost > state.capital:
		return TOO_EXPENSIVE
	state.capital -= cost
	state.factory.spent += cost
	state.factory.add(e)
	return FactoryLayout.OK


## Reißt das Bauteil auf Feld (x, y, lvl) ab und erstattet den zuletzt gezahlten Stückpreis.
static func remove_at(defs: Defs, state: GameState, x: int, y: int, lvl: int) -> String:
	if not enabled(defs):
		return DISABLED
	var e: FactoryLayout.Entity = state.factory.entity_at(defs.factory, x, y, lvl)
	if e == null:
		return NOT_FOUND
	var back: float = refund_value(defs, state, e.type)
	state.factory.remove(e)
	state.capital += back
	state.factory.spent -= back
	return FactoryLayout.OK


## Reißt alle Bauteile im Rechteck ab (Ebene [param lvl]). Gibt die Zahl zurück.
static func remove_rect(
	defs: Defs, state: GameState, x0: int, y0: int, x1: int, y1: int, lvl: int
) -> int:
	var n: int = 0
	for y: int in range(mini(y0, y1), maxi(y0, y1) + 1):
		for x: int in range(mini(x0, x1), maxi(x0, x1) + 1):
			if remove_at(defs, state, x, y, lvl) == FactoryLayout.OK:
				n += 1
	return n


## Zieht Bänder als L-Pfad von (x0, y0) nach (x1, y1). Die erste Zelle nimmt das Gut aus
## Richtung [param in_dir] auf (ZERO = in Pfadrichtung), die letzte gibt es in Richtung
## [param out_dir] ab (ZERO = in Pfadrichtung). Alles oder nichts.
static func belt_entities(
	x0: int,
	y0: int,
	x1: int,
	y1: int,
	lvl: int,
	corner: int,
	in_dir: Vector2i = Vector2i.ZERO,
	out_dir: Vector2i = Vector2i.ZERO
) -> Array[FactoryLayout.Entity]:
	var out: Array[FactoryLayout.Entity] = []
	var path: Array[Vector2i] = FactoryLayout.l_path(x0, y0, x1, y1, corner)
	if path.is_empty():
		return out
	var first: Vector2i = Vector2i(0, 1)
	if path.size() > 1:
		first = path[1] - path[0]
	var last: Vector2i = (
		first if path.size() == 1 else path[path.size() - 1] - path[path.size() - 2]
	)
	var specs: Array[Vector2i] = FactoryLayout.belt_cells(
		path,
		in_dir if in_dir != Vector2i.ZERO else first,
		out_dir if out_dir != Vector2i.ZERO else last
	)
	for i: int in path.size():
		out.append(
			FactoryLayout.Entity.make(
				"belt",
				path[i].x,
				path[i].y,
				specs[i].x,
				FactoryLayout.BELT_VARIANTS[specs[i].y],
				lvl
			)
		)
	return out


## Ändert Rezept und Schichtmodell des Bauteils auf (x, y, lvl). [param shift] 0 = unverändert.
static func configure(
	defs: Defs, state: GameState, x: int, y: int, lvl: int, recipe: String, shift: int
) -> String:
	var e: FactoryLayout.Entity = state.factory.entity_at(defs.factory, x, y, lvl)
	if e == null:
		return NOT_FOUND
	var probe: FactoryLayout.Entity = FactoryLayout.Entity.from_array(e.to_array())
	probe.recipe = recipe
	if shift > 0:
		probe.shift = shift
	var why: String = state.factory.check_config(defs.factory, probe, state.refinement_level)
	if why != FactoryLayout.OK:
		return why
	e.recipe = probe.recipe
	e.shift = probe.shift
	state.factory.revision += 1
	return FactoryLayout.OK


# --- Musterwerke -----------------------------------------------------------------------------


## Zellen des Musterwerks [param id] ("model:<veredelung>:base|full"); leer, wenn unbekannt.
static func blueprint_cells(defs: Defs, id: String) -> Array[FactoryLayout.Entity]:
	var out: Array[FactoryLayout.Entity] = []
	var parts: PackedStringArray = id.split(":")
	if parts.size() != 3 or parts[0] + ":" != MODEL_PREFIX:
		return out
	var b: DefsFactory.BlueprintDef = null
	for bp: DefsFactory.BlueprintDef in defs.factory.blueprints:
		if bp.refinement == parts[1]:
			b = bp
	if b == null or not [SIZE_BASE, SIZE_FULL].has(parts[2]):
		return out
	var n: int = b.base_groups if parts[2] == SIZE_BASE else b.groups.size()
	for g: int in n:
		for c: Variant in b.groups[g]:
			var e: FactoryLayout.Entity = FactoryLayout.Entity.from_array(c)
			if e != null:
				out.append(e)
	return out


## ID des Musterwerks der Veredelung [param level] in Größe [param size] ("" = keins).
static func blueprint_id(defs: Defs, level: int, size: String) -> String:
	var b: DefsFactory.BlueprintDef = defs.factory.blueprint(level)
	return "" if b == null else "%s%s:%s" % [MODEL_PREFIX, b.refinement, size]


## Dreht [param cells] um rot × 90° um den Ursprung und verschiebt sie um (dx, dy).
static func transform(
	defs: Defs, cells: Array[FactoryLayout.Entity], dx: int, dy: int, rot: int
) -> Array[FactoryLayout.Entity]:
	var out: Array[FactoryLayout.Entity] = []
	for e: FactoryLayout.Entity in cells:
		var m: DefsFactory.PartDef = defs.factory.part(e.type)
		var t: FactoryLayout.Entity = FactoryLayout.Entity.from_array(e.to_array())
		if m == null:
			out.append(t)
			continue
		var lo: Vector2i = Vector2i(1 << 30, 1 << 30)
		for c: Vector3i in FactoryLayout.cells_of(m, e):
			var w: Vector2i = FactoryLayout.rotate(Vector2i(2 * c.x + 1, 2 * c.y + 1), rot)
			lo = Vector2i(mini(lo.x, floori((w.x - 1) / 2.0)), mini(lo.y, floori((w.y - 1) / 2.0)))
		t.x = lo.x + dx
		t.y = lo.y + dy
		t.rot = posmod(e.rot + rot, 4)
		out.append(t)
	return out


## Zellen aus [param cells], die noch nicht (genau so) stehen.
static func missing_cells(
	defs: Defs, state: GameState, cells: Array[FactoryLayout.Entity]
) -> Array[FactoryLayout.Entity]:
	var out: Array[FactoryLayout.Entity] = []
	for e: FactoryLayout.Entity in cells:
		var cur: FactoryLayout.Entity = state.factory.entity_at(defs.factory, e.x, e.y, e.lvl)
		if cur == null or not cur.same_as(e):
			out.append(e)
	return out


## Setzt alle fehlenden [param cells] (Musterwerk, Blaupause); was schon genau so steht, wird
## übersprungen. Alles oder nichts: Belegtes Feld, fehlende Freischaltung oder zu wenig Geld
## lehnen ab. [param pay] = false setzt kostenlos (Bestandsschutz).
static func place_cells(
	defs: Defs, state: GameState, cells: Array[FactoryLayout.Entity], pay: bool = true
) -> String:
	if not enabled(defs):
		return DISABLED
	var todo: Array[FactoryLayout.Entity] = missing_cells(defs, state, cells)
	if todo.is_empty():
		return NOTHING_TO_DO
	var cost: float = cells_cost(defs, state, todo) if pay else 0.0
	if cost > state.capital:
		return TOO_EXPENSIVE
	var probe: FactoryLayout = FactoryLayout.new()
	probe.entities = state.factory.entities.duplicate()
	for e: FactoryLayout.Entity in todo:
		var why: String = probe.can_place(
			defs.factory, e, state.refinement_level, area(defs, state)
		)
		if why != FactoryLayout.OK:
			return why
		probe.add(e)
	for e: FactoryLayout.Entity in todo:
		state.factory.add(e)
	state.capital -= cost
	state.factory.spent += cost
	return FactoryLayout.OK


## Kosten, um das Musterwerk [param id] zu vervollständigen (0 = steht schon; INF = unbekannt).
static func blueprint_cost(defs: Defs, state: GameState, id: String) -> float:
	var cells: Array[FactoryLayout.Entity] = blueprint_cells(defs, id)
	if cells.is_empty():
		return INF
	return cells_cost(defs, state, missing_cells(defs, state, cells))


## Bestandsschutz (Migration v5 → v6): Vollausbau aller freigegebenen Stufen kostenlos.
## Gibt die Zahl der gesetzten Bauteile zurück.
static func grant(defs: Defs, state: GameState) -> int:
	var before: int = state.factory.entities.size()
	for k: int in range(1, state.refinement_level + 1):
		var cells: Array[FactoryLayout.Entity] = blueprint_cells(
			defs, blueprint_id(defs, k, SIZE_FULL)
		)
		place_cells(defs, state, cells, false)
	state.factory.grant = false
	state.factory.granted_now = true
	return state.factory.entities.size() - before


## Nächster Interim-Ausbau (bis Teil 4, Schalter interim_autobuild): Grundausbau der ersten
## Stufe, deren Grundausbau fehlt und bezahlbar ist; sonst ein Vollausbau, der höchstens
## [constant FULL_CAPITAL_SHARE] des Kapitals kostet. "" = nichts zu tun.
static func interim_target(defs: Defs, state: GameState) -> String:
	if not enabled(defs) or not defs.factory.interim_autobuild:
		return ""
	for k: int in range(1, state.refinement_level + 1):
		var base: String = blueprint_id(defs, k, SIZE_BASE)
		var c: float = blueprint_cost(defs, state, base)
		if base != "" and c > 0.0 and c <= state.capital:
			return base
	for k: int in range(1, state.refinement_level + 1):
		var full: String = blueprint_id(defs, k, SIZE_FULL)
		var c: float = blueprint_cost(defs, state, full)
		if full != "" and c > 0.0 and c <= state.capital * FULL_CAPITAL_SHARE:
			return full
	return ""


## Bereinigt das Werk gegen die Spieldaten: unbekannte, gesperrte, überlappende oder
## außerhalb liegende Bauteile und solche über der Obergrenze werden verworfen und erstattet;
## Bestandsschutz wird eingelöst; Kapazitäten neu gerechnet. Gibt die Erstattung zurück.
static func sanitize(defs: Defs, state: GameState) -> float:
	var fl: FactoryLayout = state.factory
	if not enabled(defs):
		return 0.0
	fl.latch_left_s = clampf(fl.latch_left_s, 0.0, defs.factory.latch_s)
	var old: Array[FactoryLayout.Entity] = fl.sorted_entities()
	fl.clear()
	var refund: float = 0.0
	var level: int = state.refinement_level
	for e: FactoryLayout.Entity in old:
		if fl.can_place(defs.factory, e, level, area(defs, state)) == FactoryLayout.OK:
			fl.add(e)
		else:
			var m: DefsFactory.PartDef = defs.factory.part(e.type)
			if m != null:
				refund += unit_price(m, fl.count(e.type))
	state.capital += refund
	fl.spent = maxf(fl.spent - refund, 0.0)
	if fl.grant:
		grant(defs, state)
	refresh(defs, state)
	if refund > 0.0 or fl.granted_now:
		var eco: Economy = Economy.new(defs)
		eco.factory_latch(state)
	return refund
