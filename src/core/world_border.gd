class_name WorldBorder
extends RefCounted
## Weltgrenze (User-Entscheidung Weltgrenze 2026-12-05): Begehbar und befliegbar ist nur die
## gekaufte Konzessionsfläche plus ein Rand. Die Grenze ist eine Kurve r = L(θ) um den Ursprung:
##
##   L(θ) = Umriss(θ) + Rand + Erweiterungen · Zuwachs
##
## Der Umriss ([method ClearingPattern.outline_radius]) ist die Waldgrenze des Konzessionsgebiets,
## der Rand ([member margin]) steht in `data/balance.json` (world.border_margin_m), jede
## Konzessions-Erweiterung ([member expansions]) schiebt die Grenze um [member step] nach außen.
##
## **Sanftes Zurückschieben, keine Wand.** Ab [member soft] Metern vor der Grenze wird die Lage
## weich nach innen gezogen ([method soften]); ein Überschuss klingt mit [constant PUSH_RATE]
## exponentiell ab und bleibt höchstens [constant OVERSHOOT_CAP] Meter hinter der Grenze (Flug mit
## mehreren 100 m/s). Reine Logik, keine Nodes, deterministisch.

## Abklingrate (1/s) des Überschusses in der weichen Zone.
const PUSH_RATE: float = 2.5
## Weiter als so viele Meter hinter der Grenze wird die Lage nie gelassen.
const OVERSHOOT_CAP: float = 12.0
## Abstand (m) vor der Grenze, ab dem der Hinweis erscheint.
const WARN_RANGE: float = 70.0
## Stützstellen von [method polyline] und [method max_limit].
const SAMPLES: int = 96

## Rand (m) hinter dem Umriss.
var margin: float = 200.0
## Zuwachs (m) je Konzessions-Erweiterung.
var step: float = 250.0
## Breite (m) der weichen Zone vor der Grenze.
var soft: float = 30.0
var expansions: int = 0
## Umriss des Konzessionsgebiets: Richtung θ (rad, atan2(z, x)) -> Radius (m).
var _outline: Callable = Callable()
var _flat: float = 1000.0


## [param outline]: Callable(theta: float) -> float; leer = Kreis mit [param flat_radius].
func _init(
	outline: Callable = Callable(),
	p_margin: float = 200.0,
	p_step: float = 250.0,
	p_soft: float = 30.0,
	p_expansions: int = 0,
	flat_radius: float = 1000.0
) -> void:
	_outline = outline
	margin = maxf(p_margin, 0.0)
	step = maxf(p_step, 0.0)
	soft = clampf(p_soft, 1.0, 1000.0)
	expansions = maxi(p_expansions, 0)
	_flat = maxf(flat_radius, 1.0)


## Grenze aus Muster und Spieldaten.
static func from_pattern(
	pattern: ClearingPattern, w: DefsWorld.WorldDef, p_expansions: int = 0
) -> WorldBorder:
	return WorldBorder.new(
		pattern.outline_radius,
		w.border_margin_m,
		w.border_expansion_m,
		w.border_soft_m,
		p_expansions
	)


## Grenzradius (m) in Richtung [param theta].
func limit_at(theta: float) -> float:
	var base: float = _flat
	if _outline.is_valid():
		base = _outline.call(theta) as float
	return base + margin + float(expansions) * step


## Grenzradius (m) in Richtung des Punkts (x, z).
func limit_toward(x: float, z: float) -> float:
	return limit_at(atan2(z, x))


## Abstand (m) zur Grenze: positiv innen, negativ außerhalb.
func edge_distance(x: float, z: float) -> float:
	return limit_toward(x, z) - sqrt(x * x + z * z)


func is_inside(x: float, z: float) -> bool:
	return edge_distance(x, z) >= 0.0


## true, wenn der Hinweis „Fläche nicht lizenziert“ gezeigt werden soll.
func warns(x: float, z: float) -> bool:
	return edge_distance(x, z) < WARN_RANGE


## Größter Grenzradius über alle Richtungen (m): jenseits davon gibt es nichts zu laden.
func max_limit() -> float:
	var best: float = 0.0
	for i: int in SAMPLES:
		best = maxf(best, limit_at(TAU * float(i) / float(SAMPLES)))
	return best


## Grenzkurve als Punktliste (x, z) mit [param count] Punkten (Zaun, Karte).
func polyline(count: int = SAMPLES) -> PackedVector2Array:
	var out: PackedVector2Array = PackedVector2Array()
	var n: int = maxi(count, 3)
	for i: int in n:
		var th: float = TAU * float(i) / float(n)
		var r: float = limit_at(th)
		out.append(Vector2(cos(th) * r, sin(th) * r))
	return out


## Ein Bild sanftes Zurückschieben: gibt die neue Lage (x, z) für die Lage [param p] und den
## Schritt [param dt] zurück (gleicher Punkt, wenn nichts zu tun ist).
func soften(p: Vector2, dt: float) -> Vector2:
	var r: float = p.length()
	if r < 1e-6:
		return p
	var inner: float = limit_toward(p.x, p.y) - soft
	if r <= inner:
		return p
	var e: float = r - inner
	var e_new: float = minf(e * exp(-PUSH_RATE * maxf(dt, 0.0)), soft + OVERSHOOT_CAP)
	return p * ((inner + e_new) / r)


## true, wenn [method soften] die Lage ändern würde (etwa um Fahrzeuge abzubremsen).
func pushing(p: Vector2) -> bool:
	return p.length() > limit_toward(p.x, p.y) - soft


## Nächster gültiger Punkt (Spielstand-Laden): innerhalb der Grenze und außerhalb der weichen
## Zone, damit er nicht sofort zurückgeschoben wird.
func nearest_valid(p: Vector2) -> Vector2:
	var r: float = p.length()
	if r < 1e-6:
		return p
	var inner: float = limit_toward(p.x, p.y) - soft
	if r <= inner:
		return p
	return p * (inner / r)
