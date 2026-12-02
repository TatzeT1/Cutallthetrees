class_name FactoryPadMesh
extends RefCounted
## Zuschnitt der planierten Flächen ([FactoryPads]): Platte und vier Böschungsstreifen im
## Weltrahmen. Gemeinsam für die Begehbarkeit ([FactoryFloors]) und die Ansicht
## ([FactoryPadView]); reine Rechnung.


## Welt-Rechteck der Zeile [param r] = [cx0, cz0, cx1, cz1, h_cm].
static func rect_of(r: PackedInt32Array) -> Rect2:
	return FactoryWorks.rect_world(r[0], r[1], Vector2i(r[2] - r[0] + 1, r[3] - r[1] + 1))


## Böschungsstreifen (Norden = −z, Süden = +z, Westen, Osten) als Dictionaries mit `center`, `half`
## (halbe Ausdehnung x, z), `yaw` (0), `top_c` (Höhe in der Mitte), `gx`/`gz` (Steigung je Meter)
## und `hout` (Höhe der Außenkante). [param terrain] liefert das Gelände (x, z) → m.
static func skirts(rect: Rect2, top: float, terrain: Callable) -> Array[Dictionary]:
	var w: float = FactoryFloors.SKIRT_W
	var out: Array[Dictionary] = []
	var x0: float = rect.position.x
	var x1: float = rect.end.x
	var z0: float = rect.position.y
	var z1: float = rect.end.y
	var xm: float = (x0 + x1) * 0.5
	var zm: float = (z0 + z1) * 0.5
	var full_x: float = (x1 - x0) * 0.5 + w
	var h_n: float = _out_h(terrain, xm, z0 - w, top)
	var h_s: float = _out_h(terrain, xm, z1 + w, top)
	var h_w: float = _out_h(terrain, x0 - w, zm, top)
	var h_e: float = _out_h(terrain, x1 + w, zm, top)
	out.append(_strip(Vector2(xm, z0 - w * 0.5), Vector2(full_x, w * 0.5), top, h_n, 0.0, 1.0))
	out.append(_strip(Vector2(xm, z1 + w * 0.5), Vector2(full_x, w * 0.5), top, h_s, 0.0, -1.0))
	var half_z: float = (z1 - z0) * 0.5
	out.append(_strip(Vector2(x0 - w * 0.5, zm), Vector2(w * 0.5, half_z), top, h_w, 1.0, 0.0))
	out.append(_strip(Vector2(x1 + w * 0.5, zm), Vector2(w * 0.5, half_z), top, h_e, -1.0, 0.0))
	return out


static func _out_h(terrain: Callable, x: float, z: float, top: float) -> float:
	var h: float = top
	if terrain.is_valid():
		var v: float = terrain.call(x, z)
		h = v
	return clampf(h, top - FactoryFloors.SKIRT_DROP, top)


## Streifen mit Gefälle nach außen; [param sx]/[param sz] = Richtung, in der die Höhe steigt.
static func _strip(
	center: Vector2, half: Vector2, top: float, hout: float, sx: float, sz: float
) -> Dictionary:
	var g: float = (top - hout) / FactoryFloors.SKIRT_W
	return {
		"center": center,
		"half": half,
		"yaw": 0.0,
		"top_c": (top + hout) * 0.5,
		"gx": g * sx,
		"gz": g * sz,
		"hout": hout,
	}
