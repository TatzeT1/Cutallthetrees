class_name SkillTree
extends RefCounted
## Wachstumsstrategie (M5.5 Teil 5, Konzept `docs/FREIE_WELT.md` 7.1/7.2). Reine Logik ohne
## Nodes: baut aus [Defs] die Knoten der vier Pfade, die von der Konzernzentrale ausgehen,
## berechnet je Knoten den Zustand und führt Käufe aus. Käufe gehen unverändert über das
## [ShopModel] der Partie ([method ShopModel.buy_producer], [method ShopModel.buy_upgrade_row],
## [method ShopModel.choose]); hier wird nichts an der Wirtschaft geändert, nur sortiert und
## gebündelt. Die Positionen liefert [SkillTreeLayout].
##
## Pfade und Zuordnung (automatisch aus balance.json, damit neue Einträge von selbst einen
## Platz bekommen):
## - Belegschaft: die Produzenten als große Knoten (einer je Stufe); die Entweder-oder-Paare
##   hängen als Weiche (zwei Knoten) am Produzenten ihrer Voraussetzung.
## - Effizienz: je Produzent ein Rang-Knoten mit allen Upgrades `pN_m<k>` (nach Preis
##   gekauft); übrige Upgrades eines Produzenten (Köhlerei, Lobby, Fabrik) als Abzweige.
## - Fuhrpark & Werkzeug: die Werkzeug-Leiter (M5.6b: Zahnstocher … Kettensäge) als
##   Rang-Knoten je Stufe ihrer Voraussetzung (der erste mit Griff-Abzweig),
##   Fahrzeuge als große Knoten mit ihrem Fahrzeug-Werkzeug (`tool_upgrade`) als Abzweig,
##   übrige Klick-Upgrades als kleine Knoten.
## - Veredelung: die Produkte als Kette (Brennholz ist von Anfang an vorhanden).
##
## Sichtbarkeit: Alles bis zur Stufe des höchsten freigeschalteten Produzenten ist sichtbar,
## die nächste Stufe als Umriss mit Schloss ([constant State.TEASER]), alles danach verborgen.

enum State { HIDDEN, TEASER, LOCKED, AVAILABLE, AFFORDABLE, OWNED, CUT }

const PATH_HQ: String = "hq"
const PATH_WORKFORCE: String = "workforce"
const PATH_EFFICIENCY: String = "efficiency"
const PATH_FLEET: String = "fleet"
const PATH_REFINEMENT: String = "refinement"
## Pfade in der Reihenfolge der Spuren (oben nach unten).
const PATHS: PackedStringArray = [PATH_WORKFORCE, PATH_EFFICIENCY, PATH_FLEET, PATH_REFINEMENT]
## Übersetzungs-Keys der Pfad-Schilder.
const PATH_KEYS: Dictionary[String, String] = {
	PATH_WORKFORCE: "TREE_PATH_WORKFORCE",
	PATH_EFFICIENCY: "TREE_PATH_EFFICIENCY",
	PATH_FLEET: "TREE_PATH_FLEET",
	PATH_REFINEMENT: "TREE_PATH_REFINEMENT",
}

const KIND_HQ: String = "hq"
const KIND_PRODUCER: String = "producer"
## Rang-Knoten: mehrere Upgrades, gekauft wird immer das nächste in Reihenfolge.
const KIND_RANK: String = "rank"
const KIND_UPGRADE: String = "upgrade"
## Werkzeug-Leiter als Rang-Knoten (einer je Stufe der Voraussetzung).
const KIND_TOOL: String = "tool"
const KIND_REFINEMENT: String = "refinement"
const KIND_CHOICE_OPTION: String = "choice_option"
const KIND_VEHICLE: String = "vehicle"

const HQ_ID: String = "hq"
const TOOLS_ID: String = "tools"
## Suffix der Rang-Knoten der Effizienz („p3_rank“).
const RANK_SUFFIX: String = "_rank"
## Upgrades, die in den Rang-Knoten ihres Produzenten gehören: `<produzent>_m<zahl>`.
const RANK_PATTERN: String = "^%s_m\\d+$"

## Empfehlung: angenommene Klicks pro Sekunde für den Wert eines Werkzeugs.
const ASSUMED_CLICKS_PER_S: float = 4.0
## Empfehlung: Zeitraum, über den der Einkommenszuwachs gemittelt wird (P8 erzeugt P7, P10
## repliziert sich). Wie im Playthrough-Bot.
const VALUE_HORIZON_S: float = 600.0
## Empfehlung: ein bezahlbares Fahrzeug, das höchstens diesen Anteil des Kapitals kostet,
## geht vor (wie der Simulator, Konzept 4).
const VEHICLE_CAPITAL_SHARE: float = 0.2

var shop: ShopModel
var eco: Economy
var defs: Defs
var state: GameState
## Optional für die Empfehlung (Einkommen über den Horizont); ohne nur der Sofort-Zuwachs.
var sim: Simulation = null
## Angenommene Klicks pro Sekunde für den Wert von Werkzeugen (der Bot setzt seine Rate). Nur
## eine Annahme der Empfehlung, kein Spielzustand (R4).
var clicks_per_s: float = ASSUMED_CLICKS_PER_S

var _nodes: Array[SkillNode] = []
## false, solange [method status] ohne Effekt-Texte rechnet.
var _details: bool = true
var _by_id: Dictionary[String, SkillNode] = {}


## Ein Knoten des Baums. [member refs] sind die balance.json-IDs in Kaufreihenfolge.
class SkillNode:
	extends RefCounted
	var id: String = ""
	var kind: String = ""
	var path: String = ""
	## Stufe = Index des Produzenten der Voraussetzung + 1 (0 = von Anfang an).
	var tier: int = 0
	## true = auf der Hauptlinie des Pfads, false = Abzweig am Knoten [member parent_id].
	var main: bool = true
	var parent_id: String = ""
	var refs: PackedStringArray = []
	## Entweder-oder: ID der Karte (nur [constant KIND_CHOICE_OPTION]).
	var choice_id: String = ""
	## Großer Knoten (Meilenstein: Produzent, Fahrzeug, Konzernzentrale).
	var big: bool = false
	## Icon-Kandidaten, der erste vorhandene gewinnt (dann der Platzhalter je Art).
	var icon_ids: PackedStringArray = []
	## Für den Kauf-Vergleich innerhalb einer Stufe.
	var sort_cost: float = 0.0


## Zustand eines Knotens im aktuellen Spielstand.
class Status:
	extends RefCounted
	var state: State = State.HIDDEN
	## Gekaufte Ränge (Produzent: Bestand) und Gesamtzahl (-1 = unbegrenzt).
	var level: int = 0
	var max_level: int = 1
	## Nächster Kauf: balance.json-ID, Name, Beschreibung, Preis, Stückzahl (Produzent).
	var next_id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var cost: float = 0.0
	var amount: int = 1
	## Voraussetzung (Name-Key des Produzenten, Anzahl, Bestand); "" = keine.
	var req_key: String = ""
	var req_count: int = 0
	var req_have: int = 0
	var effects: Array[ShopModel.EffectLine] = []

	## Etwas davon ist schon gekauft (Rang > 0, gewählt, Produzent im Bestand).
	func has_progress() -> bool:
		return level > 0 or state == State.OWNED

	func is_visible() -> bool:
		return state != State.HIDDEN


## Ergebnis eines Kaufs: Kennung für [method GameManager.notify_purchased] und Stückzahl.
class Purchase:
	extends RefCounted
	var tag: String = ""
	var count: int = 1


func _init(p_shop: ShopModel, p_sim: Simulation = null) -> void:
	shop = p_shop
	eco = p_shop.eco
	defs = p_shop.defs
	state = p_shop.state
	sim = p_sim
	_build()


# --- Aufbau ------------------------------------------------------------------------------


## Alle Knoten: zuerst die Konzernzentrale, dann je Pfad Hauptlinie nach Stufe und Preis, die
## Abzweige direkt hinter ihrem Knoten.
func nodes() -> Array[SkillNode]:
	return _nodes


func node(id: String) -> SkillNode:
	return _by_id.get(id, null)


func has_node(id: String) -> bool:
	return _by_id.has(id)


## Knoten-IDs eines Pfads in Reihenfolge (Hauptlinie und Abzweige).
func path_nodes(path: String) -> Array[SkillNode]:
	var out: Array[SkillNode] = []
	for n: SkillNode in _nodes:
		if n.path == path:
			out.append(n)
	return out


## Knoten, in dem die balance.json-ID [param ref_id] liegt, oder null.
func node_of_ref(ref_id: String) -> SkillNode:
	for n: SkillNode in _nodes:
		if n.refs.has(ref_id):
			return n
	return null


func _build() -> void:
	var hq: SkillNode = _make(HQ_ID, KIND_HQ, PATH_HQ, 0, [])
	hq.big = true
	hq.icon_ids = ["hq"]
	_nodes.append(hq)
	_by_id[hq.id] = hq
	var lanes: Dictionary[String, Array] = {}
	for p: String in PATHS:
		lanes[p] = []
	var branches: Dictionary[String, Array] = {}
	_collect_workforce(lanes[PATH_WORKFORCE], branches)
	_collect_efficiency(lanes[PATH_EFFICIENCY], branches)
	_collect_fleet(lanes[PATH_FLEET], branches)
	_collect_refinement(lanes[PATH_REFINEMENT])
	for p: String in PATHS:
		var mains: Array = lanes[p]
		mains.sort_custom(_main_before)
		var prev: String = HQ_ID
		for m: SkillNode in mains:
			m.parent_id = prev
			prev = m.id
			_add(m)
			var list: Array = branches.get(m.id, [])
			list.sort_custom(_main_before)
			for b: SkillNode in list:
				b.parent_id = m.id
				b.main = false
				_add(b)


func _add(n: SkillNode) -> void:
	_nodes.append(n)
	_by_id[n.id] = n


static func _main_before(a: SkillNode, b: SkillNode) -> bool:
	if a.tier != b.tier:
		return a.tier < b.tier
	if a.sort_cost != b.sort_cost:
		return a.sort_cost < b.sort_cost
	return a.id < b.id


func _make(id: String, kind: String, path: String, tier: int, refs: PackedStringArray) -> SkillNode:
	var n: SkillNode = SkillNode.new()
	n.id = id
	n.kind = kind
	n.path = path
	n.tier = tier
	n.refs = refs
	return n


func _tier_of(producer_id: String) -> int:
	return defs.producer_index(producer_id) + 1 if producer_id != "" else 0


func _collect_workforce(mains: Array, branches: Dictionary[String, Array]) -> void:
	for p: Defs.ProducerDef in defs.producers:
		var n: SkillNode = _make(p.id, KIND_PRODUCER, PATH_WORKFORCE, _tier_of(p.id), [p.id])
		n.big = true
		n.sort_cost = p.base_cost
		n.icon_ids = [p.id]
		mains.append(n)
	for c: Defs.ChoiceDef in defs.choices:
		var anchor: String = c.req_producer if c.req_producer != "" else defs.producers[0].id
		for o: Defs.UpgradeDef in c.options:
			var n: SkillNode = _make(
				o.id, KIND_CHOICE_OPTION, PATH_WORKFORCE, _tier_of(anchor), [o.id]
			)
			n.choice_id = c.id
			n.sort_cost = float(c.options.find(o))
			n.icon_ids = [o.id, "choice"]
			_branch(branches, anchor, n)


## Ist [param u] ein Klick-Upgrade (Werkzeug-Pfad)?
static func is_click_upgrade(u: Defs.UpgradeDef) -> bool:
	for fx: Defs.EffectDef in u.effects:
		if fx.type == Defs.EFFECT_CLICK_MULT or fx.type == Defs.EFFECT_CLICK_RATE_PCT:
			return true
	return false


## Gehört [param u] in den Rang-Knoten seines Produzenten (`pN_m<k>`)?
static func is_rank_upgrade(u: Defs.UpgradeDef) -> bool:
	var re: RegEx = RegEx.create_from_string(RANK_PATTERN % u.req_producer)
	return re.search(u.id) != null


func _collect_efficiency(mains: Array, branches: Dictionary[String, Array]) -> void:
	var by_cost: Array[Defs.UpgradeDef] = defs.upgrades.duplicate()
	by_cost.sort_custom(
		func(a: Defs.UpgradeDef, b: Defs.UpgradeDef) -> bool:
			return a.cost < b.cost if a.cost != b.cost else a.id < b.id
	)
	var ranks: Dictionary[String, SkillNode] = {}
	for u: Defs.UpgradeDef in by_cost:
		if is_click_upgrade(u) or not is_rank_upgrade(u):
			continue
		var rid: String = u.req_producer + RANK_SUFFIX
		if not ranks.has(rid):
			var n: SkillNode = _make(rid, KIND_RANK, PATH_EFFICIENCY, _tier_of(u.req_producer), [])
			n.sort_cost = u.cost
			n.icon_ids = [rid, "efficiency"]
			ranks[rid] = n
			mains.append(n)
		ranks[rid].refs.append(u.id)
	for u: Defs.UpgradeDef in by_cost:
		if is_click_upgrade(u) or is_rank_upgrade(u):
			continue
		var n: SkillNode = _make(
			u.id, KIND_UPGRADE, PATH_EFFICIENCY, _tier_of(u.req_producer), [u.id]
		)
		n.sort_cost = u.cost
		n.icon_ids = [u.id, "upgrade_up"]
		var rid: String = u.req_producer + RANK_SUFFIX
		if ranks.has(rid):
			_branch(branches, rid, n)
		else:
			mains.append(n)


func _collect_fleet(mains: Array, branches: Dictionary[String, Array]) -> void:
	var tools: SkillNode = null
	# Werkzeug-Leiter (M5.6b): je Stufe der Voraussetzung ein Rang-Knoten; der erste heißt
	# [constant TOOLS_ID] (Griff-Abzweig), die weiteren „tools_<produzent>“.
	for i: int in defs.tools.size():
		var t: Defs.ToolDef = defs.tools[i]
		var tier: int = _tier_of(t.req_producer)
		var last: SkillNode = mains.back() if not mains.is_empty() else null
		if last != null and last.kind == KIND_TOOL and last.tier == tier:
			last.refs.append(t.id)
			continue
		var id: String = TOOLS_ID if tools == null else TOOLS_ID + "_" + t.req_producer
		var n: SkillNode = _make(id, KIND_TOOL, PATH_FLEET, tier, [t.id])
		n.sort_cost = t.cost
		n.icon_ids = ["tool_" + t.id, "tool_axe"]
		mains.append(n)
		if tools == null:
			tools = n
	var tool_of_vehicle: Dictionary[String, String] = {}
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		var n: SkillNode = _make(v.id, KIND_VEHICLE, PATH_FLEET, _tier_of(v.req_producer), [v.id])
		n.big = true
		n.sort_cost = v.cost
		n.icon_ids = ["vehicle_" + v.id, v.req_producer]
		mains.append(n)
		if v.tool_upgrade != "":
			tool_of_vehicle[v.tool_upgrade] = v.id
	for u: Defs.UpgradeDef in defs.upgrades:
		if not is_click_upgrade(u):
			continue
		var n: SkillNode = _make(u.id, KIND_UPGRADE, PATH_FLEET, _tier_of(u.req_producer), [u.id])
		n.sort_cost = u.cost
		n.icon_ids = [u.id, "tool_grip" if u.id == "click_grip" else "tool_hammer"]
		if tool_of_vehicle.has(u.id):
			_branch(branches, tool_of_vehicle[u.id], n)
		elif _is_tool_mult(u) and tools != null:
			_branch(branches, TOOLS_ID, n)
		else:
			mains.append(n)


static func _is_tool_mult(u: Defs.UpgradeDef) -> bool:
	for fx: Defs.EffectDef in u.effects:
		if fx.type == Defs.EFFECT_CLICK_MULT:
			return true
	return false


func _collect_refinement(mains: Array) -> void:
	for r: Defs.RefinementDef in defs.refinements:
		var n: SkillNode = _make(
			r.id, KIND_REFINEMENT, PATH_REFINEMENT, _tier_of(r.req_producer), [r.id]
		)
		n.sort_cost = r.cost
		n.icon_ids = ["ref_" + r.id, "path_refinement"]
		mains.append(n)


func _branch(branches: Dictionary[String, Array], anchor: String, n: SkillNode) -> void:
	if not branches.has(anchor):
		branches[anchor] = []
	branches[anchor].append(n)


# --- Zustand -----------------------------------------------------------------------------


## Höchste Stufe mit freigeschaltetem Produzent (bis hier ist alles sichtbar).
func frontier_tier() -> int:
	var t: int = 0
	for p: Defs.ProducerDef in defs.producers:
		if eco.is_producer_unlocked(state, p.id):
			t = maxi(t, _tier_of(p.id))
	return t


## Zustand des Knotens [param id] (null bei unbekannter ID). [param details] = false spart
## die Effekt-Texte (Bot, Zähler am Baum-Knopf).
func status(id: String, fmt: NumberFormat, details: bool = true) -> Status:
	var n: SkillNode = node(id)
	if n == null:
		return null
	_details = details
	var s: Status = _raw_status(n, fmt)
	_details = true
	if s.state == State.AFFORDABLE and not shop.is_open():
		s.state = State.AVAILABLE
	if s.state == State.LOCKED and s.level == 0:
		var f: int = frontier_tier()
		if n.tier == f + 1:
			s.state = State.TEASER
		elif n.tier > f + 1:
			s.state = State.HIDDEN
	return s


## Zustände aller Knoten (ID -> Status).
func statuses(fmt: NumberFormat, details: bool = true) -> Dictionary[String, Status]:
	var out: Dictionary[String, Status] = {}
	for n: SkillNode in _nodes:
		out[n.id] = status(n.id, fmt, details)
	return out


func _raw_status(n: SkillNode, fmt: NumberFormat) -> Status:
	var s: Status = null
	match n.kind:
		KIND_HQ:
			s = Status.new()
			s.state = State.OWNED
			s.name_key = "TREE_HQ_NAME"
			s.desc_key = "TREE_HQ_DESC"
		KIND_PRODUCER:
			s = _producer_status(n)
		KIND_RANK, KIND_UPGRADE:
			s = _upgrade_status(n, fmt)
		KIND_TOOL:
			s = _tool_status(n, fmt)
		KIND_REFINEMENT:
			s = _refinement_status(n, fmt)
		KIND_CHOICE_OPTION:
			s = _choice_status(n, fmt)
		KIND_VEHICLE:
			s = _vehicle_status(n, fmt)
	return s if s != null else Status.new()


func _producer_status(n: SkillNode) -> Status:
	var s: Status = Status.new()
	var r: ShopModel.ProducerRow = shop.producer_row(n.refs[0])
	s.max_level = -1
	s.level = r.bought
	s.next_id = r.id
	s.name_key = r.name_key
	s.desc_key = r.desc_key
	s.cost = r.cost
	s.amount = r.amount
	if not r.unlocked:
		s.state = State.LOCKED
		if r.unlock_req_key != "":
			s.req_key = r.unlock_req_key
			s.req_count = 1
		return s
	if r.affordable:
		s.state = State.AFFORDABLE
	elif r.bought > 0:
		s.state = State.OWNED
	else:
		s.state = State.AVAILABLE
	return s


func _upgrade_status(n: SkillNode, fmt: NumberFormat) -> Status:
	var s: Status = Status.new()
	s.max_level = n.refs.size()
	var next: Defs.UpgradeDef = null
	for id: String in n.refs:
		if state.has_upgrade(id):
			s.level += 1
		elif next == null:
			next = defs.get_upgrade(id)
	if next == null:
		var last: Defs.UpgradeDef = defs.get_upgrade(n.refs[n.refs.size() - 1])
		s.state = State.OWNED
		s.name_key = last.name_key
		s.desc_key = last.desc_key
		s.effects = _describe(last.effects, fmt)
		return s
	s.next_id = next.id
	s.name_key = next.name_key
	s.desc_key = next.desc_key
	s.cost = next.cost
	s.effects = _describe(next.effects, fmt)
	_set_req(s, next.req_producer, next.req_count)
	if eco.is_upgrade_available(state, next.id):
		s.state = State.AFFORDABLE if next.cost <= state.capital else State.AVAILABLE
	else:
		s.state = State.LOCKED
	return s


func _tool_status(n: SkillNode, fmt: NumberFormat) -> Status:
	var s: Status = Status.new()
	s.max_level = n.refs.size()
	var first: int = tool_index(n.refs[0])
	var last: int = first + n.refs.size() - 1
	s.level = clampi(state.tool_level - first + 1, 0, s.max_level)
	var next: Defs.ToolDef = eco.next_tool(state)
	var next_i: int = state.tool_level + 1
	var shown: Defs.ToolDef = defs.tools[clampi(next_i, first, last)]
	s.name_key = shown.name_key
	s.desc_key = shown.desc_key
	s.effects = [_fx(ShopModel.FX_TOOL_KEY, fmt.number(shown.trees_per_click))]
	if next == null or next_i > last:
		s.state = State.OWNED
		return s
	s.next_id = shown.id
	s.cost = shown.cost
	_set_req(s, shown.req_producer, shown.req_count)
	if next_i < first or not eco.is_tool_available(state):
		s.state = State.LOCKED
		return s
	s.state = State.AFFORDABLE if next.cost <= state.capital else State.AVAILABLE
	return s


## Index des Werkzeugs [param id] in der Leiter (−1 = unbekannt).
func tool_index(id: String) -> int:
	for i: int in defs.tools.size():
		if defs.tools[i].id == id:
			return i
	return -1


## Ist das nächste Werkzeug der Leiter im Knoten [param n]?
func _next_tool_in(n: SkillNode) -> bool:
	var t: Defs.ToolDef = eco.next_tool(state)
	return t != null and n.refs.has(t.id)


func _refinement_status(n: SkillNode, fmt: NumberFormat) -> Status:
	var s: Status = Status.new()
	var idx: int = -1
	for i: int in defs.refinements.size():
		if defs.refinements[i].id == n.refs[0]:
			idx = i
	var r: Defs.RefinementDef = defs.refinements[idx]
	s.name_key = r.name_key
	s.desc_key = r.desc_key
	s.effects = [_fx(ShopModel.FX_REFINEMENT_KEY, fmt.money(r.price_per_tree))]
	if idx <= state.refinement_level:
		s.level = 1
		s.state = State.OWNED
		return s
	s.next_id = r.id
	s.cost = r.cost
	_set_req(s, r.req_producer, r.req_count)
	if idx == state.refinement_level + 1 and eco.is_refinement_available(state):
		s.state = State.AFFORDABLE if r.cost <= state.capital else State.AVAILABLE
	else:
		s.state = State.LOCKED
	return s


func _choice_status(n: SkillNode, fmt: NumberFormat) -> Status:
	var s: Status = Status.new()
	var c: Defs.ChoiceDef = defs.get_choice(n.choice_id)
	var o: Defs.UpgradeDef = null
	for opt: Defs.UpgradeDef in c.options:
		if opt.id == n.refs[0]:
			o = opt
	s.name_key = o.name_key
	s.desc_key = o.desc_key
	s.effects = _describe(o.effects, fmt)
	_set_req(s, c.req_producer, c.req_count)
	var chosen: String = state.choices.get(c.id, "")
	if chosen == o.id:
		s.level = 1
		s.state = State.OWNED
		return s
	if chosen != "":
		s.state = State.CUT
		return s
	s.next_id = o.id
	s.cost = o.cost
	if eco.is_choice_available(state, c.id):
		s.state = State.AFFORDABLE if o.cost <= state.capital else State.AVAILABLE
	else:
		s.state = State.LOCKED
	return s


func _vehicle_status(n: SkillNode, fmt: NumberFormat) -> Status:
	var s: Status = Status.new()
	var v: DefsVehicles.VehicleDef = defs.get_vehicle(n.refs[0])
	s.name_key = v.name_key
	s.desc_key = v.desc_key
	s.effects = [_fx(ShopModel.FX_VEHICLE_SPEED_KEY, fmt.number(roundf(Fleet.travel_speed(v))))]
	if v.ceiling > 0.0:
		s.effects.append(_fx(ShopModel.FX_VEHICLE_CEILING_KEY, fmt.number(v.ceiling)))
	_set_req(s, v.req_producer, maxi(v.req_count, 1))
	if Fleet.owns(state, v.id):
		s.level = 1
		s.state = State.OWNED
		return s
	s.next_id = v.id
	s.cost = v.cost
	if Fleet.is_unlocked(defs, state, v.id):
		s.state = State.AFFORDABLE if v.cost <= state.capital else State.AVAILABLE
	else:
		s.state = State.LOCKED
	return s


func _set_req(s: Status, req_producer: String, req_count: int) -> void:
	var p: Defs.ProducerDef = defs.get_producer(req_producer)
	if p == null:
		return
	s.req_key = p.name_key
	s.req_count = req_count
	s.req_have = state.get_bought(req_producer)


func _describe(effects: Array[Defs.EffectDef], fmt: NumberFormat) -> Array[ShopModel.EffectLine]:
	if not _details:
		return []
	return shop.describe_effects(effects, fmt)


static func _fx(key: String, value: String) -> ShopModel.EffectLine:
	var l: ShopModel.EffectLine = ShopModel.EffectLine.new()
	l.key = key
	l.value_text = value
	return l


## Investierte Ränge eines Pfads (Schild „BELEGSCHAFT 21“): Produzenten zählen mit ihrem
## Bestand, Rang-Knoten mit ihren Rängen, alles andere mit 1 je Kauf.
func invested(path: String) -> int:
	var total: int = 0
	for n: SkillNode in path_nodes(path):
		match n.kind:
			KIND_PRODUCER:
				total += state.get_bought(n.refs[0])
			KIND_TOOL:
				for id: String in n.refs:
					var i: int = tool_index(id)
					total += 1 if i >= 1 and i <= state.tool_level else 0
			KIND_REFINEMENT:
				var i: int = -1
				for k: int in defs.refinements.size():
					if defs.refinements[k].id == n.refs[0]:
						i = k
				total += 1 if i >= 1 and i <= state.refinement_level else 0
			KIND_CHOICE_OPTION:
				total += 1 if state.choices.get(n.choice_id, "") == n.refs[0] else 0
			KIND_VEHICLE:
				total += 1 if Fleet.owns(state, n.refs[0]) else 0
			_:
				for id: String in n.refs:
					total += 1 if state.has_upgrade(id) else 0
	return total


## Anzahl der Knoten, deren nächster Kauf gerade bezahlbar ist (Zahl am Baum-Knopf).
func affordable_count(fmt: NumberFormat) -> int:
	var n: int = 0
	for s: Status in statuses(fmt, false).values():
		if s.state == State.AFFORDABLE:
			n += 1
	return n


# --- Kauf --------------------------------------------------------------------------------


## Kauft den nächsten Schritt des Knotens [param id] (Produzenten im Kaufmodus [param mode],
## 0 = angezeigter Modus des [ShopModel]). null, wenn nicht möglich. Spieler kaufen über den
## Befehl `buy_node` ([method GameSession.apply]).
func buy(id: String, mode: int = 0) -> Purchase:
	var n: SkillNode = node(id)
	if n == null or not shop.is_open():
		return null
	var p: Purchase = Purchase.new()
	p.tag = _buy_step(n, p, mode)
	return p if p.tag != "" else null


## Führt den Kauf aus und liefert die Kennung ("" = nicht möglich); Stückzahl in [param p].
func _buy_step(n: SkillNode, p: Purchase, mode: int) -> String:
	var tag: String = ""
	match n.kind:
		KIND_PRODUCER:
			p.count = shop.buy_producer(n.refs[0], mode)
			tag = "producer:" + n.refs[0] if p.count > 0 else ""
		KIND_RANK, KIND_UPGRADE:
			var next: String = ""
			for ref: String in n.refs:
				if not state.has_upgrade(ref):
					next = ref
					break
			if next != "" and shop.buy_upgrade_row(ShopModel.KIND_UPGRADE, next):
				tag = ShopModel.KIND_UPGRADE + ":" + next
		KIND_TOOL:
			var t: Defs.ToolDef = eco.next_tool(state)
			if _next_tool_in(n) and shop.buy_upgrade_row(ShopModel.KIND_TOOL, t.id):
				tag = ShopModel.KIND_TOOL + ":" + t.id
		KIND_REFINEMENT:
			if shop.buy_upgrade_row(ShopModel.KIND_REFINEMENT, n.refs[0]):
				tag = ShopModel.KIND_REFINEMENT + ":" + n.refs[0]
		KIND_CHOICE_OPTION:
			if shop.choose(n.choice_id, n.refs[0]):
				tag = "choice:%s=%s" % [n.choice_id, n.refs[0]]
		KIND_VEHICLE:
			if shop.buy_upgrade_row(ShopModel.KIND_VEHICLE, n.refs[0]):
				tag = ShopModel.KIND_VEHICLE + ":" + n.refs[0]
	return tag


# --- Empfehlung (Taste Q) ----------------------------------------------------------------


## Empfohlener Knoten ("" = keiner): ein bezahlbares Fahrzeug unter 20 % des Kapitals, sonst
## der verfügbare Knoten mit dem besten Verhältnis Einkommenszuwachs / Preis (bei Gleichstand
## der günstigere, dann die Baum-Reihenfolge). Ohne messbaren Zuwachs (Lobby, Fahrzeuge) der
## günstigste verfügbare Knoten. Deterministisch.
func recommended(fmt: NumberFormat) -> String:
	if not shop.is_open():
		return ""
	var st: Dictionary[String, Status] = statuses(fmt, false)
	for n: SkillNode in _nodes:
		var s: Status = st[n.id]
		if (
			n.kind == KIND_VEHICLE
			and s.state == State.AFFORDABLE
			and s.cost <= state.capital * VEHICLE_CAPITAL_SHARE
		):
			return n.id
	var base: float = _value()
	var best: String = ""
	var best_ratio: float = 0.0
	var best_cost: float = INF
	var cheapest: String = ""
	var cheapest_cost: float = INF
	for n: SkillNode in _nodes:
		var s: Status = st[n.id]
		# Produzenten haben keine Höchststufe: OWNED heißt dort nur „gerade nicht bezahlbar“
		# (im Modus x10/xMax schon, wenn die Stückzahl des Modus fehlt).
		var open_producer: bool = n.kind == KIND_PRODUCER and s.state == State.OWNED
		if s.state != State.AVAILABLE and s.state != State.AFFORDABLE and not open_producer:
			continue
		# Produzenten: Preis einer Einheit, weil _gain den Zuwachs einer Einheit misst (der
		# Status-Preis gilt für die Stückzahl des Kaufmodus x10/xMax).
		var cost: float = s.cost
		if n.kind == KIND_PRODUCER:
			cost = eco.producer_cost(state, n.refs[0], 1)
		if cost <= 0.0:
			continue
		if cost < cheapest_cost:
			cheapest_cost = cost
			cheapest = n.id
		var ratio: float = _gain(n, base) / cost
		if ratio <= 0.0:
			continue
		if (
			ratio > best_ratio * (1.0 + 1e-9)
			or (absf(ratio - best_ratio) <= best_ratio * 1e-9 and cost < best_cost)
		):
			best = n.id
			best_ratio = ratio
			best_cost = cost
	return best if best != "" else cheapest


## Einkommenszuwachs je Sekunde durch den nächsten Schritt des Knotens [param id] (siehe
## [method income_value]); 0 ohne messbaren Zuwachs (Lobby, Fahrzeuge) oder bei unbekannter ID.
func income_gain(id: String) -> float:
	var n: SkillNode = node(id)
	return _gain(n, _value()) if n != null else 0.0


## Einkommen je Sekunde ohne Ereignis-Faktoren (über den Horizont gemittelt, falls eine
## Simulation vorliegt) plus [member clicks_per_s] Klicks.
func income_value() -> float:
	return _value()


func _value() -> float:
	var bonus: float = state.inspector_bonus_s
	var kind: String = state.resistance_kind
	state.inspector_bonus_s = 0.0
	state.resistance_kind = ""
	var m: Economy.Modifiers = eco.modifiers(state)
	var v: float = 0.0
	if sim != null:
		v = sim.flow(state, m).income_at(VALUE_HORIZON_S) / VALUE_HORIZON_S
	else:
		v = eco.income_per_second(state, m)
	v += clicks_per_s * eco.click_income(state, m)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return v


## Einkommenszuwachs durch den nächsten Schritt von [param n] (Zustand kurz geändert, dann
## exakt zurückgesetzt).
func _gain(n: SkillNode, base: float) -> float:
	var gain: float = 0.0
	match n.kind:
		KIND_PRODUCER:
			var id: String = n.refs[0]
			var had: bool = state.bought.has(id)
			var before: int = state.get_bought(id)
			state.bought[id] = before + 1
			gain = _value() - base
			if had:
				state.bought[id] = before
			else:
				state.bought.erase(id)
		KIND_RANK, KIND_UPGRADE:
			for ref: String in n.refs:
				if not state.has_upgrade(ref):
					state.upgrades[ref] = true
					gain = _value() - base
					state.upgrades.erase(ref)
					break
		KIND_TOOL:
			if _next_tool_in(n):
				state.tool_level += 1
				gain = _value() - base
				state.tool_level -= 1
		KIND_REFINEMENT:
			# Werk (M5.7): Der Zuwachs rechnet mit dem Werk der neuen Stufe (Musterwerk), sonst
			# zeigte eine Veredelung ohne Fremdvergabe gar keinen Nutzen.
			state.refinement_level += 1
			var k: int = clampi(state.refinement_level, 0, state.factory.u.size() - 1)
			var u_before: float = state.factory.u[k]
			if defs.factory.enabled:
				state.factory.u[k] = 1.0
			gain = _value() - base
			state.factory.u[k] = u_before
			state.refinement_level -= 1
		KIND_CHOICE_OPTION:
			state.choices[n.choice_id] = n.refs[0]
			gain = _value() - base
			state.choices.erase(n.choice_id)
	return maxf(gain, 0.0)
