class_name ClipmapMorph
extends RefCounted
## Geomorphing der Boden-Clipmap (Playtest-Runde 2, Paket W3: „Berge am Rand rennen/springen“).
## Reine Mathematik; der Boden-Shader (`forest_ground.gdshader`, `vertex()`) rechnet dasselbe.
##
## Ursache des Springens: Jeder Ring der Clipmap ([code]TerrainClipmap[/code]) rastet auf seine
## doppelte Zellgröße ein. Bewegt sich die Kamera, wechselt ein Streifen Gelände abrupt vom
## feineren in den gröberen Ring – ein Grat, der im feinen Gitter spitz war, ist im groben auf
## einmal flacher oder breiter. Abhilfe: Im äußeren Teil jedes Rings blendet die Höhe jeder Ecke
## stetig (nach dem Abstand zur Kamera, nicht nach dem eingerasteten Mittelpunkt) zu der Höhe,
## die der gröbere Ring an dieser Stelle zeigt. Am Ringrand ist der feine Ring damit genau der
## grobe, der Wechsel unsichtbar. Alle Ringe liegen auf festen Gittern (Vielfache der Zellgröße),
## die Höhe einer Ecke hängt also nur von ihrem Ort und dem Abstand zur Kamera ab.

## Anfang und Ende der Überblendung als Anteil der halben Ringkante (Chebyshev-Abstand zur
## Kamera). Die Kamera liegt höchstens eine Zelle neben der Ringmitte, der Rand also mindestens
## 31 von 32 Zellen weit weg: Bei 0,9 ist jede Randecke voll überblendet.
const MORPH_FROM: float = 0.62
const MORPH_TO: float = 0.9


## Überblendung (0 = eigene Höhe, 1 = Höhe des gröberen Rings) einer Ecke im Abstand
## ([param dx], [param dz]) von der Kamera; [param cell] = Zellgröße, [param half_cells] = halbe
## Ringkante in Zellen.
static func factor(dx: float, dz: float, cell: float, half_cells: float) -> float:
	var d: float = maxf(absf(dx), absf(dz)) / (half_cells * cell)
	var t: float = clampf((d - MORPH_FROM) / (MORPH_TO - MORPH_FROM), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


## Versatz (in Zellen) der beiden Ecken des gröberen Gitters, deren Mittel die Höhe des gröberen
## Rings an der Ecke ([param gx], [param gz]) (Gitterindex, Vielfache der Zellgröße) ist. Leer bei
## geraden Indizes (die Ecke gehört selbst zum groben Gitter). Ungerade/ungerade liegt in der
## Mitte einer groben Zelle: deren Diagonale wechselt wie in [code]TerrainClipmap.grid_mesh[/code]
## mit der Parität des groben Zellindex.
static func coarse_offsets(gx: int, gz: int) -> Array[Vector2i]:
	var ox: bool = posmod(gx, 2) == 1
	var oz: bool = posmod(gz, 2) == 1
	if ox and oz:
		var cx: int = floori(gx / 2.0)
		var cz: int = floori(gz / 2.0)
		if posmod(cx + cz, 2) == 0:
			return [Vector2i(-1, -1), Vector2i(1, 1)]
		return [Vector2i(1, -1), Vector2i(-1, 1)]
	if ox:
		return [Vector2i(-1, 0), Vector2i(1, 0)]
	if oz:
		return [Vector2i(0, -1), Vector2i(0, 1)]
	return []


## Gezeichnete Höhe der Ecke (Gitterindex [param gx], [param gz], Zellgröße [param cell]) für die
## Kamera ([param cam_x], [param cam_z]); [param height] = Höhenfunktion (x, z) → m.
## [param edge] = Ecke am Außenrand (immer voll überblendet: keine Risse).
static func vertex_height(
	height: Callable,
	gx: int,
	gz: int,
	cell: float,
	cam_x: float,
	cam_z: float,
	half_cells: float,
	edge: bool = false
) -> float:
	var x: float = gx * cell
	var z: float = gz * cell
	var h0: float = height.call(x, z)
	var offs: Array[Vector2i] = coarse_offsets(gx, gz)
	if offs.is_empty():
		return h0
	var a: Vector2i = offs[0]
	var b: Vector2i = offs[1]
	var ha: float = height.call(x + a.x * cell, z + a.y * cell)
	var hb: float = height.call(x + b.x * cell, z + b.y * cell)
	var hc: float = 0.5 * (ha + hb)
	var t: float = 1.0 if edge else factor(x - cam_x, z - cam_z, cell, half_cells)
	return lerpf(h0, hc, t)


## Mitte des Rings [param level] (wie [code]TerrainClipmap.level_center[/code]).
static func level_center(level: int, base_cell: float, cam: Vector2) -> Vector2:
	var step: float = 2.0 * base_cell * pow(2.0, float(level))
	return Vector2(roundf(cam.x / step) * step, roundf(cam.y / step) * step)


## Gezeichnete Geländehöhe am Punkt ([param px], [param pz]) für die Kamera [param cam]: feinster
## Ring, der den Punkt abdeckt, dort das Dreieck des Netzes mit den überblendeten Eckhöhen. Für
## Tests (Stetigkeit beim Bewegen der Kamera); [param morph] = false zeigt das alte Verhalten.
static func rendered_height(
	height: Callable,
	px: float,
	pz: float,
	cam: Vector2,
	levels: int,
	base_cell: float,
	cells: int,
	morph: bool = true
) -> float:
	var half: int = cells >> 1
	for lv: int in levels:
		var cell: float = base_cell * pow(2.0, float(lv))
		var c: Vector2 = level_center(lv, base_cell, cam)
		var gx: float = (px - c.x) / cell
		var gz: float = (pz - c.y) / cell
		if maxf(absf(gx), absf(gz)) > half:
			continue
		var cx: int = clampi(floori(gx), -half, half - 1)
		var cz: int = clampi(floori(gz), -half, half - 1)
		var fx: float = gx - cx
		var fz: float = gz - cz
		var ox: int = roundi(c.x / cell)
		var oz: int = roundi(c.y / cell)
		var hs: PackedFloat64Array = PackedFloat64Array()
		for k: int in 4:
			var ix: int = cx + (k & 1)
			var iz: int = cz + (k >> 1)
			var edge: bool = absi(ix) == half or absi(iz) == half
			if morph or edge:
				hs.append(vertex_height(height, ox + ix, oz + iz, cell, cam.x, cam.y, half, edge))
			else:
				var hv: float = height.call((ox + ix) * cell, (oz + iz) * cell)
				hs.append(hv)
		return _tri(hs, fx, fz, posmod(cx + cz, 2) == 0)
	var hp: float = height.call(px, pz)
	return hp


## Höhe im Netz-Dreieck (Ecken a, b, c, d = (0,0), (1,0), (0,1), (1,1)), Diagonale wie im Netz.
static func _tri(h: PackedFloat64Array, fx: float, fz: float, main_diag: bool) -> float:
	if main_diag:
		if fx >= fz:
			return h[0] + fx * (h[1] - h[0]) + fz * (h[3] - h[1])
		return h[0] + fz * (h[2] - h[0]) + fx * (h[3] - h[2])
	if fx + fz <= 1.0:
		return h[0] + fx * (h[1] - h[0]) + fz * (h[2] - h[0])
	return h[3] + (1.0 - fx) * (h[2] - h[3]) + (1.0 - fz) * (h[1] - h[3])
