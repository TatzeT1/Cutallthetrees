class_name CrewEffects
extends RefCounted
## Flächen-Effekte der Belegschaft für die [CrewView] (ausgelagert in der M5.5-Fix-Runde, damit
## crew_view.gd unter der gdlint-Grenze bleibt): Flammensaum der Brandrodung (P5),
## Orbitallaser (P9) und Nanobot-Glitzern (P10) an den Einsatzstellen.


## Setzt Flammen, Rauch, Laser und Glitzern der Ansicht [param v] für das aktuelle Bild.
static func update(v: CrewView) -> void:
	var flames: Array[Transform3D] = []
	var smoke: Array[Transform3D] = []
	var lasers: Array[Transform3D] = []
	var nano_sites: Dictionary[int, bool] = {}
	for u: CrewPlan.Unit in v.units:
		if u.site >= v.sites.size():
			continue
		var site: Vector2 = v.sites[u.site]
		var dir: Vector2 = site.normalized() if site.length() > 1.0 else Vector2(0.0, -1.0)
		var tangent: Vector2 = dir.orthogonal()
		match u.kind:
			CrewPlan.Kind.BURN:
				# Paket Q (M4): Flackern rechnet der Shader ([FireFx]); hier nur Lage mit
				# Abwechslung (Abstand, Tiefe, Größe, Drehung je Flamme), zwei Rauchsäulen.
				for k: int in CrewView.FLAMES_PER_SITE:
					var h: float = _jitter(u.site * 31 + k)
					var along: float = (
						(float(k) / float(CrewView.FLAMES_PER_SITE - 1) - 0.5) * CrewView.FLAME_SPAN
						+ (h - 0.5) * 2.2
					)
					var depth: float = CrewPlan.SITE_INSET + 1.0 + _jitter(k * 7 + 3) * 2.2
					var w: Vector2 = site + tangent * along + dir * depth
					var sc: float = 0.75 + 0.6 * _jitter(k * 13 + u.site)
					flames.append(
						Transform3D(
							Basis(Vector3.UP, h * TAU).scaled(Vector3.ONE * sc),
							v._local(w.x, v._ground(w), w.y)
						)
					)
				for k: int in 2:
					var sw: Vector2 = (
						site + dir * (9.0 + 3.0 * float(k)) + tangent * (float(k) - 0.5) * 16.0
					)
					smoke.append(
						Transform3D(
							Basis.from_scale(Vector3.ONE * (0.42 + 0.14 * float(k))),
							v._local(sw.x, v._ground(sw), sw.y)
						)
					)
			CrewPlan.Kind.LASER:
				var wander: float = (
					sin(v._time * 0.35 + float(u.index) * 2.1) * CrewView.LASER_WANDER
				)
				var lw: Vector2 = (
					site
					+ tangent * (wander + (float(u.index) - 2.0) * 18.0)
					+ dir * (CrewPlan.SITE_INSET + 3.0)
				)
				var base: Vector3 = v._local(lw.x, v._ground(lw), lw.y)
				lasers.append(
					Transform3D(Basis.from_scale(Vector3(2.2, CrewView.LASER_LENGTH, 2.2)), base)
				)
			CrewPlan.Kind.NANO:
				nano_sites[u.site] = true
	v._fill_mm(v._flame_mm, flames)
	v._fill_mm(v._smoke_mm, smoke)
	v._fill_mm(v._laser_mm, lasers)
	for i: int in v._glitter.size():
		var on: bool = nano_sites.has(i) and i < v.sites.size()
		v._glitter[i].emitting = on
		v._glitter[i].visible = on
		if on:
			var s: Vector2 = v.sites[i]
			var d: Vector2 = s.normalized() if s.length() > 1.0 else Vector2(0.0, -1.0)
			var g: Vector2 = s + d * 9.0
			v._glitter[i].position = v._local(g.x, v._ground(g) + 3.0, g.y)


## Fester Zufallswert (0..1) zu [param k] (gleiche Flamme, gleicher Platz in jedem Bild).
static func _jitter(k: int) -> float:
	var h: float = sin(float(k) * 12.9898 + 78.233) * 43758.5453
	return h - floorf(h)
