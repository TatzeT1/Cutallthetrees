class_name CompassMath
extends RefCounted
## Kompass-Leiste (M5.5 Teil 5, Konzept 2.4/8.2). Reine Mathematik ohne Nodes: Blickrichtung,
## Peilung zu einer Marke, Lage auf der Leiste, Himmelsrichtungen.
##
## Winkel-Konvention wie die Spieler-Drehung (`yaw`): 0 = Blick nach −Z („Norden“), positiv =
## Drehung nach links (gegen den Uhrzeiger von oben). Osten (+X) liegt bei −π/2.

## Halbe Breite der Leiste als Winkel: die Leiste zeigt ±75° um die Blickrichtung.
const HALF_SPAN: float = deg_to_rad(75.0)
## Himmelsrichtungen: Peilung und Übersetzungs-Key.
const CARDINALS: Dictionary[String, float] = {
	"HUD_COMPASS_N": 0.0,
	"HUD_COMPASS_E": -PI * 0.5,
	"HUD_COMPASS_S": PI,
	"HUD_COMPASS_W": PI * 0.5,
}


## Blickrichtung (yaw) aus dem Vorwärtsvektor einer Kamera (−Z der Basis).
static func heading_of(forward: Vector3) -> float:
	if Vector2(forward.x, forward.z).length_squared() < 1e-12:
		return 0.0
	return atan2(-forward.x, -forward.z)


## Peilung (yaw) von [param from] nach [param to] in Welt-x/z.
static func bearing(from: Vector2, to: Vector2) -> float:
	var d: Vector2 = to - from
	if d.length_squared() < 1e-12:
		return 0.0
	return atan2(-d.x, -d.y)


## Winkel der Marke relativ zur Blickrichtung in (−π, π]; positiv = links.
static func relative(target_bearing: float, heading: float) -> float:
	var r: float = wrapf(target_bearing - heading, -PI, PI)
	return PI if is_equal_approx(r, -PI) else r


## Lage auf der Leiste: −1 = linker Rand, 0 = Mitte, +1 = rechter Rand. Außerhalb der Leiste
## wird an den Rand geheftet, wenn [param pin] gesetzt ist, sonst NAN.
static func strip_x(rel: float, pin: bool = false, half_span: float = HALF_SPAN) -> float:
	var x: float = -rel / half_span
	if absf(x) <= 1.0:
		return x
	return signf(x) if pin else NAN


## Entfernung zur nächsten Rodungsfront in Richtung des Spielers (m): Abstand vom Rand des
## Rodungskreises [param rho]. Am Ursprung zählt der volle Radius.
static func front_distance(player: Vector2, rho: float) -> float:
	return absf(player.length() - maxf(rho, 0.0))


## Punkt der nächsten Rodungsfront (radial durch den Spieler); am Ursprung in Richtung
## [param fallback_angle].
static func front_point(player: Vector2, rho: float, fallback_angle: float = 0.6) -> Vector2:
	var dir: Vector2 = (
		player.normalized() if player.length() > 1.0 else Vector2.from_angle(fallback_angle)
	)
	return dir * maxf(rho, 0.0)
