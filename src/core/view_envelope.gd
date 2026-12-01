class_name ViewEnvelope
extends RefCounted
## Sicht-Parameter als stetige Funktion der Augenhöhe über Grund (M5.5 Teil 1, Konzept 1.3).
## Reine Logik. Ersetzt die festen Ego-Standorte (`VantagePoint`, M3): Deren neun abgestimmte
## Parametersätze (zu Fuß 1,7 m … Orbitalstation 400 km) sind die Stützstellen; dazwischen
## wird logarithmisch in der Höhe interpoliert. An den Stützstellen ergeben sich genau die
## bisherigen Werte.
##
## Nah- und Fernebene werden log-linear interpoliert; das Verhältnis Fern/Nah bleibt damit
## zwischen den Stützstellen höchstens so groß wie an ihnen (≤ 2·10⁴, Tiefenpuffer).

## Augenhöhe zu Fuß (m).
const EYE_HEIGHT: float = 1.7
## Schatten nur in Bodennähe (Plan 3.4): bis zu dieser Augenhöhe (m).
const SHADOW_MAX_HEIGHT: float = 12.0
## Sichtfeld (Grad); bleibt in jeder Höhe gleich (der Spieler steuert selbst).
const FOV: float = 70.0
## Einzelbäume: voller Lade-Radius bis [constant TREES_FULL_HEIGHT], darüber linear weniger
## bis 0 bei [constant TREES_ZERO_HEIGHT] (Konzept 1.3).
const TREES_RADIUS: float = 360.0
const TREES_FULL_HEIGHT: float = 60.0
const TREES_ZERO_HEIGHT: float = 250.0

## Stützstellen: Höhe, Nahebene, Fernebene, Nebeldichte, Weltraum-Anteil. Werte der
## bisherigen Standorte (M3 Teil A, siehe Änderungslog M3).
const STRIDE: int = 5
const KNOTS: PackedFloat64Array = [
	1.7,
	0.08,
	900.0,
	0.0104,
	0.0,
	4.0,
	0.08,
	1400.0,
	0.003,
	0.0,
	60.0,
	0.3,
	6000.0,
	2.9e-4,
	0.0,
	300.0,
	1.5,
	25000.0,
	8.0e-5,
	0.0,
	1500.0,
	7.5,
	150000.0,
	2.4e-5,
	0.0,
	5000.0,
	20.0,
	260000.0,
	7.0e-6,
	0.08,
	20000.0,
	80.0,
	600000.0,
	2.0e-6,
	0.45,
	100000.0,
	400.0,
	1.5e6,
	6.0e-7,
	0.85,
	400000.0,
	1500.0,
	3.5e6,
	1.7e-7,
	1.0,
]


## Sicht in einer Höhe.
class View:
	extends RefCounted
	var height: float = EYE_HEIGHT
	var near: float = 0.08
	var far: float = 900.0
	var fog_density: float = 0.0104
	var space: float = 0.0
	var shadows: bool = true
	var trees_radius: float = TREES_RADIUS


## Höhen der Stützstellen (z. B. für den Stimmungs-Look von [WorldLook]).
static func heights() -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	for i: int in knot_count():
		out.append(KNOTS[i * STRIDE])
	return out


static func knot_count() -> int:
	return floori(KNOTS.size() / float(STRIDE))


## Wert [param field] (0 = Höhe … 4 = Weltraum) der Stützstelle [param i].
static func knot(i: int, field: int) -> float:
	return KNOTS[i * STRIDE + field]


## Sicht bei Augenhöhe [param height] über Grund (m).
static func at(height: float) -> View:
	var v: View = View.new()
	var n: int = knot_count()
	var h: float = clampf(height, knot(0, 0), knot(n - 1, 0))
	var i: int = 0
	while i < n - 2 and h > knot(i + 1, 0):
		i += 1
	var t: float = clampf(log(h / knot(i, 0)) / log(knot(i + 1, 0) / knot(i, 0)), 0.0, 1.0)
	v.height = maxf(height, 0.0)
	v.near = _log_lerp(knot(i, 1), knot(i + 1, 1), t)
	v.far = _log_lerp(knot(i, 2), knot(i + 1, 2), t)
	v.fog_density = _log_lerp(knot(i, 3), knot(i + 1, 3), t)
	v.space = lerpf(knot(i, 4), knot(i + 1, 4), t)
	v.shadows = height <= SHADOW_MAX_HEIGHT
	v.trees_radius = trees_radius(height)
	return v


## Lade-Radius der Einzelbäume (m) in der Höhe [param height].
static func trees_radius(height: float) -> float:
	var t: float = clampf(
		(height - TREES_FULL_HEIGHT) / (TREES_ZERO_HEIGHT - TREES_FULL_HEIGHT), 0.0, 1.0
	)
	return TREES_RADIUS * (1.0 - t)


## Gebrochene „Stufe“ 0..8 der Höhe (Position zwischen den Stützstellen), für den
## Höhen-Look von Himmel und Licht.
static func stage_of(height: float) -> float:
	var n: int = knot_count()
	var h: float = clampf(height, knot(0, 0), knot(n - 1, 0))
	for i: int in n - 1:
		var a: float = knot(i, 0)
		var b: float = knot(i + 1, 0)
		if h <= b:
			return float(i) + clampf(log(h / a) / log(b / a), 0.0, 1.0)
	return float(n - 1)


## Erdradius (m) für Horizont-Rechnungen (wie [code]ForestRenderer.EARTH_RADIUS[/code]).
const EARTH_RADIUS: float = 6371000.0
## Dunst vor der Fernebene (Paket W3): beginnt bei diesem Anteil der Fernebene, deckt bei
## [constant HAZE_TO].
const HAZE_FROM: float = 0.5
const HAZE_TO: float = 0.97


## Kimmtiefe (rad): So weit liegt der Horizont der Erdkugel aus der Augenhöhe [param height] (m)
## unter der Waagerechten (Paket W3: Himmel und Dunst beginnen dort, nicht bei 0°).
static func horizon_dip(height: float) -> float:
	var h: float = maxf(height, 0.0)
	return acos(EARTH_RADIUS / (EARTH_RADIUS + h))


## Abstand (m) zum Horizont der Erdkugel aus der Augenhöhe [param height] (m).
static func horizon_distance(height: float) -> float:
	var h: float = maxf(height, 0.0)
	return sqrt(h * (2.0 * EARTH_RADIUS + h))


## Dunst vor der Fernebene [param far] (m): (Anfang, Ende) als Abstand zur Kamera.
static func far_haze(far: float) -> Vector2:
	return Vector2(far * HAZE_FROM, far * HAZE_TO)


static func _log_lerp(a: float, b: float, t: float) -> float:
	if a <= 0.0 or b <= 0.0:
		return lerpf(a, b, t)
	return exp(lerpf(log(a), log(b), t))
