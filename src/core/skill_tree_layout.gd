class_name SkillTreeLayout
extends RefCounted
## Pfad-Auto-Layout der Wachstumsstrategie (M5.5 Teil 5, Konzept 7.2). Reine Logik ohne
## Nodes, kein handgepflegtes Koordinaten-JSON: Neue Upgrades bekommen von selbst einen Platz.
##
## Bild (Konzept 7.1, „bzw. als vier Spuren – Auto-Layout entscheidet nach Bildformat“): Für
## Querformat liegt die Konzernzentrale links (im Hintergrundbild der Dschungel), die vier
## Pfade laufen als farbige Spuren nach rechts (zur Rodung). Gleiche Stufe = gleiche Spalte in
## allen Spuren, so liest man den Fortschritt je Pfad direkt ab. Abzweige (Sonderknoten,
## Fahrzeug-Werkzeuge, Weichen) hängen an ihrem Knoten: in der obersten Spur senkrecht nach
## außen (oben), mehrere nebeneinander; in den übrigen Spuren schräg in die Lücke rechts des
## Knotens (der erste nach unten, der zweite nach oben, weitere tiefer) – so bleiben Rang-
## Pillen und Preis-Fähnchen unter den Knoten frei. Im Hochformat (Seitenverhältnis < 1) werden
## x und y getauscht.
##
## Einheiten sind „Baum-Pixel“ bei Zoom 1; die Ansicht skaliert und verschiebt.

## Radius großer und kleiner Knoten.
const BIG_RADIUS: float = 46.0
const SMALL_RADIUS: float = 32.0
const HQ_RADIUS: float = 64.0
## Abstand zweier Hauptknoten in einer Spur und der Spuren untereinander.
const COLUMN_STEP: float = 178.0
const LANE_STEP: float = 222.0
## Pfad-Schilder links der Konzernzentrale.
const SIGN_X: float = -230.0
## Erste Spalte rechts der Konzernzentrale.
const FIRST_COLUMN_X: float = 250.0
## Abzweige: Abstand senkrecht zur Spur und nebeneinander.
const BRANCH_OFFSET: float = 112.0
const BRANCH_SPREAD: float = 92.0
## Abzweige nach unten liegen schräg in der Lücke rechts ihres Knotens (dort stehen keine
## Rang-Pillen und Preis-Fähnchen), mehrere untereinander.
const BRANCH_DIAG: float = 84.0
## Leichtes Schlängeln der Spur (Spielbrett-Weg), Amplitude in Baum-Pixeln.
const WOBBLE: float = 14.0
## Mindestabstand zweier Knotenränder (Test).
const MIN_GAP: float = 12.0
## Pfad Fabrik (34 Knoten, Abzweige von Abzweigen): Zeilenabstand, Spaltenabstand in einer Zeile
## und Platz zwischen den Zeilen und dem Rand der Spur.
const ROW_STEP: float = 120.0
const ROW_DX: float = 100.0
const LANE_PAD: float = 70.0

## Knoten-ID -> Mittelpunkt.
var positions: Dictionary[String, Vector2] = {}
## Knoten-ID -> Radius.
var radii: Dictionary[String, float] = {}
## Pfad -> y der Spur (bzw. x im Hochformat) und Startpunkt des Schilds.
var lane_y: Dictionary[String, float] = {}
var sign_positions: Dictionary[String, Vector2] = {}
## Spalten-x je Stufe (Mitte der Stufe) für „Ansicht auf die aktuelle Stufe“.
var tier_x: Dictionary[int, float] = {}
## Umriss aller Knoten (für die Grenzen beim Verschieben).
var bounds: Rect2 = Rect2()
var portrait: bool = false


## Ordnet alle Knoten von [param tree] an. [param aspect] = Breite / Höhe der Ansicht.
static func compute(tree: SkillTree, aspect: float = 16.0 / 9.0) -> SkillTreeLayout:
	var l: SkillTreeLayout = SkillTreeLayout.new()
	l.portrait = aspect < 1.0
	l._place(tree)
	return l


func _place(tree: SkillTree) -> void:
	var lanes: int = SkillTree.PATHS.size()
	# Spaltenbreite je Stufe = größte Zahl an Hauptknoten einer Spur in dieser Stufe.
	var per_tier: Dictionary[int, int] = {}
	var max_tier: int = 0
	var count: Dictionary[String, int] = {}
	for n: SkillTree.SkillNode in tree.nodes():
		if n.kind == SkillTree.KIND_HQ or not n.main:
			continue
		var key: String = "%s|%d" % [n.path, n.tier]
		count[key] = (count.get(key, 0) as int) + 1
		per_tier[n.tier] = maxi(per_tier.get(n.tier, 0) as int, count[key])
		max_tier = maxi(max_tier, n.tier)
	var tier_start: Dictionary[int, float] = {}
	var x: float = FIRST_COLUMN_X
	for t: int in max_tier + 1:
		var w: int = per_tier.get(t, 0) as int
		tier_start[t] = x
		if w > 0:
			tier_x[t] = x + (w - 1) * COLUMN_STEP * 0.5
			x += w * COLUMN_STEP
		else:
			tier_x[t] = x - COLUMN_STEP * 0.5
	# Spuren: Abstand nach dem Platz, den die Abzweige des Pfads Fabrik brauchen.
	var main_x: Dictionary[String, float] = {}
	var main_slot: Dictionary[String, int] = {}
	for n: SkillTree.SkillNode in tree.nodes():
		if n.kind == SkillTree.KIND_HQ or not n.main:
			continue
		var mk: String = "%s|%d" % [n.path, n.tier]
		var mi: int = main_slot.get(mk, 0) as int
		main_slot[mk] = mi + 1
		main_x[n.id] = tier_start[n.tier] + mi * COLUMN_STEP
	var rows: Dictionary[String, Vector2] = _factory_rows(tree, main_x)
	var up: Dictionary[String, float] = {}
	var down: Dictionary[String, float] = {}
	for path: String in SkillTree.PATHS:
		up[path] = LANE_STEP * 0.5
		down[path] = LANE_STEP * 0.5
	for id: String in rows:
		var r: float = rows[id].y
		var fp: String = SkillTree.PATH_FACTORY
		if r < 0.0:
			up[fp] = maxf(up[fp], -r * ROW_STEP + LANE_PAD)
		else:
			down[fp] = maxf(down[fp], r * ROW_STEP + LANE_PAD)
	var raw: float = 0.0
	var lane_sum: float = 0.0
	for i: int in lanes:
		var path: String = SkillTree.PATHS[i]
		if i > 0:
			raw += maxf(LANE_STEP, down[SkillTree.PATHS[i - 1]] + up[path])
		lane_y[path] = raw
		lane_sum += raw
	var shift_y: float = lane_sum / float(lanes)
	for path: String in SkillTree.PATHS:
		lane_y[path] = (lane_y[path] as float) - shift_y
	# Hauptknoten.
	var slot: Dictionary[String, int] = {}
	var branch_count: Dictionary[String, int] = {}
	var branch_index: Dictionary[String, int] = {}
	for n: SkillTree.SkillNode in tree.nodes():
		if not n.main:
			branch_count[n.parent_id] = (branch_count.get(n.parent_id, 0) as int) + 1
	for n: SkillTree.SkillNode in tree.nodes():
		if n.kind == SkillTree.KIND_HQ:
			_put(n.id, Vector2.ZERO, HQ_RADIUS)
			continue
		if not n.main:
			continue
		var key: String = "%s|%d" % [n.path, n.tier]
		var k: int = slot.get(key, 0) as int
		slot[key] = k + 1
		var cx: float = tier_start[n.tier] + k * COLUMN_STEP
		var cy: float = lane_y[n.path] + sin(cx * 0.013 + lane_y[n.path]) * WOBBLE
		_put(n.id, Vector2(cx, cy), BIG_RADIUS if n.big else SMALL_RADIUS)
	# Abzweige senkrecht zur Spur.
	for n: SkillTree.SkillNode in tree.nodes():
		if n.main or n.kind == SkillTree.KIND_HQ:
			continue
		if rows.has(n.id):
			_put(
				n.id, Vector2(rows[n.id].x, lane_y[n.path] + rows[n.id].y * ROW_STEP), SMALL_RADIUS
			)
			continue
		var anchor: Vector2 = positions[n.parent_id]
		var i: int = branch_index.get(n.parent_id, 0) as int
		branch_index[n.parent_id] = i + 1
		var total: int = branch_count[n.parent_id]
		if n.path == SkillTree.PATHS[0]:
			var off: float = (float(i) - (total - 1) * 0.5) * BRANCH_SPREAD
			_put(n.id, Vector2(anchor.x + off, lane_y[n.path] - BRANCH_OFFSET), SMALL_RADIUS)
		else:
			# Erster Abzweig schräg nach unten, zweiter schräg nach oben, weitere tiefer.
			var dy: float = BRANCH_DIAG * (-1.0 if i == 1 else float(maxi(i, 1)))
			var p: Vector2 = Vector2(anchor.x + COLUMN_STEP * 0.5, lane_y[n.path] + dy)
			_put(n.id, p, SMALL_RADIUS)
	for p: String in SkillTree.PATHS:
		sign_positions[p] = Vector2(SIGN_X, lane_y[p])
	if portrait:
		_transpose()
	bounds = Rect2(Vector2.ZERO, Vector2.ZERO)
	for id: String in positions:
		var r: float = radii[id]
		bounds = bounds.merge(Rect2(positions[id] - Vector2(r, r), Vector2(r, r) * 2.0))


## Pfad Fabrik: Abzweige in Zeilen über und unter der Hauptkette. Ergebnis je Knoten-ID
## (x, Zeile); Zeile ≠ 0, negativ = oben. Der erste Abzweig eines Hauptknotens steht eine halbe
## Spalte rechts von ihm, Abzweige von Abzweigen eine Spalte [constant ROW_DX] weiter rechts
## (möglichst in der Zeile des Vorgängers); belegte Stellen einer Zeile werden übersprungen.
func _factory_rows(
	tree: SkillTree, main_x: Dictionary[String, float]
) -> Dictionary[String, Vector2]:
	var out: Dictionary[String, Vector2] = {}
	var taken: Dictionary[int, Array] = {}
	var need: float = SMALL_RADIUS * 2.0 + MIN_GAP * 2.0
	for n: SkillTree.SkillNode in tree.nodes():
		if n.path != SkillTree.PATH_FACTORY or n.main:
			continue
		var x: float = 0.0
		var prefer: int = 0
		if main_x.has(n.parent_id):
			x = main_x[n.parent_id] + COLUMN_STEP * 0.5
		else:
			var pp: Vector2 = out.get(n.parent_id, Vector2.ZERO)
			x = pp.x + ROW_DX
			prefer = int(pp.y)
		var candidates: Array[int] = []
		if prefer != 0:
			candidates.append(prefer)
		for k: int in range(1, 9):
			for r: int in [k, -k]:
				if r != prefer:
					candidates.append(r)
		for r: int in candidates:
			var list: Array = taken.get(r, [])
			var free: bool = true
			for xo: Variant in list:
				free = free and absf((xo as float) - x) >= need
			if free:
				list.append(x)
				taken[r] = list
				out[n.id] = Vector2(x, float(r))
				break
	return out


func _put(id: String, p: Vector2, r: float) -> void:
	positions[id] = p
	radii[id] = r


func _transpose() -> void:
	for id: String in positions:
		var p: Vector2 = positions[id]
		positions[id] = Vector2(p.y, p.x)
	for k: String in sign_positions:
		var s: Vector2 = sign_positions[k]
		sign_positions[k] = Vector2(s.y, s.x)


## Mittelpunkt der Stufe [param tier] auf der Achse der Pfade (x im Querformat).
func tier_center(tier: int) -> Vector2:
	var t: float = tier_x.get(tier, FIRST_COLUMN_X) as float
	return Vector2(0.0, t) if portrait else Vector2(t, 0.0)


## Knoten unter dem Punkt [param p] (Baum-Koordinaten) oder "". [param visible] filtert.
func hit(p: Vector2, visible: Dictionary = {}) -> String:
	var best: String = ""
	var best_d: float = INF
	for id: String in positions:
		if not visible.is_empty() and not visible.get(id, false):
			continue
		var d: float = p.distance_to(positions[id])
		if d <= radii[id] + 4.0 and d < best_d:
			best = id
			best_d = d
	return best


## Kleinster Abstand zweier Knotenränder (für den Test „keine Überlappung“).
func min_gap() -> float:
	var ids: Array[String] = []
	ids.assign(positions.keys())
	var g: float = INF
	for i: int in ids.size():
		for j: int in range(i + 1, ids.size()):
			var d: float = positions[ids[i]].distance_to(positions[ids[j]])
			g = minf(g, d - radii[ids[i]] - radii[ids[j]])
	return g


## Verschiebung (Bildpunkte, positiv = Inhalt nach rechts), nach der kein Knoten mehr an der
## Kante [param edge] der festen Schilderleiste angeschnitten ist (Paket Q, M5: Knoten standen
## halb im linken Bildrand). Je Knoten [param lefts]/[param rights] = linke/rechte Kante auf dem
## Bildschirm (inkl. Etiketten); „angeschnitten“ heißt: teils unter der Leiste oder näher als
## [param pad] daran. Gewählt wird der kleinste Betrag bis [param max_shift] (Knoten ganz zeigen
## oder ganz unter die Leiste schieben); geht es nicht ohne Anschnitt, die Lage mit den wenigsten.
static func edge_clear_shift(
	lefts: PackedFloat32Array, rights: PackedFloat32Array, edge: float, pad: float, max_shift: float
) -> float:
	var candidates: PackedFloat32Array = [0.0]
	for i: int in lefts.size():
		candidates.append(edge + pad - lefts[i])
		candidates.append(edge - rights[i])
	var best: float = 0.0
	var best_cut: int = _cut_count(lefts, rights, edge, pad, 0.0)
	for s: float in candidates:
		if absf(s) > max_shift:
			continue
		var cut: int = _cut_count(lefts, rights, edge, pad, s)
		if cut < best_cut or (cut == best_cut and absf(s) < absf(best)):
			best = s
			best_cut = cut
	return best


## Anzahl Knoten, die nach der Verschiebung [param s] an der Kante angeschnitten sind.
static func _cut_count(
	lefts: PackedFloat32Array, rights: PackedFloat32Array, edge: float, pad: float, s: float
) -> int:
	var n: int = 0
	for i: int in lefts.size():
		if lefts[i] + s < edge + pad - 1e-3 and rights[i] + s > edge + 1e-3:
			n += 1
	return n
