class_name ToolSwing
extends RefCounted
## Bewegung des Werkzeugs in der Hand (M3 Schritt 4) als reine Zeitkurven. Keine Nodes;
## [HeldTool] legt die Werte auf seine Ruhelage.
##
## - **Axt** ([constant Style.AXE]): kurz ausholen, schneller Schlag nach vorn unten (der
##   Treffer liegt bei [constant AXE_HIT]), federnd zurück.
## - **Motorsäge** ([constant Style.SAW]): nach vorn drücken und rütteln, solange der Schnitt
##   dauert.
## - **Gehen** ([method bob]): leichtes Wippen im Schritt, im Stand fast still (Atmen).

enum Style { AXE, SAW }

const AXE_WINDUP: float = 0.08
const AXE_HIT: float = 0.15
const AXE_DURATION: float = 0.42
const SAW_DURATION: float = 0.36


## Abweichung von der Ruhelage.
class Pose:
	extends RefCounted
	## Drehung (rad) um die lokalen Achsen x (nach vorn kippen = negativ), y, z.
	var rotation: Vector3 = Vector3.ZERO
	## Verschiebung (m) in Kamerakoordinaten (−Z = vorn).
	var offset: Vector3 = Vector3.ZERO


static func duration(style: Style) -> float:
	return AXE_DURATION if style == Style.AXE else SAW_DURATION


## Pose zum Zeitpunkt [param t] (s seit dem Klick); außerhalb der Dauer die Ruhelage.
static func pose(style: Style, t: float) -> Pose:
	var p: Pose = Pose.new()
	if t <= 0.0 or t >= duration(style):
		return p
	if style == Style.SAW:
		var u: float = t / SAW_DURATION
		var push: float = sin(u * PI)
		p.offset = Vector3(0.0, -0.01 * push, -0.07 * push)
		# Rütteln: hochfrequent, deterministisch.
		p.offset += Vector3(sin(t * 157.0), sin(t * 211.0 + 1.3), 0.0) * 0.006 * push
		p.rotation = Vector3(-0.08 * push, 0.0, sin(t * 173.0) * 0.02 * push)
		return p
	if t < AXE_WINDUP:
		var w: float = _ease_out(t / AXE_WINDUP)
		p.rotation = Vector3(0.35 * w, 0.0, 0.12 * w)
		p.offset = Vector3(0.02 * w, 0.05 * w, 0.015 * w)
	elif t < AXE_HIT:
		var s: float = (t - AXE_WINDUP) / (AXE_HIT - AXE_WINDUP)
		var e: float = s * s
		p.rotation = Vector3(lerpf(0.35, -1.05, e), 0.0, lerpf(0.12, -0.12, e))
		p.offset = Vector3(lerpf(0.02, -0.05, e), lerpf(0.05, -0.08, e), lerpf(0.015, -0.14, e))
	else:
		var r: float = (t - AXE_HIT) / (AXE_DURATION - AXE_HIT)
		# Federnd zurück: kleiner Rückprall beim Treffer, dann Ruhe.
		var back: float = 1.0 - _ease_out(r)
		var recoil: float = sin(minf(r * 3.0, 1.0) * PI) * 0.12
		p.rotation = Vector3(-1.05 * back + recoil, 0.0, -0.12 * back)
		p.offset = Vector3(-0.05 * back, -0.08 * back, -0.14 * back)
	return p


## Wippen beim Gehen: [param phase] = zurückgelegter Weg (m), [param moving] 0..1
## (Gehgeschwindigkeit relativ), [param time] für das Atmen im Stand.
static func bob(phase: float, moving: float, time: float) -> Vector3:
	var m: float = clampf(moving, 0.0, 1.0)
	var step: float = phase * 1.7
	var walk: Vector3 = Vector3(cos(step) * 0.012, -absf(sin(step)) * 0.018, 0.0) * m
	var breathe: Vector3 = Vector3(0.0, sin(time * 1.6) * 0.004, 0.0) * (1.0 - m)
	return walk + breathe


static func _ease_out(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return 1.0 - (1.0 - c) * (1.0 - c)
