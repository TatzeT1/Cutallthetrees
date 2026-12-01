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
## - **Werkzeug-Leiter von ganz unten** (M5.6b), je Werkzeug eine eigene Bewegung: Zahnstocher
##   stochert ([constant Style.POKE]), Bastelschere schnippelt ([constant Style.SNIP], die
##   Klinge öffnet und schließt, [method jaw]), Taschenmesser sticht mit Dreh
##   ([constant Style.STAB]), Brotmesser säbelt ([constant Style.SLICE]), Gartenschere kneift
##   kräftig zu ([constant Style.CLIP]), Fuchsschwanz sägt hin und her
##   ([constant Style.SAW_STROKE]), Beil hackt kurz ([constant Style.CHOP]), Spaltaxt holt weit
##   über den Kopf aus ([constant Style.HEAVY]); Äxte und Kettensäge wie oben.
## - **Begutachten** ([method inspect]): nach dem Kauf hebt man das neue Werkzeug ins Bild und
##   dreht es einmal (Aktion „inspect“ eigener Modelle).
## - **Gehen** ([method bob]): leichtes Wippen im Schritt, im Stand fast still (Atmen).
##
## Welches Werkzeug eine Aufstiegsstufe zeigt, sagt [method kind_for] (M5 Teil B); die
## Bewegung eines Werkzeugs steht in `data/asset_map.json` (`held_tools`, [method style_named]).

enum Style { AXE, SAW, GRAPPLE, TABLET, POKE, SNIP, STAB, SLICE, CLIP, SAW_STROKE, CHOP, HEAVY }
## Werkzeug im Bild: Handwerkzeug bzw. Motorsäge (zu Fuß), Fällkopf am Kranarm (Kabine, Teil
## des Cockpitrahmens), Tablet (ab dem Hubsteiger). [constant Kind.AXE] steht für jedes
## Handwerkzeug (Zahnstocher bis Spaltaxt).
enum Kind { AXE, SAW, HARVESTER, TABLET }

## Namen der Bewegungen in `asset_map.json` (`held_tools[].motion`).
const STYLE_NAMES: Dictionary[String, Style] = {
	"axe": Style.AXE,
	"motor": Style.SAW,
	"poke": Style.POKE,
	"snip": Style.SNIP,
	"stab": Style.STAB,
	"slice": Style.SLICE,
	"clip": Style.CLIP,
	"saw_stroke": Style.SAW_STROKE,
	"chop": Style.CHOP,
	"heavy": Style.HEAVY,
}
## Dauer der Leiter-Bewegungen (s). Halten schlägt 4-mal je Sekunde; längere Bewegungen
## beginnen beim nächsten Schlag von vorn.
const DURATIONS: Dictionary[Style, float] = {
	Style.POKE: 0.2,
	Style.SNIP: 0.28,
	Style.STAB: 0.26,
	Style.SLICE: 0.34,
	Style.CLIP: 0.34,
	Style.SAW_STROKE: 0.38,
	Style.CHOP: 0.3,
	Style.HEAVY: 0.62,
}
## Treffpunkt der Leiter-Bewegungen als Anteil der Dauer (dort landet der Schlag sichtbar).
## Halten schlägt alle 0,25 s; ein laufender Schwung beginnt erst nach dem Treffpunkt von vorn
## ([method restart_at]), sonst käme die Spaltaxt im Dauerklick nie unten an.
const HIT_FRACTIONS: Dictionary[Style, float] = {
	Style.POKE: 0.36,
	Style.SNIP: 0.55,
	Style.STAB: 0.4,
	Style.SLICE: 0.5,
	Style.CLIP: 0.55,
	Style.SAW_STROKE: 0.5,
	Style.CHOP: 0.36,
	Style.HEAVY: 0.55,
}
## Begutachten nach dem Kauf (s).
const INSPECT_DURATION: float = 1.6

const AXE_WINDUP: float = 0.08
const AXE_HIT: float = 0.15
const AXE_DURATION: float = 0.42
const SAW_DURATION: float = 0.36
const GRAPPLE_DURATION: float = 0.7
const TABLET_DURATION: float = 0.3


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
		Style.TABLET:
			return TABLET_DURATION
		_:
			return DURATIONS.get(style, AXE_DURATION)


## Zeitpunkt (s), an dem der Schlag der Bewegung sichtbar trifft (Leiter-Bewegungen; sonst 0,
## d. h. jeder Klick beginnt von vorn wie bisher).
static func hit_time(style: Style) -> float:
	return HIT_FRACTIONS.get(style, 0.0) * duration(style)


## true, wenn ein neuer Schlag den laufenden Schwung bei [param t] s (INF = keiner läuft)
## neu starten darf: erst ab dem Treffpunkt, damit jeder gezeigte Schwung auch trifft.
static func may_restart(style: Style, t: float) -> bool:
	return t >= hit_time(style)


## Bewegung zum Namen aus `asset_map.json` (unbekannt: Axt).
static func style_named(motion: String) -> Style:
	return STYLE_NAMES.get(motion, Style.AXE)


## true für eine bekannte Bewegung (Prüfung der asset_map).
static func is_motion(motion: String) -> bool:
	return STYLE_NAMES.has(motion)


## Werkzeug der Aufstiegsstufe [param stage] (0-basiert) mit der Bewegung [param foot] des
## Werkzeugs zu Fuß: zu Fuß Handwerkzeug bzw. bei [constant Style.SAW] die Kettensäge, in der
## Kabine der Fällkopf, darüber das Tablet.
static func kind_for(stage: int, foot: Style) -> Kind:
	if stage <= 0:
		return Kind.SAW if foot == Style.SAW else Kind.AXE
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
	if DURATIONS.has(style):
		return _ladder(style, t / duration(style))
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


## Öffnung der Schneiden (0 = zu, 1 = ganz offen) bei Scheren ([constant Style.SNIP],
## [constant Style.CLIP]) zum Zeitpunkt [param t]; in Ruhe leicht geöffnet.
static func jaw(style: Style, t: float) -> float:
	const REST: float = 0.35
	if style != Style.SNIP and style != Style.CLIP:
		return 0.0
	if t <= 0.0 or t >= duration(style):
		return REST
	var u: float = t / duration(style)
	# Erst weit auf, dann schnell zu (Schnitt), dann zurück in die Ruhe.
	if u < 0.4:
		return lerpf(REST, 1.0, _ease_out(u / 0.4))
	if u < 0.55:
		return lerpf(1.0, 0.0, (u - 0.4) / 0.15)
	return lerpf(0.0, REST, _ease_out((u - 0.55) / 0.45))


## Begutachten nach dem Kauf: das Werkzeug zur Bildmitte heben, einmal drehen und kippen, dann
## zurück. [param t] in s seit Beginn; außerhalb von [constant INSPECT_DURATION] die Ruhelage.
static func inspect(t: float) -> Pose:
	var p: Pose = Pose.new()
	if t <= 0.0 or t >= INSPECT_DURATION:
		return p
	var u: float = t / INSPECT_DURATION
	var lift: float = sin(clampf(u * 1.15, 0.0, 1.0) * PI)
	p.offset = Vector3(-0.12, 0.1, 0.12) * lift
	p.rotation = Vector3(0.25 * lift, sin(u * TAU) * 0.9 * lift, -0.35 * lift)
	return p


## Begutachten mit Hand (Paket Q, H4): Die Hand dreht das Werkzeug im Handgelenk um die Achse des
## Unterarms (hin und zurück) und hebt es leicht zur Bildmitte; der Arm bleibt unten rechts, Klinge
## bzw. Kopf bleiben im Bild (das Anheben von [method inspect] schöbe lange Werkzeuge oben aus dem
## Bild, eine Drehung um die Kamera-Achsen höbe den Unterarm quer durchs Bild).
## Ergebnis: rotation.x = Drehwinkel um den Unterarm (rad), offset = Verschiebung (Kamera).
static func inspect_hand(t: float) -> Pose:
	var p: Pose = Pose.new()
	if t <= 0.0 or t >= INSPECT_DURATION:
		return p
	var u: float = t / INSPECT_DURATION
	var lift: float = sin(clampf(u * 1.15, 0.0, 1.0) * PI)
	p.offset = Vector3(-0.04, 0.03, 0.05) * lift
	p.rotation = Vector3((0.35 + 0.9 * sin(u * TAU)) * lift, 0.0, 0.0)
	return p
	var u: float = t / INSPECT_DURATION
	var lift: float = sin(clampf(u * 1.15, 0.0, 1.0) * PI)
	p.offset = Vector3(-0.05, 0.0, 0.04) * lift
	p.rotation = Vector3(0.12 * lift, sin(u * TAU) * 0.6 * lift, 0.5 * lift)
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


## Bewegungen der Werkzeug-Leiter (M5.6b), [param u] = Anteil der Dauer (0..1).
static func _ladder(style: Style, u: float) -> Pose:
	var p: Pose = Pose.new()
	var arc: float = sin(u * PI)
	match style:
		Style.POKE:
			# Kurz zurück, schnell nach vorn stochern, zittrig zurück.
			var k: float = sin(minf(u * 1.4, 1.0) * PI)
			p.offset = Vector3(0.0, 0.004 * sin(u * 40.0), -0.09 * k)
			p.rotation = Vector3(-0.08 * k, 0.0, 0.05 * sin(u * 31.0) * k)
		Style.SNIP:
			p.offset = Vector3(-0.01 * arc, 0.0, -0.05 * arc)
			p.rotation = Vector3(-0.1 * arc, 0.0, 0.12 * arc)
		Style.STAB:
			# Stoßen mit einer Vierteldrehung des Handgelenks.
			var k: float = sin(minf(u * 1.25, 1.0) * PI)
			p.offset = Vector3(-0.02 * k, -0.01 * k, -0.12 * k)
			p.rotation = Vector3(-0.15 * k, 0.0, 0.7 * k)
		Style.SLICE:
			# Säbeln: zweimal vor und zurück, leicht nach unten gedrückt.
			var w: float = sin(u * TAU * 2.0)
			p.offset = Vector3(0.015 * w, -0.025 * arc, -0.07 * w * arc)
			p.rotation = Vector3(-0.12 * arc, 0.08 * w, 0.0)
		Style.CLIP:
			p.offset = Vector3(0.0, -0.02 * arc, -0.07 * arc)
			p.rotation = Vector3(-0.18 * arc, 0.0, -0.08 * arc)
		Style.SAW_STROKE:
			# Ein langer Zug: vor, zurück, vor (Sägezähne greifen auf dem Rückweg).
			var w: float = sin(u * TAU * 1.5)
			p.offset = Vector3(0.0, -0.02 * arc, -0.11 * w * arc)
			p.rotation = Vector3(-0.1 * arc, 0.0, 0.04 * w)
		Style.CHOP:
			# Wie die Axt, aber kurz und flach aus dem Handgelenk.
			var a: Pose = pose(Style.AXE, u * AXE_DURATION)
			p.rotation = a.rotation * 0.7
			p.offset = a.offset * 0.6
		Style.HEAVY:
			# Weit über den Kopf ausholen, Pause, wuchtig nach unten, Nachfedern.
			if u < 0.35:
				var w: float = _ease_out(u / 0.35)
				p.rotation = Vector3(0.75 * w, 0.0, 0.05 * w)
				p.offset = Vector3(0.0, 0.12 * w, 0.06 * w)
			elif u < 0.55:
				var s: float = (u - 0.35) / 0.2
				var e: float = s * s
				p.rotation = Vector3(lerpf(0.75, -1.25, e), 0.0, lerpf(0.05, -0.1, e))
				p.offset = Vector3(0.0, lerpf(0.12, -0.12, e), lerpf(0.06, -0.16, e))
			else:
				var r: float = (u - 0.55) / 0.45
				var back: float = 1.0 - _ease_out(r)
				var shake: float = sin(r * 40.0) * 0.04 * back
				p.rotation = Vector3(-1.25 * back + shake, 0.0, -0.1 * back)
				p.offset = Vector3(0.0, -0.12 * back, -0.16 * back)
	return p


static func _ease_out(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return 1.0 - (1.0 - c) * (1.0 - c)
