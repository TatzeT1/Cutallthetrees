class_name VehiclePlaceCheck
extends RefCounted
## Fabrik-Umbau Paket C: Darf ein gerade gekauftes Fahrzeug hier abgestellt werden? Reine Logik
## für den Platzier-Modus ([VehiclePlacer]): Der Ghost vor dem Spieler wird grün oder rot nach
## [method verdict]. Frei heißt wie bei [method ParkSpot.is_free]: kein Stamm, keine Wand
## (Gebäude, Maschinen, andere Fahrzeuge) im Kreis des Fahrzeugs und tragfähiger Boden (flach,
## trocken, [method VehicleMotion.can_land_at]). Dazu die Reichweite [constant MAX_REACH] vom
## Spieler. Flügler ([constant WING_CONTROLLER]) stehen immer an der Piste und werden nie von
## Hand abgestellt.

## Ergebnis der Prüfung.
enum Verdict { OK, AUTO_WING, TOO_FAR, BAD_GROUND, BLOCKED }

## Weiter als so viele Meter (waagerecht vom Spieler) lässt sich nichts abstellen.
const MAX_REACH: float = 30.0
## Steuerung der Flügler (`DefsVehicles.VehicleDef.controller`).
const WING_CONTROLLER: String = "wing"
## Meldung je Ablehnung (Übersetzungs-Key; OK und AUTO_WING haben keine Fehlermeldung).
const REASON_KEYS: Dictionary[Verdict, String] = {
	Verdict.TOO_FAR: "HINT_PLACE_TOO_FAR",
	Verdict.BAD_GROUND: "HINT_PLACE_BAD_GROUND",
	Verdict.BLOCKED: "HINT_PLACE_BLOCKED",
}


## Prüft den Platz [param at] für ein Fahrzeug mit Steuerung [param controller] und Kreisradius
## [param radius] (m); [param from] ist der Standort des Spielers (gleiche Koordinaten wie
## [param at]), [param trunks] die Stämme als Vector3(x, z, Radius), [param walls] die Wände
## ([WallBoxes]) und [param ground_ok] (`func(p: Vector2) -> bool`, optional) die Bodenprüfung.
static func verdict(
	controller: String,
	from: Vector2,
	at: Vector2,
	radius: float,
	trunks: PackedVector3Array = PackedVector3Array(),
	walls: PackedFloat32Array = PackedFloat32Array(),
	ground_ok: Callable = Callable()
) -> Verdict:
	if controller == WING_CONTROLLER:
		return Verdict.AUTO_WING
	if not at.is_finite() or from.distance_to(at) > MAX_REACH:
		return Verdict.TOO_FAR
	if ground_ok.is_valid() and not (ground_ok.call(at) as bool):
		return Verdict.BAD_GROUND
	if not ParkSpot.is_free(at, radius, trunks, walls):
		return Verdict.BLOCKED
	return Verdict.OK


## true, wenn das Fahrzeug an diesem Platz abgestellt werden darf.
static func is_ok(v: Verdict) -> bool:
	return v == Verdict.OK


## Meldungs-Key der Ablehnung ("" bei OK und bei Flüglern).
static func reason_key(v: Verdict) -> String:
	return REASON_KEYS.get(v, "")
