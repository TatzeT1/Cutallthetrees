class_name CrewWalls
extends RefCounted
## Wände um die Einsatzstellen der Crews (lokale Koordinaten) und ihre Änderungsprüfung: Neue
## Bauten und geparkte Fahrzeuge ändern die Wandliste, die Sicht lädt sie dann höchstens alle
## [constant CHECK_S] s neu (Befund R3-07).

const CHECK_S: float = 0.5

var _sig: int = 0
var _check_at: float = 0.0


## Wände im Umkreis der Einsatzstellen von [param v]; leer ohne Quelle oder Stellen.
func fetch(v: CrewView) -> PackedFloat32Array:
	var out: PackedFloat32Array = PackedFloat32Array()
	if v.wall_source.is_valid() and not v.sites.is_empty():
		var c: Vector2 = Vector2.ZERO
		for st: Vector2 in v.sites:
			c += st / float(v.sites.size())
		out = v.wall_source.call(v._local(c.x, 0.0, c.y), CrewView.WALL_RADIUS)
	_sig = hash(out)
	return out


## true, wenn sich die Wände seit der letzten Übernahme geändert haben (Prüfung alle CHECK_S s).
func stale(v: CrewView, time: float) -> bool:
	if time < _check_at:
		return false
	_check_at = time + CHECK_S
	var old: int = _sig
	var fresh: PackedFloat32Array = fetch(v)
	_sig = old
	return hash(fresh) != old
