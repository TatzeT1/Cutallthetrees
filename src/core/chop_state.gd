class_name ChopState
extends RefCounted
## Fäll-Animation des Spieler-Hiebs (Konzept Freie Welt 3.2b, M5.5-Fix-Runde). Reine Logik:
## - Anteil bis zum Fall (= Kerbe aus [HandFelled], 0..1) und Hiebe bis zum Fall
##   (`ceil(1 / Bäume je Schlag)`, Fortschrittsring am Fadenkreuz),
## - Stamm-Wackeln als gedämpfte Feder (Kick je Hieb),
## - beim letzten Hieb vor dem Fall: Knarzen (einmal) und Neigung um [constant LEAN_DEG],
## - Fallrichtung: vom Spieler weg.

## Neigung der Krone vor dem letzten Hieb (Grad, Konzept: 3–5°).
const LEAN_DEG: float = 4.0
## Feder des Wackelns: Steifigkeit (1/s²), Dämpfung (1/s), Kick je Hieb (rad/s).
const SPRING_K: float = 90.0
const SPRING_DAMP: float = 7.0
const KICK: float = 0.22
## Geschwindigkeit, mit der sich die Neigung einstellt (Grad/s).
const LEAN_SPEED: float = 18.0

## Anteil bis zum Fall (0..1).
var progress: float = 0.0
var trees_per_hit: float = 1.0
## Wackel-Winkel (rad) und -Geschwindigkeit.
var angle: float = 0.0
var velocity: float = 0.0
## Aktuelle Neigung (Grad).
var lean: float = 0.0
var _creaked: bool = false


## Hiebe, bis ein Baum fällt, bei [param tph] Bäumen je Schlag (mindestens 1).
static func hits_to_fall(tph: float) -> int:
	if not (tph > 0.0):
		return 0
	if tph >= 1.0:
		return 1
	return ceili(1.0 / tph - 1e-6)


## Verbleibende Hiebe bei Kerbe [param notch] (0..1) und [param tph] Bäumen je Schlag.
static func hits_left(notch: float, tph: float) -> int:
	if not (tph > 0.0):
		return 0
	return maxi(ceili((1.0 - clampf(notch, 0.0, 1.0)) / tph - 1e-6), 1)


## Fallrichtung (waagrecht, normiert): vom Schlagenden bei [param from] weg; steht er genau
## am Stamm, gilt [param fallback].
static func fall_direction(from: Vector2, tree: Vector2, fallback: Vector2 = Vector2.UP) -> Vector2:
	var d: Vector2 = tree - from
	if d.length_squared() < 1e-8:
		return fallback.normalized() if fallback.length_squared() > 1e-8 else Vector2.UP
	return d.normalized()


## Neuer Baum: alles zurück.
func reset() -> void:
	progress = 0.0
	angle = 0.0
	velocity = 0.0
	lean = 0.0
	_creaked = false


## Ein Hieb, danach steht die Kerbe bei [param notch] (0..1) und ein Schlag ist [param tph]
## Bäume wert. Liefert true, wenn jetzt das Knarzen kommt (genau einmal: nur noch ein Hieb).
func hit(notch: float, tph: float) -> bool:
	progress = clampf(notch, 0.0, 1.0)
	trees_per_hit = tph
	velocity += KICK
	if not _creaked and is_last_hit():
		_creaked = true
		return true
	return false


## true, wenn der nächste Hieb den Baum fällt (und schon eine Kerbe da ist).
func is_last_hit() -> bool:
	return progress > 0.0 and hits_left(progress, trees_per_hit) <= 1


## Feder und Neigung um [param dt] s weiter.
func step(dt: float) -> void:
	if dt <= 0.0:
		return
	var t: float = dt
	while t > 0.0:
		var h: float = minf(t, 1.0 / 120.0)
		var acc: float = -SPRING_K * angle - SPRING_DAMP * velocity
		velocity += acc * h
		angle += velocity * h
		t -= h
	var want: float = LEAN_DEG if is_last_hit() else 0.0
	lean = move_toward(lean, want, LEAN_SPEED * dt)


## Gesamte Schräglage (rad): Wackeln plus Neigung.
func tilt() -> float:
	return angle + deg_to_rad(lean)
