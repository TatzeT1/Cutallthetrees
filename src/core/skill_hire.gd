class_name SkillHire
extends RefCounted
## Anheuern (M5.8 B2, `docs/FORTSCHRITT.md` 6.2, 7.4): Abholer (Pfad Logistik, Zähler
## `progress.piles.crews`) und Forst-Personal (Pfad Forst, Zähler `progress.plantation.staff`) als
## zählbare Knoten des [SkillTree]. Preis wie bei Produzenten `cost · growth^n`
## ([method Economy.cost_of_n]); gesperrt, bis der Vorgänger (`req`) einmal angeheuert ist bzw.
## (erste Art einer Reihe, `req` leer) ihr Freischalt-Knoten gekauft ist. Reine Logik ohne Nodes.

const KEY_FMT: String = "HIRE_%s_%s"
## Knoten-ID: Präfix + Art-ID.
const ID_PREFIX: String = "crew_"
## Upgrade-Knoten, der das Anheuern im Pfad Logistik freischaltet (Effekt `hauler_access`); allein
## bringt er nichts, erst gekaufte Träger holen Stämme.
const HAULER_NODE: String = "log_pickup"
## Upgrade-Knoten, der das Anheuern im Pfad Forst freischaltet (Effekt `gardener_access`).
const GARDENER_NODE: String = "hire_gardener"


## Eine anheuerbare Art, vereinheitlicht für beide Pfade.
class Kind:
	extends RefCounted
	var id: String = ""
	var path: String = ""
	var cost: float = 0.0
	var growth: float = 1.0
	var max_count: int = 0
	var req: String = ""


## Alle Arten des Pfads [param path] in Reihenfolge der balance.json (leer für andere Pfade).
static func kinds(defs: Defs, path: String) -> Array[Kind]:
	var out: Array[Kind] = []
	if path == SkillTree.PATH_LOGISTICS and defs.progress.haulers.enabled:
		for k: DefsProgress.HaulerKind in defs.progress.haulers.kinds:
			out.append(_make(k.id, path, k.cost, k.growth, k.max_count, k.req))
	elif path == SkillTree.PATH_FORESTRY and defs.progress.forestry.enabled:
		for k: DefsProgress.ForestryKind in defs.progress.forestry.kinds:
			out.append(_make(k.id, path, k.cost, k.growth, k.max_count, k.req))
	return out


static func _make(
	id: String, path: String, cost: float, growth: float, max_count: int, req: String
) -> Kind:
	var k: Kind = Kind.new()
	k.id = id
	k.path = path
	k.cost = cost
	k.growth = growth
	k.max_count = max_count
	k.req = req
	return k


static func node_id(kind_id: String) -> String:
	return ID_PREFIX + kind_id


static func name_key(kind_id: String) -> String:
	return KEY_FMT % [kind_id.to_upper(), "NAME"]


static func desc_key(kind_id: String) -> String:
	return KEY_FMT % [kind_id.to_upper(), "DESC"]


## Zähler-Dictionary des Pfads im Spielstand.
static func counts(state: GameState, path: String) -> Dictionary:
	if path == SkillTree.PATH_LOGISTICS:
		return state.progress.piles.crews
	return state.progress.plantation.staff


## Angeheuerte Stück der Art [param k].
static func count(state: GameState, k: Kind) -> int:
	return counts(state, k.path).get(k.id, 0) as int


## Freigeschaltet: Vorgänger einmal angeheuert; erste Art der Logistik (Träger) nach dem Knoten
## [constant HAULER_NODE] („Träger anheuern“), erste Art des Forsts (Gärtner, Erntetrupp) nach dem
## Knoten [constant GARDENER_NODE].
static func unlocked(_defs: Defs, state: GameState, k: Kind) -> bool:
	if k.req != "":
		return (counts(state, k.path).get(k.req, 0) as int) >= 1
	if k.path == SkillTree.PATH_FORESTRY:
		return state.has_upgrade(GARDENER_NODE)
	return state.has_upgrade(HAULER_NODE)


## Freischalt-Knoten des Pfads der ersten Art ("" für andere Pfade).
static func gate_node(path: String) -> String:
	if path == SkillTree.PATH_LOGISTICS:
		return HAULER_NODE
	if path == SkillTree.PATH_FORESTRY:
		return GARDENER_NODE
	return ""


## Stückzahl des Kaufmodus ([param mode] = 1, 10 oder [constant Economy.BUY_MAX]): höchstens bis
## [member Kind.max_count]; bei BUY_MAX so viele, wie das Kapital zahlt (mindestens 1 für die
## Preisanzeige, solange noch Platz ist; 0 bei erreichtem Höchstwert).
static func amount(state: GameState, k: Kind, mode: int) -> int:
	var room: int = maxi(k.max_count - count(state, k), 0)
	if room == 0:
		return 0
	if mode == Economy.BUY_MAX:
		var n: int = Economy.max_affordable(k.cost, k.growth, count(state, k), state.capital, room)
		return maxi(n, 1)
	return mini(maxi(mode, 1), room)


## Preis für [param n] weitere Stück.
static func price(state: GameState, k: Kind, n: int) -> float:
	return Economy.cost_of_n(k.cost, k.growth, count(state, k), n)


## Kauft [param n] Stück; false, wenn gesperrt, zu viele oder zu teuer.
static func buy(defs: Defs, state: GameState, k: Kind, n: int) -> bool:
	if n <= 0 or not unlocked(defs, state, k) or count(state, k) + n > k.max_count:
		return false
	var total: float = price(state, k, n)
	if not (total <= state.capital):
		return false
	state.capital -= total
	counts(state, k.path)[k.id] = count(state, k) + n
	return true
