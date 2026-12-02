class_name CrewPlan
extends RefCounted
## Sichtbare Belegschaft (M5.5 Teil 4, Konzept 5.1–5.5). Reine Logik, keine Nodes: welche
## Crews es gibt (nach Produzentenbestand), wo sie arbeiten (Einsatzstellen an der
## Rodungsfront nahe dem Spieler, Hauptstraßen) und welchen Baum eine Einheit als Nächstes
## bearbeitet. Die Darstellung baut [code]CrewView[/code] in [code]src/world/[/code].
##
## Die Figuren **folgen** der Simulation, sie steuern sie nicht: Eine Einheit beansprucht den
## stehenden Baum mit dem kleinsten Rang im Umkreis [constant CLAIM_RADIUS] ihrer Stelle
## ([method claim]) – genau der Baum, den das Rodungsmuster als Nächstes fällt. Nichts davon
## ist balancing-relevant, alles ist deterministisch.
##
## Besetzung (Konzept 5.4, Leiter seit 2026-12-02): P1 Termiten-Trupp, P2 Specht, P3 Eichhörnchen,
## P4 Biber (Tiere mit Firmen-Ausrüstung), P5 Tagelöhner mit Axt, P6 Kettensägen-Trupps zu dritt
## (Säger, Einweiser, Träger), P7 Bulldozer, P8 Harvester und Holz-Lkw, P9 Flammensaum, P10
## Kettenrodung (zwei Bulldozer mit Schiffs-Ankerkette = ein Paar). Anzahl je Art logarithmisch im
## Bestand wie bei den Statisten ([method count]), Obergrenzen aus der Tabelle [constant KINDS].

## Arten von Einheiten.
enum Kind {
	TERMITE,
	WOODPECKER,
	SQUIRREL,
	BEAVER,
	LABORER,
	SAWYER,
	SPOTTER,
	CARRIER,
	BULLDOZER,
	HARVESTER,
	TRUCK,
	BURN,
	CHAIN,
}
## Darstellungs-Stufe nach Front-Tempo (Konzept 5.2).
enum Band { HAND, MACHINES, FIRE, CHAINS }

## Je Art: Produzent, Höchstzahl, Einheiten je Verdopplung des Bestands, Stufe (Band),
## beansprucht Bäume, Ort (front/road/effect), Skelett-Figur.
const KINDS: Dictionary[Kind, Dictionary] = {
	Kind.TERMITE:
	{"producer": "p1", "cap": 4, "per": 1.0, "band": Band.HAND, "claims": true, "at": "front"},
	Kind.WOODPECKER:
	{"producer": "p2", "cap": 4, "per": 1.0, "band": Band.HAND, "claims": true, "at": "front"},
	Kind.SQUIRREL:
	{"producer": "p3", "cap": 5, "per": 1.1, "band": Band.HAND, "claims": true, "at": "front"},
	Kind.BEAVER:
	{"producer": "p4", "cap": 5, "per": 1.1, "band": Band.HAND, "claims": true, "at": "front"},
	Kind.LABORER:
	{"producer": "p5", "cap": 8, "per": 1.6, "band": Band.HAND, "claims": true, "at": "front"},
	Kind.SAWYER:
	{"producer": "p6", "cap": 3, "per": 0.9, "band": Band.HAND, "claims": true, "at": "front"},
	Kind.SPOTTER:
	{"producer": "p6", "cap": 3, "per": 0.9, "band": Band.HAND, "claims": false, "at": "front"},
	Kind.CARRIER:
	{"producer": "p6", "cap": 3, "per": 0.9, "band": Band.HAND, "claims": false, "at": "front"},
	Kind.BULLDOZER:
	{"producer": "p7", "cap": 6, "per": 1.2, "band": Band.MACHINES, "claims": true, "at": "front"},
	Kind.HARVESTER:
	{"producer": "p8", "cap": 6, "per": 1.2, "band": Band.MACHINES, "claims": true, "at": "front"},
	Kind.TRUCK:
	{"producer": "p8", "cap": 12, "per": 1.6, "band": Band.MACHINES, "claims": false, "at": "road"},
	Kind.BURN:
	{"producer": "p9", "cap": 3, "per": 1.0, "band": Band.FIRE, "claims": false, "at": "effect"},
	Kind.CHAIN:
	{"producer": "p10", "cap": 3, "per": 1.0, "band": Band.CHAINS, "claims": true, "at": "front"},
}
## Tiere (Skelett-Modelle aus `assets/models/animals/`) und Menschen: Arten mit Skelett-Figuren.
const ANIMALS: Array[Kind] = [Kind.TERMITE, Kind.WOODPECKER, Kind.SQUIRREL, Kind.BEAVER]
const SKELETAL: Array[Kind] = [
	Kind.TERMITE,
	Kind.WOODPECKER,
	Kind.SQUIRREL,
	Kind.BEAVER,
	Kind.LABORER,
	Kind.SAWYER,
	Kind.SPOTTER,
	Kind.CARRIER,
]
## Darstellungsgröße der Tiere (Faktor auf das Modell, das schon leicht überzeichnet ist) und
## Abstand (m, Modellraum) der Stammoberfläche vom Ursprung bei „work“ (Manifest `work_target`).
const ANIMAL_SCALE: Dictionary[Kind, float] = {
	Kind.TERMITE: 2.0, Kind.WOODPECKER: 2.4, Kind.SQUIRREL: 2.0, Kind.BEAVER: 1.4
}
const ANIMAL_REACH: Dictionary[Kind, float] = {
	Kind.TERMITE: 0.284, Kind.WOODPECKER: 0.166, Kind.SQUIRREL: 0.102, Kind.BEAVER: 0.285
}
## Die Tiere haben es eilig (Firmenvorgabe): Faktor auf Gehtempo und Schrittanimation.
const ANIMAL_PACE: float = 1.5
## Gehtempo (m/s, Modellraum) der `walk`-Action je Tier (Manifest `speed_mps`); in der Welt
## läuft das Tier mit diesem Wert mal [constant ANIMAL_SCALE], dann rutschen die Füße nicht.
const ANIMAL_WALK_MPS: Dictionary[Kind, float] = {
	Kind.TERMITE: 0.4, Kind.WOODPECKER: 0.5, Kind.SQUIRREL: 1.2, Kind.BEAVER: 0.6
}
## Einsatzstellen: Anzahl, Abstand entlang der Front (m) und Abstand hinter der Waldkante.
const SITE_COUNT: int = 3
const SITE_SPACING: float = 28.0
const SITE_INSET: float = 4.0
## Einsatzstellen bleiben, bis sich der Spieler so weit (m, entlang der Front) von ihnen
## entfernt hat (Playtest-Runde 2, A2: vorher wanderten sie alle 10 m mit, und die Crews fuhren
## quer durch die Welt hinterher). Springt eine Stelle weiter als [constant SITE_JUMP_M], wird ihre
## Belegschaft dorthin versetzt statt zu fahren.
const SITE_KEEP_M: float = 220.0
const SITE_JUMP_M: float = 70.0
## Umkreis (m), in dem eine Einheit ihren nächsten Baum sucht, und Abstand der Rand-Prüfung.
const CLAIM_RADIUS: float = 40.0
## Größter Suchradius, wenn im Normalradius kein Baum steht (Start-Lichtung).
const CLAIM_MAX_M: float = 100.0
const EDGE_CHECK: float = 3.5
## Animationsbudget (Konzept 5.5): volle Animation bis 60 m, ab 30 m jedes zweite Bild,
## Figuren bis 220 m, Maschinen bis 1,5 km, höchstens 32 Skelette (Tiere sind klein und billig).
const FULL_ANIM_RANGE: float = 30.0
const HALF_ANIM_RANGE: float = 60.0
const FIGURE_RANGE: float = 220.0
const MACHINE_RANGE: float = 1500.0
const SKELETON_BUDGET: int = 32
## Front-Tempo (m/s) an den Grenzen der Darstellungs-Stufen.
const BAND_LIMITS: PackedFloat64Array = [0.3, 5.0, 50.0]
## Lkw: Tempo (m/s) und Strecke auf der Hauptstraße (Anteil von ρ, mindestens …/höchstens m).
## Höchstzahl sichtbarer angeheuerter Lkw (B5).
const HAULER_MAX_SHOWN: int = 12
const TRUCK_SPEED: float = 11.0
const ROAD_FROM: float = 0.35
const ROAD_TO: float = 1.5
const ROAD_MIN_M: float = 25.0
const ROAD_MAX_SPAN_M: float = 1400.0
## Fahrspur neben der Straßenmitte (m); an den Enden der Strecke (Annahme, Wendepunkt) läuft
## sie über so viele Meter auf die Mitte zu.
const LANE_OFFSET: float = 2.2
const LANE_FADE_M: float = 12.0
## Wegsuche der Lkw zwischen Annahme, Tor und Straße: Rasterweite (m) und Suchgrenze.
const TRUCK_ROUTE_CELL: float = 1.5
const TRUCK_ROUTE_EXPAND: int = 14000
## Grundrichtung (θ, wie MachineExtras): Blick der Start-Kamera nach −Z.
const VIEW_THETA: float = -PI * 0.5


## Eine Einheit: Art, laufende Nummer innerhalb der Art, Einsatzstelle (Index) bzw. Straße.
class Unit:
	extends RefCounted
	var kind: Kind = Kind.LABORER
	var index: int = 0
	var site: int = 0

	## Stabile Kennung (Art und Nummer), damit die Darstellung ihren Zustand behält.
	func id() -> int:
		return int(kind) * 1000 + index


## Bestand eines Produzenten (gekauft + erzeugt), wie bei den Statisten.
static func owned_units(state: GameState, producer_id: String) -> float:
	return MachineExtras.owned_units(state, producer_id)


## Front-Tempo (m/s): so schnell wandert die Rodungsfront bei [param rate] Bäumen/s und
## Rodungsradius [param rho] nach außen.
static func front_speed(rate: float, rho: float) -> float:
	if not (rho > 0.0) or is_inf(rho) or not (rate > 0.0):
		return 0.0
	return rate / (ClearingPattern.DENSITY * TAU * rho)


## Darstellungs-Stufe zum Front-Tempo [param v] (m/s).
static func band_for(v: float) -> Band:
	for i: int in BAND_LIMITS.size():
		if v < BAND_LIMITS[i]:
			return i as Band
	return Band.CHAINS


## Anzahl Einheiten der Art [param kind] bei [param owned] Einheiten des Produzenten und der
## Darstellungs-Stufe [param band]: logarithmisch, ab der ersten Einheit mindestens 1. Arten
## unterhalb der aktuellen Stufe bleiben als Beiwerk (je Stufe darunter halbiert).
static func count(kind: Kind, owned: float, band: Band = Band.HAND) -> int:
	var d: Dictionary = KINDS[kind]
	if not owned >= 1.0:
		return 0
	var cap: int = d["cap"] as int
	var n: int = floori((d["per"] as float) * log(1.0 + owned) / log(2.0) + 0.5)
	n = clampi(n, 1, cap)
	var below: int = maxi(int(band) - int(d["band"] as int), 0)
	if below > 0:
		n = maxi(n >> below, 1)
	return n


## Alle Einheiten für den Spielstand [param state] bei Rate [param rate] und Rodungsradius
## [param rho], verteilt auf [param site_count] Einsatzstellen (Reihenfolge stabil).
static func plan(
	state: GameState, rate: float, rho: float, site_count: int = SITE_COUNT
) -> Array[Unit]:
	var out: Array[Unit] = []
	if state == null:
		return out
	var band: Band = band_for(front_speed(rate, rho))
	var n_sites: int = maxi(site_count, 1)
	for k: Kind in KINDS.keys():
		var n: int = count(k, owned_units(state, KINDS[k]["producer"] as String), band)
		if k == Kind.TRUCK:
			# Holz-Lkw gibt es nur noch, wenn Lkw angeheuert sind (B5, FORTSCHRITT 6.4).
			n = mini(n, mini(state.progress.piles.crews.get("truck", 0) as int, HAULER_MAX_SHOWN))
		for i: int in n:
			var u: Unit = Unit.new()
			u.kind = k
			u.index = i
			# Trupps (P2) arbeiten zusammen: Säger, Einweiser und Träger desselben Index teilen
			# sich die Stelle.
			u.site = i % n_sites
			out.append(u)
	return out


## Zahl der Einheiten je Art in [param units].
static func tally(units: Array[Unit]) -> Dictionary[Kind, int]:
	var out: Dictionary[Kind, int] = {}
	for u: Unit in units:
		out[u.kind] = out.get(u.kind, 0) + 1
	return out


## Einsatzstellen (Welt-x/z) auf der Rodungsfront nahe dem Spieler bei ([param px],
## [param pz]): die erste in seiner Richtung vom Ursprung, weitere abwechselnd links und rechts
## im Abstand [constant SITE_SPACING]; knapp hinter der Waldkante auf gerodetem, trockenem
## Boden. [param terrain] darf null sein (eben).
static func sites(
	pattern: ClearingPattern,
	terrain: Terrain,
	rho: float,
	px: float,
	pz: float,
	n: int = SITE_COUNT
) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if pattern == null or not (rho > 0.0) or is_inf(rho):
		return out
	var theta: float = atan2(pz, px) if px * px + pz * pz > 1.0 else VIEW_THETA
	var step: float = SITE_SPACING / maxf(rho, SITE_SPACING)
	var k: int = 0
	var tries: int = 0
	while out.size() < n and tries < n * 12:
		var slot: float = ceilf(k * 0.5) * (1.0 if k % 2 == 1 else -1.0)
		k += 1
		tries += 1
		var th: float = theta + slot * step
		var edge: Vector2 = MachineExtras.front_point(pattern, th, rho)
		if not pattern.is_forest_land(edge):
			continue
		var r: float = edge.length()
		var p: Vector2 = edge * (maxf(r - SITE_INSET, 0.0) / maxf(r, 1e-6))
		if (
			terrain != null
			and (terrain.water_depth(p.x, p.y) > 0.05 or terrain.slope_deg(p.x, p.y) > 30.0)
		):
			continue
		if not _open_behind(pattern, p, rho):
			continue
		out.append(p)
	return out


## Richtung (θ) des Spielers bei ([param px], [param pz]) vom Ursprung; in der Mitte
## [constant VIEW_THETA].
static func anchor_for(px: float, pz: float) -> float:
	return atan2(pz, px) if px * px + pz * pz > 1.0 else VIEW_THETA


## true, wenn die Einsatzstellen am Anker [param anchor] (θ) bleiben dürfen: Der Spieler bei
## ([param px], [param pz]) ist entlang der Front (Radius [param rho]) höchstens
## [constant SITE_KEEP_M] davon entfernt. NAN = noch kein Anker.
static func keep_anchor(anchor: float, px: float, pz: float, rho: float) -> bool:
	if is_nan(anchor):
		return false
	var arc: float = absf(wrapf(anchor_for(px, pz) - anchor, -PI, PI)) * maxf(rho, 1.0)
	return arc <= SITE_KEEP_M


## Ordnet neue Einsatzstellen [param fresh] den bisherigen [param old] zu (gleicher Index =
## nächste Stelle), damit eine Crew nach einer kleinen Verschiebung an ihrer Stelle bleibt.
## Übrige neue Stellen hängen hinten an; fehlen welche, wird die Liste kürzer.
static func match_sites(old: Array[Vector2], fresh: Array[Vector2]) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var used: Array[bool] = []
	used.resize(fresh.size())
	used.fill(false)
	for o: Vector2 in old:
		var best: int = -1
		for j: int in fresh.size():
			if not used[j] and (best < 0 or o.distance_to(fresh[j]) < o.distance_to(fresh[best])):
				best = j
		if best < 0:
			break
		used[best] = true
		out.append(fresh[best])
	for j: int in fresh.size():
		if not used[j]:
			out.append(fresh[j])
	return out


## true, wenn hinter und neben [param p] gerodet ist (keine Waldtasche an einer Seitenstraße,
## in der die Crew zwischen stehenden Bäumen verschwände).
static func _open_behind(pattern: ClearingPattern, p: Vector2, rho: float) -> bool:
	var dir: Vector2 = p.normalized() if p.length() > 1.0 else Vector2(0.0, -1.0)
	var side: Vector2 = dir.orthogonal()
	for q: Vector2 in [p - dir * 10.0, p - dir * 4.0 + side * 7.0, p - dir * 4.0 - side * 7.0]:
		if pattern.effective_radius(q) >= rho:
			return false
	return true


## Der stehende Baum mit dem kleinsten Rang im Umkreis [param radius] um ([param wx],
## [param wz]), der nicht in [param taken] (Zellen-Schlüssel) steht und am Waldrand liegt
## (3,5 m zur Stelle hin ist gerodet). Stehend = Rang ≥
## [param felled_eff] und nicht von Hand gefällt. null, wenn keiner da ist.
## [param pick] > 1 (Playtest-Runde 2, A2): unter den [param pick] Bäumen mit den kleinsten
## Rängen der, der [param near] am nächsten steht (Maschinen pendeln sonst die Front entlang).
static func claim(
	cells: ForestCells,
	hand: HandFelled,
	felled_eff: float,
	wx: float,
	wz: float,
	radius: float,
	taken: Dictionary[int, bool],
	pick: int = 1,
	near: Vector2 = Vector2(INF, INF),
	cache: ClaimCache = null
) -> ForestCells.TreeInfo:
	if cells == null:
		return null
	var center: Vector2 = Vector2(wx, wz)
	var free: Callable = func(t: ForestCells.TreeInfo) -> bool:
		if t.rank < felled_eff or taken.has(t.key()):
			return false
		return hand == null or not hand.is_felled(t.key(), t.wx, t.wz)
	# Nur Bäume am Rand: 3,5 m Richtung Einsatzstelle ist schon gerodet (die Crew erreicht
	# den Baum von der Rodung aus, nicht quer durch eine Waldtasche).
	var standing: Callable = func(t: ForestCells.TreeInfo) -> bool:
		if not free.call(t):
			return false
		var at: Vector2 = Vector2(t.wx, t.wz)
		var q: Vector2 = at + (center - at).normalized() * EDGE_CHECK
		return cells.pattern.rank(q) < felled_eff
	var n: int = maxi(pick, 1)
	var best: Array[ForestCells.TreeInfo] = []
	# Liegt der erste Wald weiter weg als der Suchradius (kahle Start-Lichtung, kleine Tiere mit
	# 22 m), wächst der Radius schrittweise bis [constant CLAIM_MAX_M]: Die Crew geht zum
	# nächsten Wald statt im Kreis zu stehen (Playtest: Termiten-Trupp P1 am Spielstart).
	var r: float = radius
	while best.is_empty():
		best = _best(cells, cache, wx, wz, r, felled_eff, n, standing)
		if best.is_empty():
			# Perf-Runde (Crews standen am Spielbeginn untätig): Liegt der erste Wald weiter als
			# 3,5 m hinter der Rodung (Start-Lichtung ohne Bäume), gibt es keinen „Randbaum“.
			# Dann zählen die stehenden Bäume mit dem kleinsten Rang selbst als Rand.
			best = _best(cells, cache, wx, wz, r, felled_eff, n, free)
		if not best.is_empty() or r >= CLAIM_MAX_M:
			break
		r = minf(r * 2.0, CLAIM_MAX_M)
	if best.is_empty():
		return null
	if n == 1 or near.x == INF:
		return best[0]
	var out: ForestCells.TreeInfo = best[0]
	for t: ForestCells.TreeInfo in best:
		if (
			Vector2(t.wx, t.wz).distance_squared_to(near)
			< Vector2(out.wx, out.wz).distance_squared_to(near)
		):
			out = t
	return out


## Die ersten [param n] Bäume (kleinster Rang) im Kreis, für die [param usable] gilt; mit
## Zwischenspeicher [param cache] oder (null) direkt über die Zellen.
static func _best(
	cells: ForestCells,
	cache: ClaimCache,
	wx: float,
	wz: float,
	radius: float,
	felled_eff: float,
	n: int,
	usable: Callable
) -> Array[ForestCells.TreeInfo]:
	if cache != null:
		# Paket P: Liste je Einsatzstelle einmal berechnet statt ~600 Zellen je Aufruf.
		return cache.pick(cells, wx, wz, radius, felled_eff, n, usable)
	var best: Array[ForestCells.TreeInfo] = []
	for t: ForestCells.TreeInfo in cells.trees_in_radius(wx, wz, radius, usable):
		var k: int = best.size()
		while k > 0 and t.rank < best[k - 1].rank:
			k -= 1
		if k < n:
			best.insert(k, t)
			if best.size() > n:
				best.resize(n)
	return best


## Lkw auf der Hauptstraße [param spoke] (Winkel θ): Position (x, z) und Kurs (rad, wie
## rotation.y) zur Zeit [param t] (s). Pendelt zwischen Lager und Front; [param phase] (0..1)
## verteilt die Lkw entlang der Strecke, ungerade Phasen fahren auf der Gegenspur.
static func road_pose(
	spoke: float, rho: float, t: float, phase: float, outbound: bool, limit: float = INF
) -> Vector3:
	var r1: float = 0.0
	var r0: float = maxf(rho * ROAD_FROM, ROAD_MIN_M)
	r1 = maxf(minf(rho * ROAD_TO, r0 + ROAD_MAX_SPAN_M), r0 + 10.0)
	# Die Straße endet vor Wasser und Bergen ([param limit], [member ClearingPattern.spoke_len]).
	r1 = minf(r1, limit)
	r0 = minf(r0, r1 - 10.0)
	var span: float = r1 - r0
	var period: float = 2.0 * span / TRUCK_SPEED
	var u: float = fposmod(t / period + phase, 1.0)
	var going_out: bool = u < 0.5
	var along: float = (u * 2.0) if going_out else (2.0 - u * 2.0)
	var r: float = r0 + span * along
	var dir: Vector2 = Vector2(cos(spoke), sin(spoke))
	var side: Vector2 = (
		Vector2(-dir.y, dir.x) * (LANE_OFFSET if going_out == outbound else -LANE_OFFSET)
	)
	var p: Vector2 = dir * r + side
	var heading_dir: Vector2 = dir if going_out else -dir
	return Vector3(p.x, p.y, atan2(-heading_dir.x, -heading_dir.y))


## Strecke der Holz-Lkw (M5.7 Teil 3, `docs/HOLZWIRTSCHAFT.md` 7.4) als Punktfolge (Welt-x/z):
## Gibt es Holzannahmen ([param depots], [FactoryVisual.intake_points]), beginnt sie am Parkplatz
## der Annahme, die dem Straßenanfang am nächsten liegt, fährt gerade zur Ausfahrt
## ([param exits], gleiche Reihenfolge) und über das Werkstor [param gate] auf die Hauptstraße
## [param spoke] bis zur Front; sonst wie [method road_pose] vom Lager zur Front.
## [param passable] (`func(p: Vector2) -> bool`, z. B. [CrewNav]): Ausfahrt → Tor → Straße
## führen dann um Maschinen, Zaun und Gebäude herum ([CrewRoute]); ohne gerade Linien.
static func truck_route(
	spoke: float,
	rho: float,
	depots: PackedVector2Array,
	gate: Vector2,
	exits: PackedVector2Array = PackedVector2Array(),
	passable: Callable = Callable(),
	limit: float = INF
) -> PackedVector2Array:
	var r0: float = maxf(rho * ROAD_FROM, ROAD_MIN_M)
	var r1: float = maxf(minf(rho * ROAD_TO, r0 + ROAD_MAX_SPAN_M), r0 + 10.0)
	# Die Straße endet vor Wasser und Bergen ([param limit], [member ClearingPattern.spoke_len]).
	r1 = minf(r1, limit)
	r0 = minf(r0, r1 - 10.0)
	var dir: Vector2 = Vector2(cos(spoke), sin(spoke))
	var out: PackedVector2Array = []
	if not depots.is_empty():
		var start: Vector2 = dir * r0
		var best: int = 0
		for k: int in depots.size():
			if depots[k].distance_squared_to(start) < depots[best].distance_squared_to(start):
				best = k
		out.append(depots[best])
		var at: Vector2 = depots[best]
		if best < exits.size():
			at = exits[best]
			out.append(at)
		for goal: Vector2 in [gate, dir * r0]:
			var leg: PackedVector2Array = PackedVector2Array([goal])
			if passable.is_valid():
				leg = CrewRoute.find(at, goal, passable, TRUCK_ROUTE_CELL, TRUCK_ROUTE_EXPAND)
				if leg.is_empty():
					leg = PackedVector2Array([goal])
			out.append_array(leg)
			at = goal
	else:
		out.append(dir * r0)
	if out[out.size() - 1].distance_to(dir * r0) > 1e-3:
		out.append(dir * r0)
	out.append(dir * r1)
	return out


## Lkw auf der Strecke [param route] ([method truck_route]) zur Zeit [param t]: Position (x, z)
## und Kurs (rad, wie rotation.y). Pendelt mit [constant TRUCK_SPEED] vom ersten zum letzten
## Punkt und zurück; [param phase] und [param outbound] wie bei [method road_pose]. Kurven
## werden überblendet ([method CrewRoute.sample]); an beiden Enden läuft die Fahrspur auf die
## Mitte zu (der Lkw parkt mittig an der Annahme).
static func route_pose(
	route: PackedVector2Array, t: float, phase: float, outbound: bool
) -> Vector3:
	if route.size() < 2:
		return Vector3(route[0].x, route[0].y, 0.0) if route.size() == 1 else Vector3.ZERO
	var total: float = maxf(CrewRoute.route_length(route), 1.0)
	var u: float = fposmod(t / (2.0 * total / TRUCK_SPEED) + phase, 1.0)
	var going_out: bool = u < 0.5
	var along: float = total * ((u * 2.0) if going_out else (2.0 - u * 2.0))
	var smp: Vector4 = CrewRoute.sample(route, along)
	var dir: Vector2 = Vector2(smp.z, smp.w)
	var fade: float = clampf(minf(along, total - along) / LANE_FADE_M, 0.0, 1.0)
	var lane: float = LANE_OFFSET * smoothstep(0.0, 1.0, fade)
	var side: Vector2 = Vector2(-dir.y, dir.x) * (lane if going_out == outbound else -lane)
	var p: Vector2 = Vector2(smp.x, smp.y) + side
	var heading_dir: Vector2 = dir if going_out else -dir
	return Vector3(p.x, p.y, atan2(-heading_dir.x, -heading_dir.y))


## Hauptstraße (Winkel), die dem Spieler bei ([param px], [param pz]) am nächsten liegt.
static func nearest_spoke(pattern: ClearingPattern, px: float, pz: float) -> float:
	if pattern == null or pattern.spoke_angles.is_empty():
		return VIEW_THETA
	var theta: float = atan2(pz, px) if px * px + pz * pz > 1.0 else VIEW_THETA
	var best: float = pattern.spoke_angles[0]
	for a: float in pattern.spoke_angles:
		if absf(wrapf(a - theta, -PI, PI)) < absf(wrapf(best - theta, -PI, PI)):
			best = a
	return best


## Wie oft (jedes n-te Bild) eine Figur im Abstand [param dist] (m) animiert wird; 0 = gar
## nicht sichtbar (Animationsbudget, Konzept 5.5). [param stop_motion] (Grafik „Niedrig“,
## M5.5 Teil 6): jenseits [constant FULL_ANIM_RANGE] nur jedes vierte Bild.
static func anim_stride(dist: float, stop_motion: bool = false) -> int:
	if dist <= FULL_ANIM_RANGE:
		return 1
	if dist <= HALF_ANIM_RANGE and not stop_motion:
		return 2
	if dist <= FIGURE_RANGE:
		return 4
	return 0


## true, wenn die Art Skelett-Figuren nutzt.
static func is_skeletal(kind: Kind) -> bool:
	return kind in SKELETAL


## Abstand (m) der Stammoberfläche vom Ursprung eines Tiers bei der Arbeit (skaliert).
static func reach_of(kind: Kind) -> float:
	return ANIMAL_REACH.get(kind, 0.0) * ANIMAL_SCALE.get(kind, 1.0)


## Gehtempo (m/s) eines Tiers in der Welt (skaliert, mit [constant ANIMAL_PACE]).
static func walk_speed_of(kind: Kind) -> float:
	return ANIMAL_WALK_MPS.get(kind, 1.0) * ANIMAL_SCALE.get(kind, 1.0) * ANIMAL_PACE


## true, wenn die Art ein Tier ist (Modelle aus `assets/models/animals/`).
static func is_animal(kind: Kind) -> bool:
	return kind in ANIMALS
