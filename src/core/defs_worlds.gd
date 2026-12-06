class_name DefsWorlds
extends RefCounted
## Welt-Definitionen (Paket B2, `docs/PLAN_BASIS.md` 4.5): Abschnitt `worlds[]` von balance.json.
## Jede Welt ist Daten: Konzessionsgebiet und Baumklassen ([DefsWorld.WorldDef]), Preisfaktor,
## Ziel, Seed, Gelände-Ordner, Szene, Aussehen, Freischaltung und Reset-Schwelle. Eine zweite Welt
## ist später „nur“ ein weiterer Eintrag plus Gelände und Assets. Heute ist nur der Amazonas aktiv;
## Winter und Regenwald stehen als gesperrte Einträge ohne Szene da (Anzeige „demnächst“).
## Reine Logik ohne Nodes.
##
## Fehlt der Abschnitt (kleine Test-Daten), gilt eine einzige Welt `amazon` aus dem älteren
## Abschnitt `world` bzw. den Standardwerten ([method legacy]).

const KEYS: PackedStringArray = [
	"id",
	"name_key",
	"scene",
	"terrain",
	"seed",
	"active",
	"price_mult",
	"target_trees",
	"stat_a",
	"look",
	"unlock",
	"reset_min_share",
]
const UNLOCK_KEYS: PackedStringArray = ["price", "requires"]
## ID der Standard-Welt (heutige Karte).
const DEFAULT_ID: String = "amazon"
const MAX_WORLDS: int = 16


## Eine Welt. Alle Parameter, die der Code einer Welt braucht, stehen hier ([member def] enthält
## Konzessionsgebiet und Baumklassen).
class WorldEntry:
	extends RefCounted
	var id: String = DEFAULT_ID
	var name_key: String = ""
	## Szene der Welt ("" = gesperrt, nur Kartentisch-Anzeige).
	var scene: String = ""
	## Ordner der Gelände-Assets.
	var terrain: String = ""
	var seed_value: int = ForestState.DEFAULT_SEED
	## true: spielbar (Szene vorhanden); false: gesperrter Eintrag.
	var active: bool = true
	## Faktor auf den Erlös je Baum in dieser Welt (bessere Wälder zahlen mehr).
	var price_mult: float = 1.0
	## Ziel des Zählers dieser Welt in Statistik-Bäumen (0 = [member Defs.target_trees]).
	var target_trees: float = 0.0
	## Knick A der Statistik-Umrechnung (0 = aus dem Ziel gelöst, [Concession]).
	var stat_a: float = 0.0
	## Schlüssel für Himmel, Palette und Nebel.
	var look: String = ""
	## Freischalt-Preis ($) und Voraussetzung (Welt-ID, deren Reset vorher nötig war; "" = keine).
	var unlock_price: float = 0.0
	var unlock_requires: String = ""
	## Ab diesem Anteil gerodeter Bäume ist ein Welt-Reset („Neue Konzession“) möglich.
	var reset_min_share: float = 0.5
	var def: DefsWorld.WorldDef = DefsWorld.default_world()
	## true: aus dem älteren Abschnitt `world` bzw. den Standardwerten gebaut.
	var legacy: bool = false

	## Ziel des Zählers (Statistik-Bäume) bei den Spieldaten [param d].
	func target(d: Defs) -> float:
		return target_trees if target_trees > 0.0 else d.target_trees

	## Konzession dieser Welt (Statistik, Rotationen, Baumklassen).
	func concession(d: Defs, expansions: int = 0) -> Concession:
		var c: Concession = Concession.new(def, target(d), -1.0, expansions)
		if stat_a > 0.0:
			c.knee = stat_a
		return c


## Standard ohne Abschnitt `worlds`: eine Welt `amazon` aus [param w] (älterer Abschnitt `world`).
static func legacy(w: DefsWorld.WorldDef) -> Array[WorldEntry]:
	var e: WorldEntry = WorldEntry.new()
	e.def = w
	e.legacy = true
	e.scene = "res://scenes/main.tscn"
	var out: Array[WorldEntry] = [e]
	return out


## Liest den Abschnitt `worlds` in [param data] (die erste aktive Welt wird [member Defs.world]).
static func parse(d: Defs, data: Dictionary) -> void:
	var out: Array[WorldEntry] = []
	for e: Dictionary in d._req_list(data, "worlds", ""):
		var p: String = "worlds[%d]" % out.size()
		var w: WorldEntry = WorldEntry.new()
		w.id = d._req_id(e, p)
		w.def = DefsWorld.parse_def(d, e, p, KEYS)
		w.name_key = d._req_key(e, "name_key", p)
		w.scene = d._opt_str(e, "scene", p, "")
		w.terrain = d._opt_str(e, "terrain", p, "")
		w.seed_value = d._opt_int(e, "seed", p, ForestState.DEFAULT_SEED)
		w.active = d._opt_bool(e, "active", p, false)
		w.price_mult = d._opt_num(e, "price_mult", p, 1.0)
		w.target_trees = d._opt_num(e, "target_trees", p, 0.0)
		w.stat_a = d._opt_num(e, "stat_a", p, 0.0)
		w.look = d._opt_str(e, "look", p, "")
		w.reset_min_share = d._opt_num(e, "reset_min_share", p, 0.5)
		if e.has("unlock"):
			var u: Dictionary = d._req_dict(e, "unlock", p)
			d._check_keys(u, UNLOCK_KEYS, p + ".unlock")
			w.unlock_price = d._opt_num(u, "price", p + ".unlock", 0.0)
			w.unlock_requires = d._opt_str(u, "requires", p + ".unlock", "")
		out.append(w)
	d.worlds = out
	for w: WorldEntry in out:
		if w.active:
			d.world = w.def
			break


## Wertebereiche und Querverweise.
static func validate(d: Defs) -> void:
	var ids: Dictionary[String, String] = {}
	var actives: int = 0
	if d.worlds.is_empty() or d.worlds.size() > MAX_WORLDS:
		d._err("worlds", "1 bis %d Welten nötig" % MAX_WORLDS)
	for i: int in d.worlds.size():
		var w: WorldEntry = d.worlds[i]
		var p: String = "worlds[%d]" % i
		d._unique(w.id, p, ids)
		DefsWorld.validate_def(d, w.def, p)
		d._in_range(w.price_mult, 0.1, 100.0, p + ".price_mult")
		d._at_least(w.target_trees, 0.0, p + ".target_trees")
		d._at_least(w.stat_a, 0.0, p + ".stat_a")
		d._in_range(w.reset_min_share, 0.05, 1.0, p + ".reset_min_share")
		d._at_least(w.unlock_price, 0.0, p + ".unlock.price")
		if w.look == "":
			d._err(p + ".look", "Aussehen-Schlüssel fehlt")
		if w.active:
			actives += 1
			if w.scene == "" or w.terrain == "":
				d._err(p, "eine aktive Welt braucht scene und terrain")
		elif w.scene != "":
			d._err(p + ".scene", "ein gesperrter Eintrag hat keine Szene")
	if d.worlds.size() > 0 and not d.worlds[0].active:
		d._err("worlds[0]", "die erste Welt ist die Standard-Welt und muss aktiv sein")
	if actives == 0:
		d._err("worlds", "mindestens eine aktive Welt nötig")
	for i: int in d.worlds.size():
		var req: String = d.worlds[i].unlock_requires
		if req != "" and (not ids.has(req) or req == d.worlds[i].id):
			d._err("worlds[%d].unlock.requires" % i, "unbekannte oder eigene Welt '%s'" % req)
