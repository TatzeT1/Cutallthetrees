class_name ClearingPattern
extends RefCounted
## Rodungsmuster in Weltkoordinaten (Plan 3.4, M3 Teil B). Reine Logik, keine Nodes.
##
## Die Welt ist maßstabsgetreu (Plan 1.3: 70.000 Bäume je km², 1 Baum ≈ 14,3 m²) und um den
## Ursprung zentriert. Jeder Bodenpunkt p hat einen **wirksamen Radius** r_eff(p): Er ist
## gerodet, sobald der Rodungsradius ρ(gefällt) größer ist. Damit ist der ganze Wald eine
## reine Funktion von (gefällt, seed), in jeder Größenordnung gleich: Einzelbäume,
## Baumgruppen-Kacheln und das Kronendach im Boden-Shader fragen dasselbe Feld ab.
##
##   r_eff(p)  = |p| / g(θ, |p|)
##   g         = Umriss(θ) · Wellen(θ, ln r) · (1 + max(Straße, Seitenstraße))
##
## - **Von der Mitte nach außen**, ungefähr kreisförmig mit unregelmäßigem Rand (Wellen im
##   log-polaren Raum: jede Stufe sieht aus wie die vorige, vergrößert).
## - **Fischgräte:** [constant SPOKES] Hauptstraßen laufen der Front voraus (bis
##   1 + [constant SPOKE_GAIN] mal so weit), von ihnen zweigen in logarithmischen Abständen
##   Seitenstraßen ab, die von der Straße aus nach außen gerodet werden.
## - **Amazonas-Umriss (stilisiert):** Auf großer Skala geht die Form in den Umriss über;
##   Details verschwinden zum Rand hin, sodass bei gefällt = Ziel genau die Waldfläche
##   innerhalb des Umrisses gerodet ist. Außerhalb steht nie Wald (Savanne, Anden, Meer).
##
## Fläche ↔ gefällt: Die gerodete Fläche zu einem ρ wird einmalig numerisch integriert
## (log-polares Gitter, [constant AREA_THETA] × [constant AREA_RINGS] Stützstellen) und als
## monotone Tabelle gespeichert; gefällt = Ziel · Fläche(ρ) / Waldfläche. So stimmt die
## Dichte überall (± Quadraturfehler von wenigen Prozent), und bei gefällt = Ziel ist alles
## gerodet. Die Rechnung für Einzelbäume ist trotzdem exakt, weil sie nach r_eff sortiert
## und genau `gefällt` Ränge fällt ([ForestLayout]).
##
## Der Boden-Shader (ForestRenderer) rechnet dieselbe Formel auf der GPU; alle Parameter
## kommen über [method shader_params] von hier.

## Länge (m) einer unbegrenzten Hauptstraße im Shader (Gleitkomma statt INF).
const SPOKE_LEN_OPEN: float = 1.0e7
## Auslauf (m) einer Hauptstraße vor ihrem Ende.
const SPOKE_END_FADE: float = 80.0
## Bäume je m² (Plan 1.3).
const DENSITY: float = 0.07
const SPOKES: int = 5
## Hauptstraßen: Vorsprung (Faktor − 1) und halbe Breite des Korridors relativ zu r.
const SPOKE_GAIN: float = 0.85
const SPOKE_HALF_WIDTH: float = 0.022
## Seitenstraßen (Fischgräte): Abstand (logarithmisch, ln 1,12), Vorsprung, halbe Breite
## relativ zur Entfernung der Abzweigung, Länge relativ zur Entfernung.
const BRANCH_STEP: float = 0.11333
const BRANCH_GAIN: float = 0.7
const BRANCH_HALF_WIDTH: float = 0.016
const BRANCH_LENGTH: float = 0.5
## Wellen des Rodungsrands: Amplitude, Winkelfrequenz, Frequenz in ln r.
const WAVES: Array[Vector3] = [
	Vector3(0.09, 3.0, 0.8), Vector3(0.06, 5.0, -1.6), Vector3(0.035, 11.0, 2.4)
]
## Umriss: Harmonische (Amplitude, Ordnung, Phase); x = Osten, z = Süden. Seit der kompakten
## Welt (M5.5b Teil 3) ein flacher, unregelmäßiger Talkessel statt des Amazonas-Umrisses: der
## Rand bleibt innerhalb von ±12 % des mittleren Radius, damit der Bergkranz des Geländes
## ([Terrain]) ihn überall umschließt.
const OUTLINE: Array[Vector3] = [
	Vector3(0.05, 2.0, 0.15),
	Vector3(0.035, 3.0, 0.9),
	Vector3(0.02, 5.0, 2.1),
	Vector3(0.012, 7.0, 0.4),
	Vector3(0.0, 9.0, 0.0),
]
## Größte relative Auslenkung des Umrisses (Summe der Amplituden, vor der Normierung).
const OUTLINE_MAX: float = 0.117
## Ab diesem Anteil von R_A verschwinden Straßen und Wellen, ab [constant DETAIL_FADE_END]
## gilt nur noch der Umriss.
const DETAIL_FADE_START: float = 0.3
const DETAIL_FADE_END: float = 0.85
## Wellen und Straßen blenden erst zwischen diesen Radien (m) ein (Paket Q, M1): Ihre Terme
## laufen in log(r); zur Mitte hin drängten sich die Zweigstraßen zu Ringen und die Speichen zu
## Säulen, die der Boden-Shader als helle Streifen und grüne „Glas-Säulen“ um den Startpunkt
## zeichnete. Innen ist die Lichtung deshalb ein glatter Kreis.
const NEAR_FADE_START: float = 40.0
const NEAR_FADE_END: float = 160.0
## Der Umriss blendet zwischen diesen Anteilen von R_A ein (logarithmisch).
const OUTLINE_BLEND_START: float = 0.004
const OUTLINE_BLEND_END: float = 0.4
## Stützstellen der Flächen-Tabelle.
const AREA_THETA: int = 240
const AREA_RINGS: int = 360
const AREA_R_MIN: float = 0.3
const TABLE_KNOTS: int = 1024

static var _cache: Dictionary[String, ClearingPattern] = {}

var seed_value: int = 0
var target_trees: float = 0.0
## Radius eines Kreises mit der Waldfläche des Umrisses (m).
var amazon_radius: float = 0.0
var spoke_angles: PackedFloat64Array = PackedFloat64Array()
var branch_phases: PackedFloat64Array = PackedFloat64Array()
## Länge (m) jeder Hauptstraße: mit der Blender-Karte endet sie vor Fluss, Lagune und Tafelberg
## ([method TerrainMap.road_limit]); sonst unbegrenzt (INF).
var spoke_len: PackedFloat64Array = PackedFloat64Array()
var wave_phases: PackedFloat64Array = PackedFloat64Array()
## Normierung des Umrisses (Mittel von o² = 1).
var outline_norm: float = 1.0
## Größter wirksamer Radius im Wald: ab hier ist alles gerodet.
var max_effective_radius: float = 0.0
var _knot_log_rho: PackedFloat64Array = PackedFloat64Array()
var _knot_felled: PackedFloat64Array = PackedFloat64Array()


## Länge (m) der Hauptstraße mit dem Winkel [param spoke] ([member spoke_len]); INF, wenn keine
## Straße diesen Winkel hat (Formel-Gelände: unbegrenzt).
func road_length(spoke: float) -> float:
	for k: int in spoke_angles.size():
		if absf(wrapf(spoke_angles[k] - spoke, -PI, PI)) < 1e-6:
			return spoke_len[k]
	return INF


## Muster für [param p_seed] und das Ziel [param p_target] (Bäume im ganzen Wald). Die
## Flächen-Tabelle wird beim ersten Mal berechnet; [method shared] hält sie vor.
func _init(p_seed: int = 0, p_target: float = 3.9e11) -> void:
	seed_value = p_seed
	target_trees = maxf(p_target, 1.0)
	amazon_radius = sqrt(target_trees / DENSITY / PI)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["clearing", p_seed])
	# Die Grundrichtung der Ego-Kamera (−z, θ = −90°) liegt zwischen zwei Straßen, damit aus
	# der Höhe beide schräg im Bild liegen statt eine genau in Blickrichtung.
	var base: float = -PI * 0.5 + PI / SPOKES + rng.randf_range(-0.12, 0.12)
	var fixed: PackedFloat64Array = map_spokes()
	for k: int in SPOKES:
		var angle: float = wrapf(base + TAU * k / SPOKES + rng.randf_range(-0.15, 0.15), -PI, PI)
		if not fixed.is_empty():
			angle = fixed[k]
		spoke_angles.append(angle)
		branch_phases.append(rng.randf() * BRANCH_STEP)
		spoke_len.append(INF if fixed.is_empty() else TerrainMap.shared().road_limit(angle))
	for w: int in WAVES.size():
		wave_phases.append(rng.randf() * TAU)
	var sum: float = 0.0
	for i: int in 720:
		var o: float = _outline_raw(TAU * i / 720.0)
		sum += o * o
	outline_norm = 1.0 / sqrt(sum / 720.0)
	_build_table()


## Winkel der Hauptstraßen für [param p_seed] ohne die Flächen-Tabelle (gleiche Zufallsfolge wie
## [method _init]); das Gelände legt danach den Nebenfluss zwischen zwei Straßen
## ([Tributary], Playtest-Runde 2, Paket W2).
static func spoke_angles_for(p_seed: int) -> PackedFloat64Array:
	var fixed: PackedFloat64Array = map_spokes()
	if not fixed.is_empty():
		return fixed
	var out: PackedFloat64Array = PackedFloat64Array()
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["clearing", p_seed])
	var base: float = -PI * 0.5 + PI / SPOKES + rng.randf_range(-0.12, 0.12)
	for k: int in SPOKES:
		out.append(wrapf(base + TAU * k / SPOKES + rng.randf_range(-0.15, 0.15), -PI, PI))
		rng.randf()
	return out


## Winkel der Hauptstraßen aus den Straßen-Korridoren der Blender-Karte (M5.13); leer, wenn das
## Gelände aus der Formel kommt (Tests, fehlende Karte). Deterministisch: nur Manifest und
## Höhenkarte.
static func map_spokes() -> PackedFloat64Array:
	if not Terrain.use_map:
		return PackedFloat64Array()
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		return PackedFloat64Array()
	var out: PackedFloat64Array = map.road_spokes()
	return out if out.size() == SPOKES else PackedFloat64Array()


## Gemeinsame Instanz je (seed, Ziel), damit die Tabelle nur einmal entsteht.
static func shared(p_seed: int, p_target: float) -> ClearingPattern:
	var key: String = "%d:%s:%d" % [p_seed, p_target, 0 if map_spokes().is_empty() else 1]
	if not _cache.has(key):
		_cache[key] = ClearingPattern.new(p_seed, p_target)
	return _cache[key]


## Umriss-Faktor o(θ) (Mittel von o² = 1); Waldgrenze bei R_A · o(θ).
func outline(theta: float) -> float:
	return _outline_raw(theta) * outline_norm


## Entfernung der Waldgrenze vom Ursprung in Richtung [param theta] (m).
func outline_radius(theta: float) -> float:
	return amazon_radius * outline(theta)


## true, wenn am Punkt überhaupt Regenwald stehen kann (innerhalb des Umrisses).
func is_forest_land(p: Vector2) -> bool:
	return p.length() < outline_radius(atan2(p.y, p.x))


## Wirksamer Radius (m): Der Punkt ist gerodet, sobald ρ(gefällt) größer ist. Außerhalb
## des Umrisses INF (dort steht nie Wald).
func effective_radius(p: Vector2) -> float:
	var r: float = p.length()
	if r < 1e-9:
		return 0.0
	var theta: float = atan2(p.y, p.x)
	if r >= outline_radius(theta):
		return INF
	return r / gain(r, theta)


## Faktor g(θ, r) aus Umriss, Wellen und Straßen (siehe Klassenbeschreibung).
func gain(r: float, theta: float) -> float:
	var ra: float = amazon_radius
	var u: float = log(maxf(r, 1e-6))
	var detail: float = (
		(1.0 - smoothstep(DETAIL_FADE_START * ra, DETAIL_FADE_END * ra, r))
		* smoothstep(NEAR_FADE_START, NEAR_FADE_END, r)
	)
	var lo: float = log(OUTLINE_BLEND_START * ra)
	var hi: float = log(OUTLINE_BLEND_END * ra)
	var blend: float = smoothstep(0.0, 1.0, (u - lo) / (hi - lo))
	var shape: float = lerpf(1.0, outline(theta), blend)
	var wave: float = 0.0
	for w: int in WAVES.size():
		var c: Vector3 = WAVES[w]
		wave += c.x * sin(c.y * theta + c.z * u + wave_phases[w])
	var road: float = 0.0
	for k: int in SPOKES:
		road = maxf(road, _road_gain(r, theta, k))
	return shape * (1.0 + detail * wave) * (1.0 + detail * road)


## Rodungsradius ρ für [param felled] gefällte Bäume (m); INF ab dem Ziel.
func clear_radius(felled: float) -> float:
	if not felled > 0.0:
		return 0.0
	if felled >= target_trees:
		return INF
	var n: int = _knot_felled.size()
	var idx: int = _knot_felled.bsearch(felled, true)
	if idx <= 0:
		# Unterhalb der ersten Stützstelle: Kreis mit der Dichte.
		return sqrt(felled / DENSITY / PI)
	if idx >= n:
		return max_effective_radius
	var f0: float = _knot_felled[idx - 1]
	var f1: float = _knot_felled[idx]
	var t: float = 0.0 if f1 <= f0 else (felled - f0) / (f1 - f0)
	return exp(lerpf(_knot_log_rho[idx - 1], _knot_log_rho[idx], t))


## Gefällte Bäume, bei denen der Rodungsradius [param rho] erreicht (Umkehrung von
## [method clear_radius]).
func felled_at_radius(rho: float) -> float:
	if not rho > 0.0:
		return 0.0
	if rho >= max_effective_radius:
		return target_trees
	var lr: float = log(rho)
	var idx: int = _knot_log_rho.bsearch(lr, true)
	if idx <= 0:
		return DENSITY * PI * rho * rho
	if idx >= _knot_log_rho.size():
		return target_trees
	var a: float = _knot_log_rho[idx - 1]
	var b: float = _knot_log_rho[idx]
	var t: float = 0.0 if b <= a else (lr - a) / (b - a)
	return lerpf(_knot_felled[idx - 1], _knot_felled[idx], t)


## Rodungsrang eines Punkts: gefällte Bäume, ab denen er gerodet ist.
func rank(p: Vector2) -> float:
	var re: float = effective_radius(p)
	return target_trees if re == INF else felled_at_radius(re)


## true, wenn am Punkt kein Wald (mehr) steht: gerodet oder außerhalb des Umrisses.
func is_cleared(p: Vector2, felled: float) -> bool:
	return effective_radius(p) < clear_radius(felled) or not is_forest_land(p)


## Uniforms für den Boden-Shader (Namen wie im Shader).
func shader_params() -> Dictionary:
	var outline_coef: PackedFloat32Array = PackedFloat32Array()
	for c: Vector3 in OUTLINE:
		outline_coef.append_array(PackedFloat32Array([c.x, c.y, c.z]))
	var waves: PackedFloat32Array = PackedFloat32Array()
	for w: int in WAVES.size():
		waves.append_array(PackedFloat32Array([WAVES[w].x, WAVES[w].y, WAVES[w].z, wave_phases[w]]))
	var spokes: PackedFloat32Array = PackedFloat32Array()
	var phases: PackedFloat32Array = PackedFloat32Array()
	var lengths: PackedFloat32Array = PackedFloat32Array()
	for k: int in SPOKES:
		spokes.append(spoke_angles[k])
		phases.append(branch_phases[k])
		lengths.append(minf(spoke_len[k], SPOKE_LEN_OPEN))
	return {
		"amazon_radius": amazon_radius,
		"spoke_angles": spokes,
		"spoke_len": lengths,
		"branch_phases": phases,
		"outline_coef": outline_coef,
		"outline_norm": outline_norm,
		"wave_coef": waves,
		"spoke_gain": SPOKE_GAIN,
		"spoke_half_width": SPOKE_HALF_WIDTH,
		"branch_step": BRANCH_STEP,
		"branch_gain": BRANCH_GAIN,
		"branch_half_width": BRANCH_HALF_WIDTH,
		"branch_length": BRANCH_LENGTH,
		"detail_fade": Vector2(DETAIL_FADE_START, DETAIL_FADE_END),
		"near_fade": Vector2(NEAR_FADE_START, NEAR_FADE_END),
		"outline_blend": Vector2(OUTLINE_BLEND_START, OUTLINE_BLEND_END),
	}


func _outline_raw(theta: float) -> float:
	var o: float = 1.0
	for c: Vector3 in OUTLINE:
		o += c.x * cos(c.y * theta + c.z)
	return o


## Vorsprung durch Hauptstraße [param k] und ihre Seitenstraßen.
func _road_gain(r: float, theta: float, k: int) -> float:
	var d: float = wrapf(theta - spoke_angles[k], -PI, PI)
	if absf(d) >= PI * 0.5:
		return 0.0
	var sd: float = sin(d)
	var lam: float = sd / SPOKE_HALF_WIDTH
	var best: float = SPOKE_GAIN * exp(-lam * lam)
	var a: float = r * cos(d)
	var lateral: float = absf(r * sd)
	var open: float = 1.0
	if spoke_len[k] < SPOKE_LEN_OPEN:
		open = 1.0 - smoothstep(spoke_len[k] - SPOKE_END_FADE, spoke_len[k], a)
		if open <= 0.0:
			return 0.0
		best *= open
	if a > 1e-6:
		var j: float = roundf((log(a) - branch_phases[k]) / BRANCH_STEP)
		var s: float = exp(j * BRANCH_STEP + branch_phases[k])
		var along: float = (a - s) / (s * BRANCH_HALF_WIDTH)
		var reach: float = 1.0 - lateral / (s * BRANCH_LENGTH)
		if reach > 0.0:
			best = maxf(best, BRANCH_GAIN * exp(-along * along) * reach * open)
	return best


## Flächen-Tabelle: log-polares Gitter über den ganzen Wald, nach r_eff sortiert und
## aufsummiert, dann auf [constant TABLE_KNOTS] logarithmische Stützstellen verdichtet.
func _build_table() -> void:
	var u0: float = log(AREA_R_MIN)
	var u1: float = log(amazon_radius * 1.6)
	var du: float = (u1 - u0) / AREA_RINGS
	var dth: float = TAU / AREA_THETA
	var total: float = PI * AREA_R_MIN * AREA_R_MIN
	var entries: Array[Vector2] = []
	for j: int in AREA_RINGS:
		var u: float = u0 + (j + 0.5) * du
		var r: float = exp(u)
		var w: float = r * r * du * dth
		for i: int in AREA_THETA:
			var theta: float = -PI + (i + 0.5) * dth
			if r >= outline_radius(theta):
				continue
			entries.append(Vector2(r / gain(r, theta), w))
			total += w
	entries.sort_custom(func(x: Vector2, y: Vector2) -> bool: return x.x < y.x)
	max_effective_radius = entries.back().x if not entries.is_empty() else amazon_radius
	var lo: float = log(AREA_R_MIN)
	var hi: float = log(max_effective_radius)
	_knot_log_rho.resize(TABLE_KNOTS)
	_knot_felled.resize(TABLE_KNOTS)
	var acc: float = PI * AREA_R_MIN * AREA_R_MIN
	var e: int = 0
	var scale: float = target_trees / total
	for k: int in TABLE_KNOTS:
		var lr: float = lerpf(lo, hi, float(k) / float(TABLE_KNOTS - 1))
		var rho: float = exp(lr)
		while e < entries.size() and entries[e].x < rho:
			acc += entries[e].y
			e += 1
		_knot_log_rho[k] = lr
		_knot_felled[k] = acc * scale
	_knot_felled[TABLE_KNOTS - 1] = target_trees
	# Streng monoton machen (gleiche Werte würden die Umkehrung mehrdeutig machen).
	for k: int in range(1, TABLE_KNOTS):
		if _knot_felled[k] <= _knot_felled[k - 1]:
			_knot_felled[k] = _knot_felled[k - 1] * (1.0 + 1e-12) + 1e-9
