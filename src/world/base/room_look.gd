class_name RoomLook
extends RefCounted
## Eigene Optik der vier Starträume (Stilblatt `docs/art/ref/raeume/stilblatt.png`): statt des
## Kits der Ausbaustufe bekommt der Raum Boden, Wandverkleidung, Decke, Licht, Fenster und
## Requisiten aus eigenem Material:
## - `foyer` (Eingangsflur): dunkelpetrol Büroteppich, Gipsplatten, Leuchtstoff-Deckenplatten.
## - `intake` (Annahme): Betonboden, Wellblech, gelb-schwarze Streifen, grüne Hängelampe.
## - `workshop` (Werkstatt): Dielen, Sperrholz, Balkendecke, warme Hängelampen.
## - `gym` (Betriebssport): Gummimatten, Beton, kaltes Licht.
## Die Kollisionswände und Türrahmen kommen weiter aus [BaseRoomsView]; hier steht nur, was man
## sieht. Wände sind Flächen (kein Volumen) knapp innerhalb der Kollision; Öffnungen für Türen
## und Fenster bleiben frei. Lampen liegen in der Gruppe `base_lamp`.

## Abstand der Wandfläche von der Raumkante (m).
const INSET: float = 0.2
const SKIRT_H: float = 0.14
## Tiefe der Fensterlaibung (m) bis zur Scheibe.
const REVEAL_M: float = 0.45
const LAMP_GROUP: String = "base_lamp"
## Gruppe der Außen-Ankerpunkte je Fensterwand (Blick nach -z des Knotens = nach draußen).
const OUTSIDE_GROUP: String = "outside_anchor"
const OUTSIDE_SCRIPT: String = "res://src/world/base/outside_view.gd"
## Entfernung der Kamera zum Fenster (m), bis zu der die Aussicht gezeichnet wird.
const VIEW_RANGE_M: float = 26.0
const GAP_PAD_M: float = 0.0
## Dach über der Decke (m): flache Oberseite der Räume.
const ROOF_LIFT: float = 0.03

## Je Look: Wandtextur, Bodentextur, Decken-Material (Textur-ID oder "" = Farbe), Deckenfarbe,
## Sockelfarbe, Rahmenfarbe der Fenster.
const CFG: Dictionary[String, Dictionary] = {
	"foyer":
	{
		"wall": "plaster",
		"floor": "carpet",
		"ceil": "ceiling",
		"ceil_color": Color(0.7, 0.72, 0.72),
		"skirt": Color(0.17, 0.2, 0.2),
		"frame": Color(0.16, 0.19, 0.2),
	},
	"intake":
	{
		"wall": "corrugated",
		"floor": "concrete",
		"ceil": "",
		"ceil_color": Color(0.22, 0.24, 0.25),
		"skirt": Color(0.26, 0.27, 0.27),
		"frame": Color(0.12, 0.13, 0.13),
	},
	"workshop":
	{
		"wall": "plywood",
		"floor": "planks",
		"ceil": "",
		"ceil_color": Color(0.3, 0.22, 0.15),
		"skirt": Color(0.22, 0.12, 0.06),
		"frame": Color(0.2, 0.12, 0.06),
	},
	"gym":
	{
		"wall": "concrete",
		"floor": "rubber",
		"ceil": "",
		"ceil_color": Color(0.24, 0.25, 0.28),
		"skirt": Color(0.05, 0.05, 0.06),
		"frame": Color(0.1, 0.11, 0.13),
	},
}


## Baut den Raum [param r] unter [param parent] und gibt die Lichter zurück (für das Einschalt-
## Flackern der [BaseRoomsView]). [param doors]: Weltrechtecke der Türfelder des Raums.
static func build(
	parent: Node3D, r: DefsBase.RoomDef, doors: Array[Rect2], stage: int
) -> Array[OmniLight3D]:
	var cfg: Dictionary = CFG[r.look]
	var rect: Rect2 = BaseRoomsView.room_rect(r)
	var h: float = float(r.height_cm) * 0.01
	var root: Node3D = Node3D.new()
	root.name = "Look_" + r.id
	parent.add_child(root)
	var b: RoomBatch = RoomBatch.new()
	var wall: StandardMaterial3D = RoomMats.tiled(cfg["wall"] as String, stage)
	b.slab(RoomMats.tiled(cfg["floor"] as String, stage), rect, 0.0, true)
	var ceil_mat: Material = (
		RoomMats.tiled(cfg["ceil"] as String, stage)
		if (cfg["ceil"] as String) != ""
		else RoomMats.flat(cfg["ceil_color"] as Color, 0.9)
	)
	_ceiling(b, ceil_mat, rect, h, r.ceiling_hole, false)
	# Dach von oben (sichtbar vom Balkon des Obergeschosses): flach, dunkel, mit Treppenloch.
	_ceiling(
		b, RoomMats.flat(Color(0.2, 0.21, 0.22), 0.95), rect, h + ROOF_LIFT, r.ceiling_hole, true
	)
	var windows: Array[Dictionary] = RoomProps.windows(r.look, rect, h)
	_walls(b, root, wall, cfg, rect, h, doors, windows)
	var lights: Array[OmniLight3D] = RoomProps.build(b, root, r, rect, h, doors)
	b.flush(root, "Shell")
	return lights


## Decke; mit [param hole] (Treppenloch zum Obergeschoss) in vier Stücken um das Loch.
static func _ceiling(
	b: RoomBatch, mat: Material, rect: Rect2, h: float, hole: Rect2, facing_up: bool
) -> void:
	var cut: Rect2 = hole.intersection(rect)
	if not cut.has_area():
		b.slab(mat, rect, h, facing_up)
		return
	for r: Rect2 in [
		Rect2(rect.position, Vector2(cut.position.x - rect.position.x, rect.size.y)),
		Rect2(Vector2(cut.end.x, rect.position.y), Vector2(rect.end.x - cut.end.x, rect.size.y)),
		Rect2(
			Vector2(cut.position.x, rect.position.y),
			Vector2(cut.size.x, cut.position.y - rect.position.y)
		),
		Rect2(Vector2(cut.position.x, cut.end.y), Vector2(cut.size.x, rect.end.y - cut.end.y)),
	]:
		if r.size.x > 0.001 and r.size.y > 0.001:
			b.slab(mat, r, h, facing_up)


## Vier Wandflächen mit Öffnungen (Türen frei, Fenster mit Brüstung und Sturz) samt Sockel.
static func _walls(
	b: RoomBatch,
	root: Node3D,
	mat: Material,
	cfg: Dictionary,
	rect: Rect2,
	h: float,
	doors: Array[Rect2],
	windows: Array[Dictionary]
) -> void:
	var skirt: Material = RoomMats.flat(cfg["skirt"] as Color, 0.8)
	var frame: Material = RoomMats.flat(cfg["frame"] as Color, 0.6, 0.2)
	# Wand: Name, Linie, Bereich, entlang x?, nach innen.
	var walls: Array[Dictionary] = [
		{
			"id": "S",
			"line": rect.position.y + INSET,
			"a": rect.position.x,
			"z": rect.end.x,
			"ax": true,
			"in": Vector2(0, 1)
		},
		{
			"id": "N",
			"line": rect.end.y - INSET,
			"a": rect.position.x,
			"z": rect.end.x,
			"ax": true,
			"in": Vector2(0, -1)
		},
		{
			"id": "W",
			"line": rect.position.x + INSET,
			"a": rect.position.y,
			"z": rect.end.y,
			"ax": false,
			"in": Vector2(1, 0)
		},
		{
			"id": "E",
			"line": rect.end.x - INSET,
			"a": rect.position.y,
			"z": rect.end.y,
			"ax": false,
			"in": Vector2(-1, 0)
		},
	]
	for w: Dictionary in walls:
		var ops: Array[Dictionary] = _openings(w, rect, doors, windows, h)
		var cuts: Array[float] = [w["a"] as float, w["z"] as float]
		for o: Dictionary in ops:
			cuts.append(o["lo"] as float)
			cuts.append(o["hi"] as float)
		cuts.sort()
		for i: int in cuts.size() - 1:
			var lo: float = cuts[i]
			var hi: float = cuts[i + 1]
			if hi - lo < 0.01:
				continue
			var open: Dictionary = {}
			for o2: Dictionary in ops:
				if (
					(o2["lo"] as float) <= (lo + hi) * 0.5
					and (o2["hi"] as float) >= (lo + hi) * 0.5
				):
					open = o2
			_piece(b, mat, skirt, w, lo, hi, open, h)
		for o3: Dictionary in ops:
			if o3["window"] as bool:
				_window(b, root, frame, w, o3)


## Öffnungen der Wand [param w]: Türen (voll) und Fenster, als {lo, hi, y0, y1, window}.
static func _openings(
	w: Dictionary, rect: Rect2, doors: Array[Rect2], windows: Array[Dictionary], h: float
) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ax: bool = w["ax"] as bool
	var edge: float = (
		(rect.position.y if w["id"] == "S" else rect.end.y)
		if ax
		else (rect.position.x if w["id"] == "W" else rect.end.x)
	)
	for g: Rect2 in doors:
		# Das Türfeld liegt in der Wand neben der Kante (≤ 2 m davon entfernt).
		var near: float = g.get_center().y if ax else g.get_center().x
		if absf(near - edge) > 2.2:
			continue
		var lo: float = g.position.x if ax else g.position.y
		var hi: float = g.end.x if ax else g.end.y
		out.append(
			{"lo": lo, "hi": hi, "y0": 0.0, "y1": minf(h, BaseRoomsView.DOOR_H), "window": false}
		)
	for wd: Dictionary in windows:
		if wd["wall"] != w["id"]:
			continue
		var mid: float = wd["mid"] as float
		var half: float = (wd["w"] as float) * 0.5
		(
			out
			. append(
				{
					"lo": mid - half,
					"hi": mid + half,
					"y0": wd["sill"] as float,
					"y1": wd["top"] as float,
					"window": true,
					"free": wd.get("free", 0.0),
				}
			)
		)
	return out


## Ein Wandstück [lo, hi] (entlang der Wand); [param open] ist die Öffnung dort ({} = keine).
static func _piece(
	b: RoomBatch,
	mat: Material,
	skirt: Material,
	w: Dictionary,
	lo: float,
	hi: float,
	open: Dictionary,
	h: float
) -> void:
	var ax: bool = w["ax"] as bool
	var line: float = w["line"] as float
	var inward: Vector2 = w["in"] as Vector2
	var a: Vector2 = Vector2(lo, line) if ax else Vector2(line, lo)
	var z: Vector2 = Vector2(hi, line) if ax else Vector2(line, hi)
	if open.is_empty():
		b.wall_quad(mat, a, z, 0.0, h, inward)
	else:
		if not (open["window"] as bool):
			# Tür: nur die Wand über dem Sturz.
			if (open["y1"] as float) < h - 0.01:
				b.wall_quad(mat, a, z, open["y1"] as float, h, inward)
			return
		b.wall_quad(mat, a, z, 0.0, open["y0"] as float, inward)
		b.wall_quad(mat, a, z, open["y1"] as float, h, inward)
	var mid: Vector2 = (a + z) * 0.5
	var span: float = hi - lo
	var size: Vector3 = Vector3(span, SKIRT_H, 0.05) if ax else Vector3(0.05, SKIRT_H, span)
	var c: Vector3 = Vector3(mid.x, SKIRT_H * 0.5, mid.y) + Vector3(inward.x, 0.0, inward.y) * 0.025
	b.box(skirt, c, size)


## Fenster: Laibung, Rahmen, Brüstungsbrett und die Scheibe mit Panorama.
static func _window(
	b: RoomBatch, root: Node3D, frame: Material, w: Dictionary, o: Dictionary
) -> void:
	var ax: bool = w["ax"] as bool
	var line: float = w["line"] as float
	var inward: Vector2 = w["in"] as Vector2
	var lo: float = o["lo"] as float
	var hi: float = o["hi"] as float
	var y0: float = o["y0"] as float
	var y1: float = o["y1"] as float
	var width: float = hi - lo
	var height: float = y1 - y0
	var mid: float = (lo + hi) * 0.5
	var dir: Vector3 = Vector3(inward.x, 0.0, inward.y)
	var tang: Vector3 = Vector3(1.0, 0.0, 0.0) if ax else Vector3(0.0, 0.0, 1.0)
	var origin: Vector3 = Vector3(mid, 0.0, line) if ax else Vector3(line, 0.0, mid)
	var yaw: float = 0.0 if ax else PI * 0.5
	var t: float = 0.07
	var depth: float = REVEAL_M
	var pane_c: Vector3 = origin - dir * depth + Vector3(0.0, (y0 + y1) * 0.5, 0.0)
	# Laibung: oben, unten, links, rechts (Quader, Tiefe entlang der Wandnormale).
	var mid_c: Vector3 = origin - dir * depth * 0.5
	b.box(frame, mid_c + Vector3(0, y1 - t * 0.5, 0), _span(tang, width, t, depth), yaw)
	b.box(frame, mid_c + Vector3(0, y0 + t * 0.5, 0), _span(tang, width, t, depth), yaw)
	for sgn: float in [-1.0, 1.0]:
		var off: Vector3 = tang * (sgn * (width * 0.5 - t * 0.5))
		b.box(
			frame, mid_c + off + Vector3(0, (y0 + y1) * 0.5, 0), _span(tang, t, height, depth), yaw
		)
	# Fensterkreuz vor der Scheibe.
	var cross_c: Vector3 = pane_c + dir * 0.03
	b.box(frame, cross_c, _span(tang, t * 0.7, height, 0.05), yaw)
	b.box(frame, cross_c, _span(tang, width, t * 0.7, 0.05), yaw)
	# Brüstungsbrett innen.
	b.box(
		frame,
		origin + Vector3(0, y0 - 0.02, 0) + dir * 0.12 - dir * 0.1,
		_span(tang, width + 0.3, 0.05, 0.4),
		yaw
	)
	# Zwischenpfosten bei breiten Fenstern (alle ca. 2,4 m).
	var panes: int = maxi(roundi(width / 2.4), 1)
	for k: int in range(1, panes):
		var off2: Vector3 = tang * (-width * 0.5 + width * float(k) / float(panes))
		b.box(frame, cross_c + off2, _span(tang, t * 0.7, height, 0.05), yaw)
	var outside: bool = ResourceLoader.exists(OUTSIDE_SCRIPT)
	WindowPane.build(root, pane_c, Vector2(width - t, height - t), inward, outside)
	# Ankerpunkt für späteres 3D-Gelände vor dem Fenster (Außenraum `free` m tief).
	var anchor: Node3D = Node3D.new()
	anchor.name = "outside_anchor"
	anchor.position = Vector3(origin.x, 0.0, origin.z) - dir * (REVEAL_M + 0.2)
	anchor.rotation.y = atan2(dir.x, dir.z)
	anchor.set_meta("free_m", o.get("free", 0.0))
	anchor.set_meta("width_m", width)
	anchor.set_meta("sill_m", y0)
	anchor.set_meta("wall", w["id"])
	anchor.add_to_group(OUTSIDE_GROUP)
	root.add_child(anchor)
	if outside:
		# Grashang plus Panorama (Variante B); nur aktiv, wenn der Spieler im Raum oder nahe ist.
		var view: OutsideView = OutsideView.attach(anchor, &"morgen", width)
		view.attached_to_rooms = true
		view.active_range_m = VIEW_RANGE_M


## Quadergröße: [param along] Breite entlang der Wand (in der Wand-Achse), [param ht] Höhe,
## [param dp] Tiefe; die Wand-Drehung [param yaw] liegt im Quader (Breite entlang x vor Drehung).
static func _span(_tang: Vector3, along: float, ht: float, dp: float) -> Vector3:
	return Vector3(along, ht, dp)
