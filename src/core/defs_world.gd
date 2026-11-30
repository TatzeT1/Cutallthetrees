class_name DefsWorld
extends RefCounted
## Parsen und Prüfen des Abschnitts "world" von balance.json (kompakte Welt, M5.5b Teil 3,
## Konzept `docs/FREIE_WELT.md` 0d) für [Defs]. Ausgelagert wie [DefsVehicles] (gdlint:
## höchstens 1.000 Zeilen je Datei). Reine Logik ohne Nodes.
##
## Fehlt der Abschnitt (kleine Test-Daten), gelten die Standardwerte von [WorldDef] mit einer
## einzigen Baumklasse.

const KEYS: PackedStringArray = [
	"concession_trees",
	"rotations",
	"regrow_delay",
	"regrow_growth",
	"chop_min_growth",
	"regrow_keep_trees",
	"plantation_class",
	"expansion_trees",
	"log_yard_piles",
	"tree_classes",
]
const CLASS_KEYS: PackedStringArray = ["id", "name_key", "volume_m3", "share", "price_factor"]


## Eine Baumklasse (Konzept 0d.3): Holzwert in Festmetern, Häufigkeit, Preisaufschlag.
class TreeClassDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	## Holzwert (Festmeter, m³) eines ausgewachsenen Baums dieser Klasse.
	var volume_m3: float = 1.0
	## Anteil an allen Bäumen des Konzessionsgebiets (relativ, wird normiert).
	var share: float = 1.0
	## Aufschlag auf den Erlös beim Fällen (Edelholz > 1).
	var price_factor: float = 1.0


## Der Abschnitt "world".
class WorldDef:
	extends RefCounted
	## Bäume im Konzessionsgebiet (eine Rodung; bestimmt seine Fläche bei realer Dichte).
	var concession_trees: float = 280000.0
	## Rodungen bis zum Spielende (Erstrodung plus Folgerotationen auf Nachwuchs).
	var rotations: int = 3
	## Nachwuchs beginnt, wenn die Front so viel (Anteil einer Rodung) weiter ist.
	var regrow_delay: float = 0.3
	## So lange (Anteil einer Rodung) wächst der Nachwuchs bis zur vollen Größe.
	var regrow_growth: float = 0.25
	## Ab diesem Wuchs (0..1) ist Nachwuchs hiebsreif (fällbar).
	var chop_min_growth: float = 0.35
	## Bäume um das Basislager (kleinste Ränge), die nie nachwachsen (Betriebsgelände).
	var regrow_keep_trees: float = 0.0
	## Klasse des Nachwuchses (Plantage).
	var plantation_class: String = ""
	## Vorbereitet (Konzept 0d.5): Bäume je Konzessions-Erweiterung; 0 = keine Erweiterung.
	var expansion_trees: float = 0.0
	## Holzlager am Basislager: Stapel 1, 2, 3 erscheinen bei diesen Anteilen des Weltfortschritts
	## (gefällt in der Welt / alle Rotationen, 0..1, aufsteigend).
	var log_yard_piles: PackedFloat64Array = [0.02, 0.2, 0.6]
	var tree_classes: Array[TreeClassDef] = []

	## Index der Klasse [param id] oder −1.
	func class_index(id: String) -> int:
		for i: int in tree_classes.size():
			if tree_classes[i].id == id:
				return i
		return -1


## Standard ohne Abschnitt: eine Klasse mit 1 fm.
static func default_world() -> WorldDef:
	var w: WorldDef = WorldDef.new()
	var c: TreeClassDef = TreeClassDef.new()
	c.id = "tree"
	w.tree_classes.append(c)
	w.plantation_class = "tree"
	return w


## Liest den optionalen Abschnitt "world" in [param data].
static func parse(d: Defs, data: Dictionary) -> void:
	d.world = default_world()
	if not data.has("world"):
		return
	var e: Dictionary = d._req_dict(data, "world", "")
	var p: String = "world"
	d._check_keys(e, KEYS, p)
	var w: WorldDef = WorldDef.new()
	w.concession_trees = d._req_num(e, "concession_trees", p)
	w.rotations = d._req_int(e, "rotations", p)
	w.regrow_delay = d._req_num(e, "regrow_delay", p)
	w.regrow_growth = d._req_num(e, "regrow_growth", p)
	w.chop_min_growth = d._opt_num(e, "chop_min_growth", p, w.chop_min_growth)
	w.regrow_keep_trees = d._opt_num(e, "regrow_keep_trees", p, 0.0)
	w.plantation_class = d._req_str(e, "plantation_class", p)
	w.expansion_trees = d._opt_num(e, "expansion_trees", p, 0.0)
	if e.has("log_yard_piles"):
		w.log_yard_piles = PackedFloat64Array()
		if typeof(e["log_yard_piles"]) != TYPE_ARRAY:
			d._err(p + ".log_yard_piles", "muss eine Liste von Zahlen sein")
		else:
			var lp: Array = e["log_yard_piles"]
			for i: int in lp.size():
				w.log_yard_piles.append(d._as_num(lp[i], "%s.log_yard_piles[%d]" % [p, i]))
	for c: Dictionary in d._req_list(e, "tree_classes", p):
		var cp: String = "%s.tree_classes[%d]" % [p, w.tree_classes.size()]
		d._check_keys(c, CLASS_KEYS, cp)
		var tc: TreeClassDef = TreeClassDef.new()
		tc.id = d._req_id(c, cp)
		tc.name_key = d._req_key(c, "name_key", cp)
		tc.volume_m3 = d._req_num(c, "volume_m3", cp)
		tc.share = d._req_num(c, "share", cp)
		tc.price_factor = d._opt_num(c, "price_factor", cp, 1.0)
		w.tree_classes.append(tc)
	d.world = w


## Wertebereiche und Querverweise.
static func validate(d: Defs) -> void:
	var w: WorldDef = d.world
	var p: String = "world"
	d._in_range(w.concession_trees, 1000.0, 5.0e6, p + ".concession_trees")
	d._in_range(float(w.rotations), 1.0, 10.0, p + ".rotations")
	d._in_range(w.regrow_delay, 0.01, 0.9, p + ".regrow_delay")
	d._in_range(w.regrow_growth, 0.01, 0.9, p + ".regrow_growth")
	d._in_range(w.chop_min_growth, 0.0, 1.0, p + ".chop_min_growth")
	d._at_least(w.expansion_trees, 0.0, p + ".expansion_trees")
	for i: int in w.log_yard_piles.size():
		var lp: String = "%s.log_yard_piles[%d]" % [p, i]
		d._in_range(w.log_yard_piles[i], 0.0, 1.0, lp)
		if i > 0 and w.log_yard_piles[i] < w.log_yard_piles[i - 1]:
			d._err(lp, "Schwellen müssen aufsteigen")
	d._in_range(w.regrow_keep_trees, 0.0, w.concession_trees * 0.5, p + ".regrow_keep_trees")
	if w.regrow_delay + w.regrow_growth >= 1.0:
		d._err(p + ".regrow_delay", "Verzögerung plus Wuchs muss unter einer Rodung bleiben")
	if w.tree_classes.is_empty():
		d._err(p + ".tree_classes", "mindestens eine Baumklasse nötig")
	var ids: Dictionary[String, String] = {}
	for i: int in w.tree_classes.size():
		var c: TreeClassDef = w.tree_classes[i]
		var cp: String = "%s.tree_classes[%d]" % [p, i]
		d._unique(c.id, cp, ids)
		d._positive(c.volume_m3, cp + ".volume_m3")
		d._positive(c.share, cp + ".share")
		d._in_range(c.price_factor, 1.0, 5.0, cp + ".price_factor")
	if w.class_index(w.plantation_class) < 0:
		d._err(p + ".plantation_class", "unbekannte Klasse '%s'" % w.plantation_class)
