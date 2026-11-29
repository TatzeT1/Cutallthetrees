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
				for k: int in CrewView.FLAMES_PER_SITE:
					var along: float = (
						(float(k) / float(CrewView.FLAMES_PER_SITE - 1) - 0.5) * CrewView.FLAME_SPAN
					)
					var w: Vector2 = site + tangent * along + dir * (CrewPlan.SITE_INSET + 1.5)
					var flick: float = 0.8 + 0.35 * sin(v._time * 9.0 + float(k) * 1.7)
					var sc: Vector3 = Vector3(1.0, flick, 1.0) * (0.9 + 0.25 * float(k % 3))
					flames.append(
						Transform3D(
							Basis(Vector3.UP, float(k)).scaled(sc), v._local(w.x, v._ground(w), w.y)
						)
					)
				var sw: Vector2 = site + dir * 10.0
				smoke.append(
					Transform3D(
						Basis.from_scale(Vector3.ONE * 0.45), v._local(sw.x, v._ground(sw), sw.y)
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
