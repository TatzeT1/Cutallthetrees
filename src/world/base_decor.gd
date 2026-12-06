class_name BaseDecor
extends RefCounted
## Deko der Basis-Räume je Ausbaustufe (Paket B13, `docs/PLAN_BASIS.md` 4.4): Fässer, Kisten,
## Paletten, Planen, Pfosten und Tropfstellen in der Bruchbude; Lochwände, Gitterroste und Kisten
## in der Werkstatt; Schränke, Geländer und Pfosten in der Fabrikhalle; Pflanzen, Konsolen und
## Lichtbahnen im Konzernlabor. Reine Platzierung: [method place] liefert Einträge `{mesh,
## xf}` für die MultiMeshes der [BaseRoomsView] und Tropfstellen `{pos, h}`; gewürfelt wird
## deterministisch aus Raum-ID und Stufe (gleiche Basis = gleiches Bild). Die Deko liegt in einem
## schmalen Streifen an den Wänden und hält Abstand zu festen Teilen und Türen.

## Breite des Wandstreifens (m), in dem Bodendeko steht.
const STRIP_M: float = 1.1
## Abstand zu festen Teilen und Türen (m), in dem keine Deko steht.
const KEEP_FIXED_M: float = 1.2
const KEEP_DOOR_M: float = 3.2
## Abstand der Wandmodule für Wanddeko und Pfosten (m).
const STEP_M: float = 4.0
## Je Stufe: Anteil der Wandmodule mit Wanddeko (Planen, Lochwand), Bodendeko-Dichte je 4 m.
const WALL_CHANCE: PackedFloat32Array = [0.55, 0.4, 0.0, 0.0]
const FLOOR_CHANCE: PackedFloat32Array = [0.85, 0.6, 0.5, 0.8]


## Platziert die Deko des Raums [param rect] (Weltmeter) der Höhe [param h] in Stufe
## [param stage]; [param avoid] sind Sperrflächen (feste Teile, Türen, schon mit Rand).
## Ergebnis: {items: Array[Dictionary{mesh, xf}], drips: Array[Dictionary{pos, h}], floor_lines:
## Array[Rect2]} (Lichtbahnen am Boden, nur Stufe 4).
static func place(
	room_id: String, rect: Rect2, h: float, stage: int, avoid: Array[Rect2]
) -> Dictionary:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash("%s|%d" % [room_id, stage])
	var out: Dictionary = {"items": [], "drips": [], "floor_lines": []}
	var items: Array = out["items"]
	# Vier Kanten: Mitte, Richtung nach innen, Tangente, Länge und Gierwinkel (wie die Wände).
	var edges: Array[Dictionary] = [
		_edge(rect.position + Vector2(rect.size.x * 0.5, 0.0), Vector2(0, 1), rect.size.x, 0.0),
		_edge(
			rect.position + Vector2(rect.size.x * 0.5, rect.size.y), Vector2(0, -1), rect.size.x, PI
		),
		_edge(
			rect.position + Vector2(0.0, rect.size.y * 0.5), Vector2(1, 0), rect.size.y, PI * 0.5
		),
		_edge(
			rect.position + Vector2(rect.size.x, rect.size.y * 0.5),
			Vector2(-1, 0),
			rect.size.y,
			-PI * 0.5
		),
	]
	for e: Dictionary in edges:
		_wall(e, rng, stage, h, avoid, out)
	if stage == 4:
		_floor_lines(rect, out)
	if stage == 3:
		_catwalk(rect, rng, avoid, items)
	return out


static func _edge(mid: Vector2, inward: Vector2, length: float, yaw: float) -> Dictionary:
	# Kit-Modelle zeigen mit ihrer Vorderseite nach −z: +PI dreht sie in den Raum.
	return {"mid": mid, "in": inward, "len": length, "yaw": yaw + PI}


static func _blocked(p: Vector2, avoid: Array[Rect2]) -> bool:
	for r: Rect2 in avoid:
		if r.has_point(p):
			return true
	return false


## Weltpunkt: [param s] Meter entlang der Kante ab Mitte, [param d] Meter von der Wand nach innen.
static func _pt(e: Dictionary, s: float, d: float) -> Vector2:
	var inward: Vector2 = e["in"]
	var tangent: Vector2 = Vector2(-inward.y, inward.x)
	return (e["mid"] as Vector2) + tangent * s + inward * d


static func _xf(e: Dictionary, p: Vector2, y: float, yaw_off: float, scale: Vector3) -> Transform3D:
	var base_yaw: float = e["yaw"]
	var yaw: float = base_yaw + yaw_off
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scale), Vector3(p.x, y, p.y))


static func _add(items: Array, mesh: Mesh, xf: Transform3D) -> void:
	if mesh != null:
		items.append({"mesh": mesh, "xf": xf})


static func _wall(
	e: Dictionary,
	rng: RandomNumberGenerator,
	stage: int,
	h: float,
	avoid: Array[Rect2],
	out: Dictionary
) -> void:
	var items: Array = out["items"]
	var length: float = e["len"]
	var half: float = length * 0.5
	var n: int = maxi(roundi(length / STEP_M), 1)
	var each: float = length / float(n)
	for i: int in n:
		var s: float = -half + (float(i) + 0.5) * each
		var seam: float = -half + float(i) * each
		# Pfosten an jeder zweiten Modulnaht (Rahmen der Halle), nicht in Türen.
		if i % 2 == 0 and i > 0:
			var pp: Vector2 = _pt(e, seam, 0.0)
			if not _blocked(pp, avoid):
				_pillar(e, seam, stage, h, items)
		var mid: Vector2 = _pt(e, s, 0.0)
		if _blocked(mid, avoid):
			continue
		if rng.randf() < WALL_CHANCE[stage - 1]:
			_wall_deco(e, s, stage, rng, items)
		if rng.randf() < FLOOR_CHANCE[stage - 1]:
			_floor_deco(e, s, stage, h, rng, avoid, out)


## Pfosten aus gestapelten Modulen bis zur Raumhöhe.
static func _pillar(e: Dictionary, seam: float, stage: int, h: float, items: Array) -> void:
	var layers: int = maxi(ceili(h / BaseKit.LAYER_M - 0.001), 1)
	var sy: float = h / (float(layers) * BaseKit.LAYER_M)
	var m: Mesh = BaseKit.part(stage, "pillar")
	for ly: int in layers:
		var y: float = float(ly) * BaseKit.LAYER_M * sy
		_add(items, m, _xf(e, _pt(e, seam, 0.36), y, 0.0, Vector3(1.0, sy, 1.0)))


static func _wall_deco(
	e: Dictionary, s: float, stage: int, rng: RandomNumberGenerator, items: Array
) -> void:
	var jitter: float = rng.randf_range(-0.8, 0.8)
	var p: Vector2 = _pt(e, s + jitter, 0.14)
	match stage:
		1:
			var sc: float = rng.randf_range(1.0, 1.5)
			var y: float = rng.randf_range(1.0, 1.9)
			_add(items, BaseKit.part(1, "tarp"), _xf(e, p, y, 0.0, Vector3(sc, 1.0, sc)))
		2:
			_add(items, BaseKit.part(2, "pegboard"), _xf(e, p, 1.3, 0.0, Vector3(1.3, 1.0, 1.3)))
		_:
			pass


static func _floor_deco(
	e: Dictionary,
	s: float,
	stage: int,
	h: float,
	rng: RandomNumberGenerator,
	avoid: Array[Rect2],
	out: Dictionary
) -> void:
	var items: Array = out["items"]
	var d: float = rng.randf_range(0.55, STRIP_M)
	var p: Vector2 = _pt(e, s + rng.randf_range(-1.2, 1.2), d)
	if _blocked(p, avoid):
		return
	var yaw: float = rng.randf_range(-0.4, 0.4)
	var roll: float = rng.randf()
	match stage:
		1:
			if roll < 0.3:
				_add(items, BaseKit.part(1, "barrel"), _xf(e, p, 0.0, yaw, Vector3.ONE))
				if rng.randf() < 0.5:
					var p2: Vector2 = p + (e["in"] as Vector2).rotated(1.5708) * 0.7
					_add(items, BaseKit.part(1, "barrel"), _xf(e, p2, 0.0, yaw, Vector3.ONE))
			elif roll < 0.6:
				_add(items, BaseKit.part(1, "pallet"), _xf(e, p, 0.0, yaw, Vector3.ONE))
				_add(items, BaseKit.part(1, "crate"), _xf(e, p, 0.15, yaw, Vector3.ONE))
				if rng.randf() < 0.5:
					_add(items, BaseKit.part(1, "crate"), _xf(e, p, 0.85, yaw + 0.3, Vector3.ONE))
			elif roll < 0.85:
				_add(items, BaseKit.part(1, "crate"), _xf(e, p, 0.0, yaw, Vector3.ONE))
				_add(items, BaseKit.part(1, "crate"), _xf(e, p, 0.7, yaw + 0.5, Vector3.ONE * 0.85))
			else:
				# Tropfstelle: Eimer auf dem Boden, darüber tropft das Dach.
				_add(items, BaseKit.part(1, "bucket"), _xf(e, p, 0.0, yaw, Vector3.ONE))
				var drips: Array = out["drips"]
				drips.append({"pos": Vector3(p.x, 0.0, p.y), "h": h - 0.3})
		2:
			if roll < 0.5:
				_add(items, BaseKit.part(2, "crate"), _xf(e, p, 0.0, yaw, Vector3.ONE))
				if rng.randf() < 0.5:
					_add(items, BaseKit.part(2, "crate"), _xf(e, p, 0.55, yaw + 0.4, Vector3.ONE))
			else:
				_add(items, BaseKit.part(2, "grating"), _xf(e, p, 0.0, 0.0, Vector3.ONE))
		3:
			var cab: Mesh = BaseKit.part(3, "cabinet")
			var cn: int = rng.randi_range(1, 3)
			for k: int in cn:
				var pk: Vector2 = _pt(e, s + float(k) * 0.78, 0.4)
				if not _blocked(pk, avoid):
					_add(items, cab, _xf(e, pk, 0.0, 0.0, Vector3.ONE))
			if roll > 0.7:
				_add(
					items, BaseKit.part(3, "railing"), _xf(e, _pt(e, s, 1.4), 0.0, 0.0, Vector3.ONE)
				)
		4:
			if roll < 0.45:
				_add(items, BaseKit.part(4, "plant"), _xf(e, p, 0.0, yaw * 4.0, Vector3.ONE * 1.3))
			elif roll < 0.8:
				_add(
					items,
					BaseKit.part(4, "console"),
					_xf(e, _pt(e, s, 0.45), 0.0, 0.0, Vector3.ONE)
				)
			else:
				_add(items, BaseKit.part(4, "plant"), _xf(e, p, 0.0, yaw * 4.0, Vector3.ONE * 1.6))
				_add(
					items,
					BaseKit.part(4, "console"),
					_xf(e, _pt(e, s + 1.0, 0.45), 0.0, 0.0, Vector3.ONE)
				)


## Stufe 3: Gitterrost-Laufstreifen mitten an den langen Wänden (Industrie-Boden).
static func _catwalk(
	rect: Rect2, rng: RandomNumberGenerator, avoid: Array[Rect2], items: Array
) -> void:
	var g: Mesh = BaseKit.part(2, "grating")
	if g == null:
		return
	var n: int = maxi(roundi(rect.size.x / 12.0), 1)
	for i: int in n:
		var p: Vector2 = Vector2(
			rect.position.x + (float(i) + 0.5) * rect.size.x / float(n),
			rect.position.y + 2.0 + rng.randf() * 0.2
		)
		if not _blocked(p, avoid):
			items.append({"mesh": g, "xf": Transform3D(Basis.IDENTITY, Vector3(p.x, 0.0, p.y))})


## Stufe 4: Lichtbahnen im Boden (Rechtecke, Weltmeter) rund um den Raum und mittig.
static func _floor_lines(rect: Rect2, out: Dictionary) -> void:
	var lines: Array = out["floor_lines"]
	var inset: float = 1.4
	var w: float = 0.14
	for z: float in [rect.position.y + inset, rect.end.y - inset]:
		lines.append(Rect2(rect.position.x + inset, z - w * 0.5, rect.size.x - inset * 2.0, w))
	for x: float in [rect.position.x + inset, rect.end.x - inset]:
		lines.append(Rect2(x - w * 0.5, rect.position.y + inset, w, rect.size.y - inset * 2.0))
	lines.append(
		Rect2(rect.position.x + inset, rect.get_center().y - w * 0.5, rect.size.x - inset * 2.0, w)
	)


## Helligkeitsfaktor der Raumlichter zur Zeit [param t]: Stufe 1 weiches, seltenes Absinken
## (kein Strobo: langsames Dimmen, nie unter 0,55), Stufe 2 seltenes
## Netzbrummen, Stufe 3 ruhig, Stufe 4 ruhig mit langsamem Atmen. Welche Lampen flackern und ob das
## Leuchtmittel getauscht ist, regelt [method BaseLight.level].
static func flicker(stage: int, t: float, seed_v: float) -> float:
	match stage:
		1:
			var a: float = sin(t * 0.9 + seed_v) * sin(t * 0.37 + seed_v * 1.7)
			return 1.0 - 0.45 * smoothstep(0.6, 0.95, a)
		2:
			var c: float = sin(t * 0.31 + seed_v) * sin(t * 0.13 + seed_v * 2.1)
			return 1.0 - 0.2 * smoothstep(0.9, 0.98, c)
		4:
			return 0.96 + 0.04 * sin(t * 0.8 + seed_v)
	return 1.0
