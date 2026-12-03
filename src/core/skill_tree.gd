class_name SkillTree
extends RefCounted
## Wachstumsstrategie (M5.5 Teil 5, Konzept `docs/FREIE_WELT.md` 7.1/7.2; seit M5.8 sechs Pfade
## nach `docs/FORTSCHRITT.md` 4.1). Reine Logik ohne Nodes: baut aus [Defs] die Knoten der
## Pfade, die von der Konzernzentrale ausgehen, berechnet je Knoten den Zustand und führt Käufe
## aus. Käufe gehen über das [ShopModel] der Partie; hier wird nichts an der Wirtschaft
## geändert, nur sortiert und gebündelt. Die Positionen liefert [SkillTreeLayout].
##
## Pfade (automatisch aus balance.json, Feld `path` der Upgrades):
## - Belegschaft: die Produzenten als große Knoten; die früheren Weichen-Optionen hängen als
##   normale Abzweige (beide kaufbar) am Produzenten ihrer Voraussetzung.
## - Effizienz: je Produzent ein Rang-Knoten mit allen Upgrades `pN_m<k>`; übrige Upgrades eines
##   Produzenten (Köhlerei, Lobby, Fabrik) als Abzweige.
## - Logistik, Forst, Charakter: Ketten über `req` (Rang r setzt r−1 voraus) als Rang-Knoten,
##   einzelne Knoten ohne Kette als kleine Knoten; Platzhalter (B1) sind sichtbar, nicht kaufbar.
## - Fabrik (M5.9 Teil 3, `docs/HOLZWIRTSCHAFT.md` 8): 34 Knoten, die neun Produktlinien (frühere
##   Veredelung, Brennholz ist die Startstufe ohne Knoten) als Hauptkette, alle übrigen Knoten
##   (Upgrades mit `path: "factory"` und dem Effekt `factory_unlock`) als Abzweige an ihrem
##   Vorgänger (`req`, auch Abzweige von Abzweigen); Gate = Vorgänger + Geld.
## Werkzeuge, Ausrüstung und Fahrzeuge stehen beim Händler ([ShopCatalog]).
##
## Freischalten (FORTSCHRITT 2): Vorgänger + Preis, keine Weichen, kein Gate über die
## Konzernstufe. Sichtbarkeit: Belegschaft und Effizienz bis zur Stufe des höchsten
## freigeschalteten Produzenten, die nächste als Umriss ([constant State.TEASER]); in den übrigen
## Pfaden ist jeder Knoten sichtbar, dessen Vorgänger gekauft ist, der nächste als Umriss.

enum State { HIDDEN, TEASER, LOCKED, AVAILABLE, AFFORDABLE, OWNED }

const PATH_HQ: String = "hq"
const PATH_WORKFORCE: String = DefsProgress.PATH_WORKFORCE
const PATH_EFFICIENCY: String = DefsProgress.PATH_EFFICIENCY
const PATH_LOGISTICS: String = DefsProgress.PATH_LOGISTICS
const PATH_FORESTRY: String = DefsProgress.PATH_FORESTRY
const PATH_FACTORY: String = DefsProgress.PATH_FACTORY
const PATH_CHARACTER: String = DefsProgress.PATH_CHARACTER
## Pfade in der Reihenfolge der Spuren (oben nach unten).
const PATHS: PackedStringArray = [
	PATH_WORKFORCE, PATH_EFFICIENCY, PATH_LOGISTICS, PATH_FORESTRY, PATH_FACTORY, PATH_CHARACTER
]
## Übersetzungs-Keys der Pfad-Schilder.
const PATH_KEYS: Dictionary[String, String] = {
	PATH_WORKFORCE: "TREE_PATH_WORKFORCE",
	PATH_EFFICIENCY: "TREE_PATH_EFFICIENCY",
	PATH_LOGISTICS: "TREE_PATH_LOGISTICS",
	PATH_FORESTRY: "TREE_PATH_FORESTRY",
	PATH_FACTORY: "TREE_PATH_FACTORY",
	PATH_CHARACTER: "TREE_PATH_CHARACTER",
}
## Pfade, deren Sichtbarkeit an der Produzentenstufe hängt.
const PRODUCER_PATHS: PackedStringArray = [PATH_WORKFORCE, PATH_EFFICIENCY]

const KIND_HQ: String = "hq"
const KIND_PRODUCER: String = "producer"
## Rang-Knoten: mehrere Upgrades, gekauft wird immer das nächste in Reihenfolge.
const KIND_RANK: String = "rank"
const KIND_UPGRADE: String = "upgrade"
const KIND_REFINEMENT: String = "refinement"
## Anheuern (Abholer, Forst-Personal): zählbar bis max_count, Preis wie Produzenten ([SkillHire]).
const KIND_HIRE: String = "hire"

## Faktor, mit dem die Produzenten-Grundpreise für die Spaltenwahl [method _tier_of_cost] auf die
## Preisphase vor dem Fabrik-Umbau (Paket C, Preise ÷ 10) hochgerechnet werden.
const PRODUCER_COST_SCALE: float = 10.0
const HQ_ID: String = "hq"
## Suffix der Rang-Knoten der Effizienz („p3_rank“).
const RANK_SUFFIX: String = "_rank"
## Upgrades, die in den Rang-Knoten ihres Produzenten gehören: `<produzent>_m<zahl>`.
const RANK_PATTERN: String = "^%s_m\\d+$"
## Rang-Ketten der übrigen Pfade: `<name>_<zahl>` (Knoten-ID ohne Zahl).
const CHAIN_PATTERN: String = "^(.+)_\\d+$"
## Rang-Ketten im Pfad Fabrik: einstellige Zahl (`diesel_1` … `diesel_3`); `shift_150` ist keine.
const FACTORY_CHAIN_PATTERN: String = "^(.+)_[1-9]$"
## Platzhalter-Icons der Fabrik-Knoten aus `assets/ui/skill_icons`, bis eigene Icons vorliegen.
const FACTORY_ICON_FALLBACK: Dictionary[String, String] = {
	"trucks": "path_fleet",
	"foundations": "scale_alt",
	"belt_mk2": "speed",
	"belt_mk3": "speed",
	"belt_mk4": "speed",
	"splitter_overflow": "cycle",
	"sorter": "cycle",
	"diesel": "rank_up",
	"blueprints": "briefcase_alt",
	"board": "p8_factory",
	"shift_150": "stopwatch",
	"shift_200": "stopwatch",
	"shift_250": "stopwatch",
	"storage_l": "briefcase_alt",
	"charcoal": "p5_charcoal",
	"chipper": "path_tools",
	"power_node": "upgrade_up",
	"briquettes": "p5_charcoal",
	"harbor": "path_fleet",
	"floors": "growth",
	"pyrolysis": "efficiency",
	"fake_solar": "income",
	"rail": "path_fleet",
	"pyrogas": "efficiency",
	"megablock": "p8_factory",
}

## Empfehlung: angenommene Klicks pro Sekunde für den Wert eines Werkzeugs.
const ASSUMED_CLICKS_PER_S: float = 4.0
## Empfehlung: Zeitraum, über den der Einkommenszuwachs gemittelt wird (P8 erzeugt P7, P10
## repliziert sich). Wie im Playthrough-Bot.
const VALUE_HORIZON_S: float = 600.0

var shop: ShopModel
var eco: Economy
var defs: Defs
var state: GameState
## Optional für die Empfehlung (Einkommen über den Horizont); ohne nur der Sofort-Zuwachs.
var sim: Simulation = null
## Angenommene Treffer pro Sekunde und Hieb-Multiplikator für den Wert der Eigenleistung (der
## Bot setzt seine Rate, die Partie den Charakter des Hosts). Nur eine Annahme der Empfehlung,
## kein Spielzustand (R4).
var clicks_per_s: float = ASSUMED_CLICKS_PER_S
var hit_mult: float = 1.0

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
	## Spalte: Stufe des Produzenten der Voraussetzung + 1 bzw. (übrige Pfade) die Stufe, in deren
	## Preisbereich der Knoten liegt (Richtphase, nur Darstellung).
	var tier: int = 0
	## true = auf der Hauptlinie des Pfads, false = Abzweig am Knoten [member parent_id].
	var main: bool = true
	var parent_id: String = ""
	var refs: PackedStringArray = []
	## Art-ID des Anheuer-Knotens ([constant KIND_HIRE]); `refs` bleibt dort leer (keine
	## balance.json-Upgrade-ID).
	var hire: String = ""
	## Großer Knoten (Meilenstein: Produzent, Konzernzentrale).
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
	## Platzhalter-Knoten (in Vorbereitung, nicht kaufbar).
	var placeholder: bool = false
	var effects: Array[ShopModel.EffectLine] = []
	## Produzent: Plätze je Stufe (0 = kein Limit) und Abfindung für eine Einheit
	## (Fabrik-Umbau Paket C, Entlassen).
	var slot_limit: int = 0
	var dismiss_refund: float = 0.0

	## Etwas davon ist schon gekauft (Rang > 0, Produzent im Bestand).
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
	for p: String in [PATH_LOGISTICS, PATH_FORESTRY, PATH_CHARACTER]:
		_collect_chains(p, lanes[p])
	_collect_factory(lanes[PATH_FACTORY], branches)
	for p: String in [PATH_LOGISTICS, PATH_FORESTRY]:
		_collect_hires(p, lanes[p])
	for p: String in PATHS:
		var mains: Array = lanes[p]
		mains.sort_custom(_main_before)
		var prev: String = HQ_ID
		for m: SkillNode in mains:
			m.parent_id = prev
			prev = m.id
			_add(m)
			_add_branches(m.id, branches)


## Hängt die Abzweige von [param anchor] samt ihren Abzweigen (Tiefensuche, Vorgänger zuerst) an.
func _add_branches(anchor: String, branches: Dictionary[String, Array]) -> void:
	var list: Array = branches.get(anchor, [])
	list.sort_custom(_main_before)
	for b: SkillNode in list:
		b.parent_id = anchor
		b.main = false
		_add(b)
		_add_branches(b.id, branches)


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


## Spalte eines Knotens ohne Produzenten-Voraussetzung: die Stufe, deren Grundpreis zuletzt
## unter [param cost] liegt (Richtphase, nur Darstellung). Seit dem Fabrik-Umbau (Paket C) kosten
## die Produzenten ein Zehntel ([constant PRODUCER_COST_SCALE]); die Spalten behalten ihre
## alte Preisphase.
func _tier_of_cost(cost: float) -> int:
	var t: int = 0
	for i: int in defs.producers.size():
		if defs.producers[i].base_cost * PRODUCER_COST_SCALE <= cost:
			t = i + 1
	return t


func _collect_workforce(mains: Array, branches: Dictionary[String, Array]) -> void:
	for p: Defs.ProducerDef in defs.producers:
		var n: SkillNode = _make(p.id, KIND_PRODUCER, PATH_WORKFORCE, _tier_of(p.id), [p.id])
		n.big = true
		n.sort_cost = p.base_cost
		n.icon_ids = [p.id]
		mains.append(n)
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != PATH_WORKFORCE:
			continue
		var anchor: String = u.req_producer if u.req_producer != "" else defs.producers[0].id
		var n: SkillNode = _make(u.id, KIND_UPGRADE, PATH_WORKFORCE, _tier_of(anchor), [u.id])
		n.sort_cost = u.cost
		n.icon_ids = [u.id, "choice"]
		_branch(branches, anchor, n)


## Gehört [param u] in den Rang-Knoten seines Produzenten (`pN_m<k>`)?
static func is_rank_upgrade(u: Defs.UpgradeDef) -> bool:
	var re: RegEx = RegEx.create_from_string(RANK_PATTERN % u.req_producer)
	return re.search(u.id) != null


func _collect_efficiency(mains: Array, branches: Dictionary[String, Array]) -> void:
	var by_cost: Array[Defs.UpgradeDef] = []
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path == PATH_EFFICIENCY:
			by_cost.append(u)
	by_cost.sort_custom(
		func(a: Defs.UpgradeDef, b: Defs.UpgradeDef) -> bool:
			return a.cost < b.cost if a.cost != b.cost else a.id < b.id
	)
	var ranks: Dictionary[String, SkillNode] = {}
	for u: Defs.UpgradeDef in by_cost:
		if not is_rank_upgrade(u):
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
		if is_rank_upgrade(u):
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


## Logistik, Forst, Charakter: Ketten `<name>_<zahl>` mit `req` auf den vorigen Rang werden ein
## Rang-Knoten `<name>`, alles andere ein kleiner Knoten.
func _collect_chains(path: String, mains: Array) -> void:
	var re: RegEx = RegEx.create_from_string(CHAIN_PATTERN)
	var chains: Dictionary[String, SkillNode] = {}
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != path:
			continue
		var m: RegExMatch = re.search(u.id)
		var chain: String = m.get_string(1) if m != null else ""
		var tail: SkillNode = chains.get(chain, null) if chain != "" else null
		if tail != null and tail.refs[tail.refs.size() - 1] == u.req:
			tail.refs.append(u.id)
			continue
		var kind: String = KIND_RANK if chain != "" and u.req == "" else KIND_UPGRADE
		var id: String = chain if kind == KIND_RANK and not has_node(chain) else u.id
		var n: SkillNode = _make(id, kind, path, _tier_of_cost(u.cost), [u.id])
		n.sort_cost = u.cost
		n.icon_ids = [id, "path_" + path]
		if kind == KIND_RANK:
			chains[chain] = n
		mains.append(n)


func _collect_factory(mains: Array, branches: Dictionary[String, Array]) -> void:
	for i: int in range(1, defs.refinements.size()):
		var r: Defs.RefinementDef = defs.refinements[i]
		var n: SkillNode = _make(r.id, KIND_REFINEMENT, PATH_FACTORY, _tier_of_cost(r.cost), [r.id])
		n.sort_cost = r.cost
		n.icon_ids = ["ref_" + r.id, "path_refinement"]
		mains.append(n)
	var re: RegEx = RegEx.create_from_string(FACTORY_CHAIN_PATTERN)
	var chains: Dictionary[String, SkillNode] = {}
	var node_of: Dictionary[String, String] = {}
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.path != PATH_FACTORY:
			continue
		var m: RegExMatch = re.search(u.id)
		var chain: String = m.get_string(1) if m != null else ""
		var tail: SkillNode = chains.get(chain, null) if chain != "" else null
		if tail != null and tail.refs[tail.refs.size() - 1] == u.req:
			tail.refs.append(u.id)
			node_of[u.id] = tail.id
			continue
		var kind: String = KIND_RANK if chain != "" else KIND_UPGRADE
		var id: String = chain if chain != "" and not has_node(chain) else u.id
		var n: SkillNode = _make(id, kind, PATH_FACTORY, _tier_of_cost(u.cost), [u.id])
		n.sort_cost = u.cost
		n.icon_ids = [id, FACTORY_ICON_FALLBACK.get(id, ""), "path_factory"]
		node_of[u.id] = id
		if chain != "":
			chains[chain] = n
		var anchor: String = node_of.get(u.req, u.req)
		_branch(branches, anchor, n)


func _collect_hires(path: String, mains: Array) -> void:
	for k: SkillHire.Kind in SkillHire.kinds(defs, path):
		var n: SkillNode = _make(
			SkillHire.node_id(k.id), KIND_HIRE, path, _tier_of_cost(k.cost), []
		)
		n.hire = k.id
		n.sort_cost = k.cost
		n.icon_ids = [k.id, "path_" + path]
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
		if n.path in PRODUCER_PATHS:
			var f: int = frontier_tier()
			if n.tier == f + 1:
				s.state = State.TEASER
			elif n.tier > f + 1:
				s.state = State.HIDDEN
		else:
			s.state = State.TEASER if _parent_progress(n) else State.HIDDEN
	return s


## Ist der Vorgänger (Hauptlinie: voriger Knoten, Abzweig: sein Knoten) gekauft?
func _parent_progress(n: SkillNode) -> bool:
	var parent: SkillNode = node(n.parent_id)
	if parent == null or parent.kind == KIND_HQ:
		return true
	match parent.kind:
		KIND_REFINEMENT:
			return defs.refinements.find(_refinement(parent.refs[0])) <= state.refinement_level
		KIND_PRODUCER:
			return state.get_bought(parent.refs[0]) > 0
		KIND_HIRE:
			return SkillHire.count(state, _hire_kind(parent)) > 0
	for ref: String in parent.refs:
		if state.has_upgrade(ref):
			return true
	return false


func _refinement(id: String) -> Defs.RefinementDef:
	for r: Defs.RefinementDef in defs.refinements:
		if r.id == id:
			return r
	return null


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
		KIND_REFINEMENT:
			s = _refinement_status(n, fmt)
		KIND_HIRE:
			s = _hire_status(n)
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
	s.slot_limit = r.slot_limit
	s.dismiss_refund = r.dismiss_refund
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
	s.placeholder = next.placeholder
	s.effects = _describe(next.effects, fmt)
	_set_req(s, next.req_producer, next.req_count)
	if eco.is_upgrade_available(state, next.id):
		s.state = State.AFFORDABLE if next.cost <= state.capital else State.AVAILABLE
	else:
		s.state = State.LOCKED
	return s


func _refinement_status(n: SkillNode, fmt: NumberFormat) -> Status:
	var s: Status = Status.new()
	var r: Defs.RefinementDef = _refinement(n.refs[0])
	var idx: int = defs.refinements.find(r)
	s.name_key = r.name_key
	s.desc_key = r.desc_key
	s.effects = [_fx(ShopModel.FX_REFINEMENT_KEY, fmt.money(r.price_per_tree))]
	if idx <= state.refinement_level:
		s.level = 1
		s.state = State.OWNED
		return s
	s.next_id = r.id
	s.cost = r.cost
	if idx == state.refinement_level + 1 and eco.is_refinement_available(state):
		s.state = State.AFFORDABLE if r.cost <= state.capital else State.AVAILABLE
	else:
		s.state = State.LOCKED
	return s


func _hire_kind(n: SkillNode) -> SkillHire.Kind:
	for k: SkillHire.Kind in SkillHire.kinds(defs, n.path):
		if k.id == n.hire:
			return k
	return null


func _hire_status(n: SkillNode) -> Status:
	var s: Status = Status.new()
	var k: SkillHire.Kind = _hire_kind(n)
	s.max_level = k.max_count
	s.level = SkillHire.count(state, k)
	s.next_id = n.id
	s.name_key = SkillHire.name_key(k.id)
	s.desc_key = SkillHire.desc_key(k.id)
	s.amount = SkillHire.amount(state, k, shop.buy_mode)
	s.cost = SkillHire.price(state, k, s.amount)
	if s.amount == 0:
		s.state = State.OWNED
		s.cost = 0.0
	elif not SkillHire.unlocked(defs, state, k):
		s.state = State.LOCKED
		if k.req != "":
			s.req_key = SkillHire.name_key(k.req)
			s.req_count = 1
			s.req_have = SkillHire.count(state, _hire_kind(node(SkillHire.node_id(k.req))))
		else:
			var gate: Defs.UpgradeDef = defs.get_upgrade(SkillHire.gate_node(k.path))
			if gate != null:
				s.req_key = gate.name_key
				s.req_count = 1
	elif s.cost <= state.capital:
		s.state = State.AFFORDABLE
	else:
		s.state = State.AVAILABLE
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
			KIND_REFINEMENT:
				var i: int = defs.refinements.find(_refinement(n.refs[0]))
				total += 1 if i >= 1 and i <= state.refinement_level else 0
			KIND_HIRE:
				total += SkillHire.count(state, _hire_kind(n))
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
			var next: String = _next_ref(n)
			if next != "" and shop.buy_upgrade_row(ShopModel.KIND_UPGRADE, next):
				tag = ShopModel.KIND_UPGRADE + ":" + next
		KIND_REFINEMENT:
			if shop.buy_upgrade_row(ShopModel.KIND_REFINEMENT, n.refs[0]):
				tag = ShopModel.KIND_REFINEMENT + ":" + n.refs[0]
		KIND_HIRE:
			var k: SkillHire.Kind = _hire_kind(n)
			var amount: int = SkillHire.amount(state, k, mode if mode != 0 else shop.buy_mode)
			if SkillHire.buy(defs, state, k, amount):
				p.count = amount
				tag = KIND_HIRE + ":" + k.id
	return tag


func _next_ref(n: SkillNode) -> String:
	for ref: String in n.refs:
		if not state.has_upgrade(ref):
			return ref
	return ""


# --- Empfehlung (Taste Q) ----------------------------------------------------------------


## Empfohlener Knoten ("" = keiner): der verfügbare Knoten mit dem besten Verhältnis
## Einkommenszuwachs / Preis (bei Gleichstand der günstigere, dann die Baum-Reihenfolge). Ohne
## messbaren Zuwachs (Lobby, Charakter) der günstigste verfügbare Knoten. Deterministisch.
func recommended(fmt: NumberFormat) -> String:
	if not shop.is_open():
		return ""
	var st: Dictionary[String, Status] = statuses(fmt, false)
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
		# Anheuern: kein messbarer Einkommenszuwachs, nie empfohlen.
		if n.kind == KIND_HIRE:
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
## [method income_value]); 0 ohne messbaren Zuwachs oder bei unbekannter ID.
func income_gain(id: String) -> float:
	var n: SkillNode = node(id)
	return _gain(n, _value()) if n != null else 0.0


## Einkommen je Sekunde ohne Ereignis-Faktoren (über den Horizont gemittelt, falls eine
## Simulation vorliegt) plus [member clicks_per_s] Treffer mit [member hit_mult].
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
	v += clicks_per_s * eco.click_income(state, m, hit_mult)
	state.inspector_bonus_s = bonus
	state.resistance_kind = kind
	return v


## Einkommenszuwachs eines Platz-Upgrades (Fabrik-Umbau Paket C): [param slots] Einheiten mehr
## auf der besten vollen Stufe; ohne volle Stufe 0 (Zustand kurz geändert, dann zurückgesetzt).
func _slots_gain(slots: int, base: float) -> float:
	var best: float = 0.0
	for p: Defs.ProducerDef in defs.producers:
		if not eco.is_producer_unlocked(state, p.id) or ProducerSlots.left(defs, state, p.id) > 0:
			continue
		var have: int = state.get_bought(p.id)
		state.bought[p.id] = have + slots
		best = maxf(best, _value() - base)
		state.bought[p.id] = have
	return best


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
			var ref: String = _next_ref(n)
			var slots: int = ProducerSlots.slots_added(defs.get_upgrade(ref)) if ref != "" else 0
			if slots > 0:
				gain = _slots_gain(slots, base)
			elif ref != "":
				state.upgrades[ref] = true
				gain = _value() - base
				state.upgrades.erase(ref)
		KIND_REFINEMENT:
			# Werk (M5.7): Der Zuwachs rechnet mit dem Werk der neuen Stufe (Musterwerk), sonst
			# zeigte eine Veredelung ohne Fremdvergabe gar keinen Nutzen.
			state.refinement_level += 1
			var k: int = clampi(state.refinement_level, 0, state.factory.u.size() - 1)
			var u_before: float = state.factory.u[k]
			if Factory.enabled(defs):
				state.factory.u[k] = 1.0
			gain = _value() - base
			state.factory.u[k] = u_before
			state.refinement_level -= 1
	return maxf(gain, 0.0)
