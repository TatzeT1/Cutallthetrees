class_name FallMotion
extends RefCounted
## Fall-Animation eines Baums (M3 Schritt 4) als reine Zeitkurve, Cartoon-Stil mit Squash &
## Stretch. Keine Nodes; [FellingEffects] dreht und skaliert damit einen Baum um seinen Fuß.
##
## Ablauf (Sekunden ab dem Fällen):
## 0. **Vorwarnung** bis [constant WOBBLE]: Der Baum wackelt leicht um den Stammfuß (wachsende
##    Ausschläge, Knarzen), der Fäller steht am Stamm.
## 1. **Ausholen** bis [constant WINDUP]: Der Baum staucht sich und lehnt kurz zurück.
## 2. **Kippen** bis [constant IMPACT]: beschleunigt wie im freien Fall (Neigung ~ t²),
##    dabei leicht gestreckt.
## 3. **Aufprall und Hüpfer** bis [constant SETTLE]: Der Stamm federt einmal hoch (Neigung
##    geht zurück, der Fuß hebt ab) und wird beim Aufprall gestaucht.
## 4. **Liegen** bis [constant VANISH_START], dann **Verschwinden** bis [constant DURATION]
##    (schrumpft weg; liegen bleiben nur die Stämme des Renderers).

const WOBBLE: float = 0.9
const WINDUP: float = WOBBLE + 0.16
const IMPACT: float = WOBBLE + 1.0
const SETTLE: float = WOBBLE + 1.42
const VANISH_START: float = WOBBLE + 1.75
const DURATION: float = WOBBLE + 2.15
## Vorwarnung: Ausschlag (rad) am Ende, Schwingungen und Anteil der Stauchung.
const WOBBLE_AMP: float = 0.05
const WOBBLE_CYCLES: float = 2.5
## Neigung beim Ausholen (rad, negativ = gegen die Fallrichtung).
const LEAN_BACK: float = -0.07
## Endneigung: liegend (rad).
const LYING: float = PI * 0.5
## Größe des Hüpfers: Neigung zurück (rad) und Anheben des Fußes (m bei Baumgröße 1).
const BOUNCE_TILT: float = 0.2
const BOUNCE_LIFT: float = 0.35
## Stellen (Anteil der Baumhöhe vom Fuß) der Staubwolken beim Zerlegen (Paket Q, N2).
const CUT_POINTS: PackedFloat32Array = [0.2, 0.42, 0.64, 0.86]


## Zustand zu einem Zeitpunkt.
class Pose:
	extends RefCounted
	## Neigung um die Kippachse (rad), 0 = stehend, PI/2 = liegend.
	var tilt: float = 0.0
	## Skalierung entlang des Stamms (Squash < 1 < Stretch) und quer dazu.
	var along: float = 1.0
	var across: float = 1.0
	## Anheben des Fußes (m, für Baumgröße 1).
	var lift: float = 0.0
	## Gesamtgröße beim Verschwinden (1 = voll, 0 = weg).
	var size: float = 1.0


## Pose zum Zeitpunkt [param t] (s ab dem Fällen); vor 0 stehend, nach
## [constant DURATION] verschwunden.
static func pose(t: float) -> Pose:
	var p: Pose = Pose.new()
	if t <= 0.0:
		return p
	if t < WOBBLE:
		# Vorwarnung: gedämpft ansteigendes Wackeln, endet in Ruhe (sin(2,5 Perioden) = 0).
		var uw: float = t / WOBBLE
		var swing: float = sin(uw * WOBBLE_CYCLES * TAU)
		p.tilt = WOBBLE_AMP * uw * swing
		p.along = 1.0 - 0.015 * uw * absf(swing)
		p.across = 1.0 + 0.01 * uw * absf(swing)
	elif t < WINDUP:
		var u: float = (t - WOBBLE) / (WINDUP - WOBBLE)
		var s: float = sin(u * PI)
		p.tilt = LEAN_BACK * s
		p.along = 1.0 - 0.1 * s
		p.across = 1.0 + 0.06 * s
	elif t < IMPACT:
		var u2: float = (t - WINDUP) / (IMPACT - WINDUP)
		p.tilt = lerpf(0.0, LYING, u2 * u2)
		var stretch: float = sin(u2 * PI) * 0.07
		p.along = 1.0 + stretch
		p.across = 1.0 - stretch * 0.5
	elif t < SETTLE:
		var u3: float = (t - IMPACT) / (SETTLE - IMPACT)
		# Ein großer und ein kleiner Hüpfer, gedämpft.
		var hop: float = absf(sin(u3 * PI * 1.6)) * (1.0 - u3) * (1.0 - u3 * 0.4)
		p.tilt = LYING - BOUNCE_TILT * hop
		p.lift = BOUNCE_LIFT * hop
		# Aufprall: kurz gestaucht, dann ausschwingend.
		var squash: float = exp(-u3 * 6.0) * cos(u3 * PI * 3.0)
		p.along = 1.0 - 0.14 * squash
		p.across = 1.0 + 0.1 * squash
	else:
		p.tilt = LYING
		if t >= DURATION:
			p.size = 0.0
		elif t > VANISH_START:
			var v: float = (t - VANISH_START) / (DURATION - VANISH_START)
			# Erst kurz aufplustern, dann schnell weg (Cartoon-„Puff“).
			p.size = (1.0 + 0.12 * sin(minf(v * 2.0, 1.0) * PI)) * (1.0 - v * v * v)
	return p


## true, sobald die Animation vorbei ist.
static func is_done(t: float) -> bool:
	return t >= DURATION


## true, wenn zwischen [param t0] und [param t1] (s) der Aufprall liegt (für Staub und
## Kamera-Wackler genau einmal).
static func crosses_impact(t0: float, t1: float) -> bool:
	return t0 < IMPACT and t1 >= IMPACT


## Paket Q (N2: „ein 40-m-Baum wird zu einem kurzen Stammstück“): true, wenn zwischen
## [param t0] und [param t1] (s) das Verschwinden beginnt. Dann wird der liegende Baum
## „zerlegt“: Staub entlang des ganzen Stamms ([constant CUT_POINTS]) verdeckt das Schrumpfen,
## übrig bleibt das tragbare Stammstück.
static func crosses_vanish(t0: float, t1: float) -> bool:
	return t0 < VANISH_START and t1 >= VANISH_START
