class_name HomeHold
extends RefCounted
## Taste „Heimkehr“ (H) muss [constant HOLD_S] Sekunden gehalten werden (Basis-Umbau B7,
## `docs/PLAN_BASIS.md` 7 Punkt 8: von überall, ohne Landepad-Zwang). Reine Logik: Die Szene
## ruft [method step] jedes Bild; gibt true genau einmal je Halten zurück.

const HOLD_S: float = 1.0

var held_s: float = 0.0
var _fired: bool = false


## Ein Bild. [param pressed]: Taste gehalten und Eingabe erlaubt. true, sobald die Zeit reicht.
func step(pressed: bool, dt: float) -> bool:
	if not pressed:
		held_s = 0.0
		_fired = false
		return false
	held_s += dt
	if held_s >= HOLD_S and not _fired:
		_fired = true
		return true
	return false


## Fortschritt 0..1 (für den Balken).
func progress() -> float:
	return clampf(held_s / HOLD_S, 0.0, 1.0)


## Zurücksetzen (z. B. beim Ortswechsel); erneutes Halten ist nötig.
func reset() -> void:
	held_s = 0.0
	_fired = true
