class_name FrontSpots
extends RefCounted
## Startplätze für Teleport und Debug: vor der Rodungsfront und am Rand des Konzessionsgebiets
## (aus game_world.gd ausgelagert, Dateigrenze 1000 Zeilen; Review Paket W).
##
## [param pw] ist die Spielerlage in Weltkoordinaten ([method GameWorld.player_world]).


## Ein Platz knapp vor der Rodungsfront: [wx, wz, Blickrichtung] (Blick in den Wald). Die
## Richtung folgt dem Spieler (vom Ursprung aus gesehen), am Ursprung [param theta]. Steht dort
## Wasser oder ein Steilhang (Gelände, M5.5 Teil 2), wird die Richtung leicht gedreht.
static func front_position(
	renderer: ForestRenderer, pw: PackedFloat64Array, theta: float = 0.6
) -> PackedFloat64Array:
	var th: float = theta
	if pw[0] * pw[0] + pw[1] * pw[1] > 100.0:
		th = atan2(pw[1], pw[0])
	var first: PackedFloat64Array = PackedFloat64Array()
	for i: int in 24:
		var off: float = 0.07 * ceilf(i * 0.5) * (1.0 if i % 2 == 0 else -1.0)
		var cand: PackedFloat64Array = _front_along(renderer, th + off)
		if first.is_empty():
			first = cand
		if _front_usable(renderer.terrain, cand):
			return cand
	return first


## Platz vor der Front entlang der Richtung [param th]: [wx, wz, Blickrichtung, Abstand
## der Waldkante].
static func _front_along(renderer: ForestRenderer, th: float) -> PackedFloat64Array:
	var rho: float = minf(renderer.front_radius, renderer.pattern.max_effective_radius)
	var dir: Vector2 = Vector2(cos(th), sin(th))
	var r: float = maxf(rho * 0.5, 2.0)
	var r_max: float = maxf(rho * 3.0, 50.0)
	var step: float = maxf(rho * 0.01, ForestCells.SPACING * 0.5)
	var prev: float = r
	while r < r_max:
		var p: Vector2 = dir * r
		if renderer.is_forest_at(p.x, p.y):
			break
		prev = r
		r += step
	# Feiner nachsuchen (Halbierung zwischen dem letzten freien und dem ersten Waldpunkt).
	for _i: int in 24:
		if r - prev <= ForestCells.SPACING * 0.25:
			break
		var mid: float = (prev + r) * 0.5
		var q: Vector2 = dir * mid
		if renderer.is_forest_at(q.x, q.y):
			r = mid
		else:
			prev = mid
	var stand: float = maxf(r - 5.0, 0.0)
	var yaw: float = atan2(-dir.x, -dir.y)
	return PackedFloat64Array([dir.x * stand, dir.y * stand, yaw, r])


## true, wenn am Platz trockener, flacher Boden ist und an der Waldkante Bäume stehen können.
static func _front_usable(t: Terrain, c: PackedFloat64Array) -> bool:
	if t.water_depth(c[0], c[1]) > 0.05 or t.slope_deg(c[0], c[1]) > 25.0:
		return false
	var dist: float = Vector2(c[0], c[1]).length()
	var dir: Vector2 = Vector2(c[0], c[1]) / dist if dist > 1e-3 else Vector2(1.0, 0.0)
	for k: int in 3:
		var p: Vector2 = dir * (c[3] + 2.0 + 4.0 * k)
		if not t.tree_allowed(p.x, p.y, t.sample(p.x, p.y)):
			return false
	return true


## Am Rand des Konzessionsgebiets (Debug „weit draußen“; kompakte Welt, M5.5b Teil 3): in der
## Richtung mit dem weitesten Waldumriss, höchstens [param distance] m und 93 % des Umrisses.
static func far_position(renderer: ForestRenderer, distance: float = 1.0e6) -> PackedFloat64Array:
	var best: float = 0.0
	var best_r: float = 0.0
	for i: int in 72:
		var th: float = TAU * float(i) / 72.0
		var orad: float = renderer.pattern.outline_radius(th)
		if orad > best_r:
			best_r = orad
			best = th
	var d: float = minf(distance, best_r * 0.93)
	return PackedFloat64Array([cos(best) * d, sin(best) * d, best])
