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
	"expansion_trees",
	"border_margin_m",
	"border_expansion_m",
	"border_soft_m",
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
	## Vorbereitet (Konzept 0d.5): Bäume je Konzessions-Erweiterung; 0 = keine Erweiterung.
	var expansion_trees: float = 0.0
	## Weltgrenze ([WorldBorder]): Rand (m) hinter dem Konzessionsumriss, Zuwachs (m) je
	## Konzessions-Erweiterung und Breite (m) der weichen Zone vor der Grenze.
	var border_margin_m: float = 200.0
	var border_expansion_m: float = 250.0
	var border_soft_m: float = 30.0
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
	return w


## Liest die Welt-Definitionen aus [param data]: der Abschnitt "worlds" ([DefsWorlds], Paket B2)
## oder, ohne ihn, der ältere Abschnitt "world" (kleine Test-Daten); beides zugleich ist ein
## Fehler. [member Defs.world] bleibt der Zugriff auf die Standard-Welt (die erste aktive).
static func parse(d: Defs, data: Dictionary) -> void:
	d.world = default_world()
	d.worlds = DefsWorlds.legacy(d.world)
	if data.has("worlds"):
		if data.has("world"):
			d._err("world", "neben 'worlds' nicht erlaubt (die Welt steht dort)")
		DefsWorlds.parse(d, data)
		return
	if not data.has("world"):
		return
	var e: Dictionary = d._req_dict(data, "world", "")
	d.world = parse_def(d, e, "world")
	d.worlds = DefsWorlds.legacy(d.world)


## Liest eine Welt (Konzessionsgebiet und Baumklassen) aus [param e]; [param p] ist der Pfad.
## [param extra] = weitere erlaubte Felder (die Felder der Welt-Definition).
static func parse_def(d: Defs, e: Dictionary, p: String, extra: PackedStringArray = []) -> WorldDef:
	var keys: PackedStringArray = KEYS.duplicate()
	keys.append_array(extra)
	d._check_keys(e, keys, p)
	var w: WorldDef = WorldDef.new()
	w.concession_trees = d._req_num(e, "concession_trees", p)
	w.expansion_trees = d._opt_num(e, "expansion_trees", p, 0.0)
	w.border_margin_m = d._opt_num(e, "border_margin_m", p, 200.0)
	w.border_expansion_m = d._opt_num(e, "border_expansion_m", p, 250.0)
	w.border_soft_m = d._opt_num(e, "border_soft_m", p, 30.0)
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
	return w


## Wertebereiche und Querverweise.
static func validate(d: Defs) -> void:
	if d.worlds.size() == 1 and d.worlds[0].legacy:
		validate_def(d, d.world, "world")
	else:
		DefsWorlds.validate(d)


## Prüft eine einzelne Welt unter dem Pfad [param p].
static func validate_def(d: Defs, w: WorldDef, p: String) -> void:
	d._in_range(w.concession_trees, 1000.0, 5.0e6, p + ".concession_trees")
	d._at_least(w.expansion_trees, 0.0, p + ".expansion_trees")
	d._in_range(w.border_margin_m, 50.0, 1000.0, p + ".border_margin_m")
	d._in_range(w.border_expansion_m, 0.0, 2000.0, p + ".border_expansion_m")
	d._in_range(w.border_soft_m, 5.0, 200.0, p + ".border_soft_m")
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
