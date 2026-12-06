class_name DefsDomino
extends RefCounted
## Parsen und Prüfen von `felling.domino` (Domino-Fällen, Entscheidung 2026-12-06) für [Defs].
## Reine Logik ohne Nodes. Die Chancen je Stufe stehen als Effekt `domino_chance` in den
## Shop-Artikeln `domino_1` bis `domino_3` (Zuschläge addieren sich); hier nur die Geometrie.

const KEYS: PackedStringArray = [
	"reach_m", "cone_deg", "max_depth", "max_trees", "follow_mult", "offset_deg"
]
## Härteste Obergrenzen (Schutz vor absurden Werten in den Daten).
const MAX_REACH_M: float = 40.0
const MAX_TREES_LIMIT: int = 64


class DominoDef:
	extends RefCounted
	var enabled: bool = false
	## Reichweite (m) eines Glieds: Nachbarn weiter weg werden nicht mitgerissen.
	var reach_m: float = 8.0
	## Öffnungswinkel des Kegels in Fallrichtung (Grad, gesamt).
	var cone_deg: float = 60.0
	## Längste Kette (Glieder hinter dem Zielbaum).
	var max_depth: int = 3
	## Höchstzahl mitgerissener Bäume je Fällen.
	var max_trees: int = 8
	## Faktor auf die Chance je weiterem Glied (1 = unverändert).
	var follow_mult: float = 0.8
	## Versatz der Fallrichtung der Mitgefallenen in der Darstellung (Grad, +/-).
	var offset_deg: float = 12.0


static func parse(d: Defs, e: Dictionary, out: DominoDef) -> void:
	var p: String = "felling.domino"
	d._check_keys(e, KEYS, p)
	out.enabled = true
	out.reach_m = d._opt_num(e, "reach_m", p, out.reach_m)
	out.cone_deg = d._opt_num(e, "cone_deg", p, out.cone_deg)
	out.max_depth = d._opt_int(e, "max_depth", p, out.max_depth)
	out.max_trees = d._opt_int(e, "max_trees", p, out.max_trees)
	out.follow_mult = d._opt_num(e, "follow_mult", p, out.follow_mult)
	out.offset_deg = d._opt_num(e, "offset_deg", p, out.offset_deg)


static func validate(d: Defs, o: DominoDef) -> void:
	if not o.enabled:
		return
	var p: String = "felling.domino"
	d._in_range(o.reach_m, ForestCells.SPACING, MAX_REACH_M, p + ".reach_m")
	d._in_range(o.cone_deg, 10.0, 180.0, p + ".cone_deg")
	d._in_range(float(o.max_depth), 1.0, 16.0, p + ".max_depth")
	d._in_range(float(o.max_trees), 1.0, float(MAX_TREES_LIMIT), p + ".max_trees")
	d._in_range(o.follow_mult, 0.1, 1.0, p + ".follow_mult")
	d._in_range(o.offset_deg, 0.0, 45.0, p + ".offset_deg")
