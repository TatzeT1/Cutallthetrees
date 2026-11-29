class_name ToolSwing
extends RefCounted
## Bewegung des Werkzeugs in der Hand (M3 Schritt 4) als reine Zeitkurven. Keine Nodes;
## [HeldTool] legt die Werte auf seine Ruhelage.
##
## - **Axt** ([constant Style.AXE]): kurz ausholen, schneller Schlag nach vorn unten (der
##   Treffer liegt bei [constant AXE_HIT]), federnd zurück.
## - **Motorsäge** ([constant Style.SAW]): nach vorn drücken und rütteln, solange der Schnitt
##   dauert.
## - **Fällkopf** ([constant Style.GRAPPLE], Harvester-Kabine, M5): der Kranarm nickt zum
##   Stamm, der Kopf rüttelt beim Sägen und federt zurück.
## - **Tablet** ([constant Style.TABLET], ab dem Hubsteiger, M5): kurzes Antippen, das Gerät
##   wippt nach hinten, der Knopf sinkt ein.
## - **Gehen** ([method bob]): leichtes Wippen im Schritt, im Stand fast still (Atmen).
##
## Welches Werkzeug eine Aufstiegsstufe zeigt, sagt [method kind_for] (M5 Teil B).

enum Style { AXE, SAW, GRAPPLE, TABLET }
## Werkzeug im Bild: Axt bzw. Motorsäge (zu Fuß), Fällkopf am Kranarm (Kabine, Teil des
## Cockpitrahmens), Tablet (ab dem Hubsteiger).
enum Kind { AXE, SAW, HARVESTER, TABLET }

const AXE_WINDUP: float = 0.08
const AXE_HIT: float = 0.15
const AXE_DURATION: float = 0.42
const SAW_DURATION: float = 0.36
const GRAPPLE_DURATION: float = 0.7
const TABLET_DURATION: float = 0.3
## Klick-Werkzeuge in balance.json (0..3); ab dieser Stufe die Motorsäge.
const SAW_LEVEL: int = 3


## Abweichung von der Ruhelage.
class Pose:
	extends RefCounted
	## Drehung (rad) um die lokalen Achsen x (nach vorn kippen = negativ), y, z.
	var rotation: Vector3 = Vector3.ZERO
	## Verschiebung (m) in Kamerakoordinaten (−Z = vorn).
	var offset: Vector3 = Vector3.ZERO


static func duration(style: Style) -> float:
	match style:
		Style.AXE:
			return AXE_DURATION
		Style.SAW:
			return SAW_DURATION
		Style.GRAPPLE:
			return GRAPPLE_DURATION
		_:
			return TABLET_DURATION


## Werkzeug der Aufstiegsstufe [param stage] (0-basiert) beim Klick-Werkzeug
## [param tool_level] (Index in tools aus balance.json): zu Fuß Axt bzw. ab
## [constant SAW_LEVEL] die Motorsäge, in der Kabine der Fällkopf, darüber das Tablet.
static func kind_for(stage: int, tool_level: int) -> Kind:
	if stage <= 0:
		return Kind.SAW if tool_level >= SAW_LEVEL else Kind.AXE
	if stage == 1:
		return Kind.HARVESTER
	return Kind.TABLET


## Bewegungsart zu einem Werkzeug.
static func style_for(kind: Kind) -> Style:
	match kind:
		Kind.AXE:
			return Style.AXE
		Kind.SAW:
			return Style.SAW
		Kind.HARVESTER:
			return Style.GRAPPLE
		_:
			return Style.TABLET


## Pose zum Zeitpunkt [param t] (s seit dem Klick); außerhalb der Dauer die Ruhelage.
static func pose(style: Style, t: float) -> Pose:
	var p: Pose = Pose.new()
	if t <= 0.0 or t >= duration(style):
		return p
	if style == Style.GRAPPLE:
		return _grapple(t)
	if style == Style.TABLET:
		var k: float = sin(clampf(t / TABLET_DURATION, 0.0, 1.0) * PI)
		p.rotation = Vector3(0.12 * k, 0.0, 0.0)
		p.offset = Vector3(0.0, -0.006 * k, 0.012 * k)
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


## Fällkopf: zum Stamm nicken (Drehung um x nach unten), sägen (Rütteln), zurückfedern.
static func _grapple(t: float) -> Pose:
	var p: Pose = Pose.new()
	var u: float = t / GRAPPLE_DURATION
	var reach: float = sin(minf(u * 1.6, 1.0) * PI * 0.5)
	if u > 0.62:
		reach = 1.0 - _ease_out((u - 0.62) / 0.38)
	var cut: float = sin(clampf((u - 0.2) / 0.45, 0.0, 1.0) * PI)
	p.rotation = Vector3(-0.22 * reach, 0.0, sin(t * 140.0) * 0.012 * cut)
	p.offset = Vector3(sin(t * 190.0) * 0.015 * cut, -0.25 * reach, -0.35 * reach)
	return p


static func _ease_out(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return 1.0 - (1.0 - c) * (1.0 - c)
