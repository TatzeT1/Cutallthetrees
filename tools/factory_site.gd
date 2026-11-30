extends SceneTree
## Werkzeug (M5.7 Holzwirtschaft Teil 3): vermisst Kandidaten für das Werksgelände östlich des
## Basislagers (`docs/HOLZWIRTSCHAFT.md` 4.2, offener Punkt „vor Teil 3 vermessen“). Je
## Kandidat (Südwest-Ecke in Weltmetern, Kante je Ausbaustufe) werden Höhenspanne, größte
## Steigung, Wasser, Überschneidung mit Flugfeld/Parkplatz/Siedlung/Lagergebäuden und der
## Rodungsrang (Statistik-Bäume, ab denen die ganze Fläche baumfrei ist) ausgegeben.
## Aufruf: godot --headless -s res://tools/factory_site.gd

const SEED: int = 20261128
## Kanten der Ausbaustufen (Felder à 2 m) aus `balance.json` factory.phases.area.
const EDGES: PackedInt32Array = [40, 64, 72]
## Kandidaten: Südwest-Ecke (Welt-x, Welt-z) des Geländes. Das Raster wächst mit der Ausbaustufe
## nach Osten (+x) und Norden (−z); die Ecke bleibt fest, weil die Werkszellen absolut liegen.
const CANDIDATES: Array[Vector2] = [
	Vector2(84.0, 44.0),
	Vector2(88.0, 40.0),
	Vector2(90.0, 44.0),
	Vector2(90.0, 30.0),
	Vector2(96.0, 36.0),
]


func _init() -> void:
	var defs: Defs = Defs.load_file()
	var conc: Concession = Concession.from_defs(defs)
	var pattern: ClearingPattern = ClearingPattern.shared(SEED, conc.pattern_target())
	var t: Terrain = Terrain.shared(SEED)
	var start: float = ClearingPattern.DENSITY * PI * ForestCells.CLEARING_RADIUS ** 2
	print("FACTORY_SITE: Betriebsgelände bis Rang %.0f (Weltbäume)" % conc.keep)
	for c: Vector2 in CANDIDATES:
		for edge: int in EDGES:
			var size: float = edge * 2.0
			_report(defs, conc, pattern, t, start, Rect2(c.x, c.y - size, size, size))
	quit()


func _report(
	defs: Defs,
	conc: Concession,
	pattern: ClearingPattern,
	t: Terrain,
	start: float,
	r: Rect2,
) -> void:
	var hmin: float = INF
	var hmax: float = -INF
	var slope: float = 0.0
	var wet: int = 0
	var blocked: int = 0
	var rank_max: float = 0.0
	var n: int = 0
	var step: float = 2.0
	var z: float = r.position.y
	while z <= r.end.y:
		var x: float = r.position.x
		while x <= r.end.x:
			var h: float = t.height(x, z)
			hmin = minf(hmin, h)
			hmax = maxf(hmax, h)
			slope = maxf(slope, t.slope_deg(x, z))
			if h < Terrain.WATER_LEVEL + 0.5:
				wet += 1
			if Fleet.on_base_pad(x, z, 4.0) or Terrain.in_settlement(x, z, 4.0):
				blocked += 1
			rank_max = maxf(rank_max, pattern.rank(Vector2(x, z)) - start)
			n += 1
			x += step
		z += step
	var stat: float = conc.stat_felled(rank_max)
	print(
		(
			(
				"FACTORY_SITE: x %.0f..%.0f z %.0f..%.0f (%.0f m): Höhe %.1f..%.1f m, Steigung "
				+ "max %.1f°, Wasser %d, belegt %d von %d, baumfrei ab %.0f Weltbäumen "
				+ "(%.0f Statistik-Bäume, Betriebsgelände %s)"
			)
			% [
				r.position.x,
				r.end.x,
				r.position.y,
				r.end.y,
				r.size.x,
				hmin,
				hmax,
				slope,
				wet,
				blocked,
				n,
				rank_max,
				stat,
				"ja" if rank_max < conc.keep else "nein",
			]
		)
	)
	if defs == null:
		return
