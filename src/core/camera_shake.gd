class_name CameraShake
extends RefCounted
## Leichter Kamera-Wackler (M3 Schritt 4) nach dem „Trauma“-Prinzip: Ereignisse addieren
## Trauma (0..1), es klingt linear ab, die Auslenkung wächst mit Trauma². Rein rechnerisch
## und deterministisch (Summe von Sinusschwingungen statt Zufall), keine Nodes.

## Abklingen je Sekunde.
const DECAY: float = 1.8
## Größte Auslenkung bei Trauma 1 (rad): Nicken, Gieren, Rollen.
const MAX_ANGLES: Vector3 = Vector3(0.02, 0.016, 0.024)

var trauma: float = 0.0
var time: float = 0.0


## Trauma hinzufügen (begrenzt auf 1).
func add(amount: float) -> void:
	trauma = clampf(trauma + maxf(amount, 0.0), 0.0, 1.0)


## Zeit weiterführen; das Trauma klingt ab.
func advance(delta: float) -> void:
	var d: float = maxf(delta, 0.0)
	time += d
	trauma = maxf(trauma - DECAY * d, 0.0)


func is_active() -> bool:
	return trauma > 0.0


## Aktuelle Auslenkung (rad) als (Nicken, Gieren, Rollen).
func angles() -> Vector3:
	var k: float = trauma * trauma
	if k <= 0.0:
		return Vector3.ZERO
	var t: float = time
	var n: Vector3 = Vector3(
		sin(t * 37.0) * 0.6 + sin(t * 59.0 + 1.7) * 0.4,
		sin(t * 31.0 + 0.6) * 0.6 + sin(t * 67.0 + 2.9) * 0.4,
		sin(t * 43.0 + 2.1) * 0.6 + sin(t * 71.0 + 0.4) * 0.4
	)
	return n * MAX_ANGLES * k
