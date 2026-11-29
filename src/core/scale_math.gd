class_name ScaleMath
extends RefCounted
## Maßstabsangabe im HUD ab Stufe 3 (Plan 3.4, M3 Teil B). Reine Rechnung, keine Nodes.
##
## - Maßstabsbalken: runde Länge (1, 2 oder 5 · 10^k Meter), die höchstens
##   [param max_px] Bildpunkte breit ist.
## - „1 Waldstück ≈ N Bäume“ (Kacheln) bzw. „1 Bildpunkt ≈ N Bäume“ (Kronendach) aus der
##   realen Dichte (Plan 1.3).

## Bäume je m² (Plan 1.3); einzige Quelle ist [constant ClearingPattern.DENSITY].
const DENSITY: float = ClearingPattern.DENSITY


## Meter je Bildpunkt in der Bildmitte für einen Bodenpunkt in [param distance] Metern bei
## vertikalem Sichtfeld [param fov_deg] und [param viewport_height] Bildpunkten Höhe.
static func meters_per_pixel(distance: float, fov_deg: float, viewport_height: float) -> float:
	if not (distance > 0.0 and viewport_height > 0.0 and fov_deg > 0.0):
		return 0.0
	return distance * 2.0 * tan(deg_to_rad(fov_deg) * 0.5) / viewport_height


## Größte runde Länge (1/2/5 · 10^k m), die in [param max_px] Bildpunkte passt.
static func nice_length(m_per_px: float, max_px: float) -> float:
	var limit: float = m_per_px * max_px
	if not (limit > 0.0) or is_inf(limit):
		return 0.0
	var e: float = floorf(log(limit) / log(10.0))
	# log(1000)/log(10) = 2,999…: exakte Zehnerpotenzen nicht abrunden.
	if pow(10.0, e + 1.0) <= limit * (1.0 + 1e-9):
		e += 1.0
	var base: float = pow(10.0, e)
	for f: float in [5.0, 2.0, 1.0]:
		if f * base <= limit * (1.0 + 1e-9):
			return f * base
	return base


## Breite des Balkens in Bildpunkten für [param length] Meter.
static func bar_pixels(length: float, m_per_px: float) -> float:
	return length / m_per_px if m_per_px > 0.0 else 0.0


## Bäume auf einer Fläche von [param square_m2] m².
static func trees_on(square_m2: float) -> float:
	return maxf(square_m2, 0.0) * DENSITY
