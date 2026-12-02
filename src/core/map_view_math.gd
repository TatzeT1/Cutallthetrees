class_name MapViewMath
extends RefCounted
## Rechnung der großen Karte und der Minimap (M6 Teil 4): Welt-Meter ↔ Bildschirm-Pixel,
## Zoom um einen Ankerpunkt, Begrenzung von Zoom und Ausschnitt, runde Maßstabs-Längen.
## Reine Mathematik ohne Nodes. Die Karte steht immer mit Norden oben: Welt −z zeigt nach oben,
## +x nach rechts (wie das Kartenbild des Geländes, `assets/terrain/map1/`).

## Kleinster und größter Maßstab (Meter je Pixel): 0,25 m/px ≈ Handbreite, der obere Wert
## ergibt sich je Fenster aus der ganzen Karte ([method max_mpp]).
const MPP_MIN: float = 0.25
## Zoom-Faktor je Mausrad-Raste.
const ZOOM_STEP: float = 1.25
## Ausschnitt der Minimap (Radius in Metern) und seine Stufen.
const MINI_RADII: PackedFloat32Array = [60.0, 120.0, 240.0]
const MINI_DEFAULT: int = 1


## Bildschirmlage des Weltpunkts [param w] (x/z in m) bei Mittelpunkt [param center],
## [param mpp] Metern je Pixel in einem Fenster der Größe [param size].
static func to_screen(w: Vector2, center: Vector2, mpp: float, size: Vector2) -> Vector2:
	return size * 0.5 + (w - center) / mpp


## Umkehrung von [method to_screen].
static func to_world(s: Vector2, center: Vector2, mpp: float, size: Vector2) -> Vector2:
	return center + (s - size * 0.5) * mpp


## Größter sinnvoller Maßstab: die ganze Karte (Breite [param map_m]) passt ins Fenster.
static func max_mpp(map_m: float, size: Vector2) -> float:
	return map_m / maxf(minf(size.x, size.y), 1.0)


## Maßstab, bei dem ein Kreis vom Radius [param radius_m] das Fenster in der kleineren
## Richtung ausfüllt (mit [param margin] als Anteil Rand).
static func fit_mpp(radius_m: float, size: Vector2, margin: float = 0.12) -> float:
	return 2.0 * maxf(radius_m, 1.0) * (1.0 + margin) / maxf(minf(size.x, size.y), 1.0)


## Zoom um [param factor] (> 1 = näher heran) so, dass der Weltpunkt unter [param anchor]
## (Bildschirm) stehen bleibt. Ergebnis: [Mittelpunkt, Maßstab], begrenzt auf die Karte.
static func zoom_at(
	center: Vector2, mpp: float, size: Vector2, anchor: Vector2, factor: float, map_half: float
) -> Array:
	var cap: float = max_mpp(map_half * 2.0, size)
	var new_mpp: float = clampf(mpp / maxf(factor, 0.01), MPP_MIN, cap)
	var at: Vector2 = to_world(anchor, center, mpp, size)
	var new_center: Vector2 = at - (anchor - size * 0.5) * new_mpp
	return [clamp_center(new_center, map_half), new_mpp]


## Mittelpunkt auf die Karte (±[param map_half] m) begrenzen.
static func clamp_center(center: Vector2, map_half: float) -> Vector2:
	return Vector2(clampf(center.x, -map_half, map_half), clampf(center.y, -map_half, map_half))


## Verschiebt den Mittelpunkt um [param drag] Pixel (Ziehen mit der Maus), begrenzt auf die Karte.
static func pan(center: Vector2, mpp: float, drag: Vector2, map_half: float) -> Vector2:
	return clamp_center(center - drag * mpp, map_half)


## Runde Länge des Maßstabsbalkens: größter Wert aus 1/2/5 · 10ⁿ Metern, der höchstens
## [param max_px] Pixel lang ist. Ergebnis: [Meter, Pixel].
static func scale_bar(mpp: float, max_px: float) -> Array:
	var raw: float = maxf(mpp, 1.0e-6) * maxf(max_px, 1.0)
	var mag: float = pow(10.0, floorf(log(raw) / log(10.0)))
	var best: float = mag
	for m: float in [1.0, 2.0, 5.0, 10.0]:
		if m * mag <= raw:
			best = m * mag
	return [best, best / mpp]


## Textfeld „480 m“ bzw. „1,2 km“ aus [param meters] (Zahl und Einheit getrennt, Sprache macht die
## Oberfläche).
static func scale_parts(meters: float) -> Array:
	if meters >= 1000.0:
		return [meters / 1000.0, "km"]
	return [meters, "m"]


## Blickrichtung als Bildschirm-Einheitsvektor (Norden oben) aus dem Kamerakurs
## [param heading] ([CompassMath]: 0 = Norden, positiv = nach links).
static func facing(heading: float) -> Vector2:
	return Vector2(-sin(heading), -cos(heading))


## Liegt [param w] im Kreis um [param c] mit Radius [param r]?
static func in_circle(w: Vector2, c: Vector2, r: float) -> bool:
	return w.distance_squared_to(c) <= r * r


## Auf den Rand eines Kreises (Pixelradius [param r_px] um [param c_px]) gedrückte Lage von
## [param s], damit außerhalb liegende Ziele der Minimap am Rand kleben.
static func pin_to_circle(s: Vector2, c_px: Vector2, r_px: float) -> Vector2:
	var d: Vector2 = s - c_px
	if d.length() <= r_px:
		return s
	return c_px + d.normalized() * r_px
