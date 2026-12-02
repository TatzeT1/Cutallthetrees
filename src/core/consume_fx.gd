class_name ConsumeFx
extends RefCounted
## Darstellung der Verbrauchsgüter (M6 Teil 1, FORTSCHRITT 3.6): Zeitleisten der Hand-Animation
## (Trinken, Rauchpause, Flachmann) und die dezenten Nebenwirkungs-Effekte (Schwanken, Farbstich,
## Dunst) als reine Funktionen der Zeit bzw. der Buffs im Spielstand. Keine Nodes, keine
## Spiellogik: Was wirkt, entscheidet [Character]; die Darstellung liest nur und reagiert auf das
## Ereignis `character/consume` (Regel R9).
##
## Ton: keine Marken, kein Warntext, keine Verherrlichung. Die Effekte sind weich und lassen sich
## in den Einstellungen abschalten ([BodyFxSetting]).

const KIND_DRINK: String = "drink"
const KIND_SMOKE: String = "smoke"
const KIND_FLASK: String = "flask"

## Dauer der Animation in s (die Rauchpause dauert fünf Sekunden, FORTSCHRITT 3.6).
const DURATION: Dictionary[String, float] = {
	KIND_DRINK: 3.7,
	KIND_SMOKE: 5.0,
	KIND_FLASK: 3.2,
}
## Zeitpunkt (s), an dem der Gegenstand losgelassen wird (leere Flasche fällt, Kippe fliegt);
## beim Flachmann wandert er in die Jackentasche (kein Loslassen).
const RELEASE_AT: Dictionary[String, float] = {
	KIND_DRINK: 2.85,
	KIND_SMOKE: 4.45,
	KIND_FLASK: -1.0,
}
## Gewichte der Buffs für das Schwanken (Summe wird auf 1 begrenzt). Alles sehr dezent.
const SWAY_WEIGHT: Dictionary[String, float] = {
	"beer": 0.3,
	"residual": 0.3,
	"hangover": 0.2,
	"flask": 0.45,
	"flask_after": 0.55,
}
## Stärke des Dunsts (Rauch) bei laufendem Buff.
const HAZE_WEIGHT: Dictionary[String, float] = {
	"smoke": 0.45,
	"lung": 0.06,
}
## Einfluss der Pegel auf die Bildschärfe und den Farbstich (Anteil des Schwankens).
## Dauer des Hereinkommens bzw. Hinausgehens der Hand (s).
const AWAY_TIME: float = 0.4
const TINT_PER_SWAY: float = 0.55
const BLUR_PER_SWAY: float = 0.5


## Zustand der Hand zu einem Zeitpunkt der Animation.
class Beat:
	extends RefCounted
	## Hand zum Mund gehoben (0 = Ruhelage unten rechts, 1 = oben).
	var lift: float = 0.0
	## Flasche gekippt (0 = aufrecht, 1 = Trinkwinkel).
	var tilt: float = 0.0
	## Bügelverschluss offen (0..1).
	var open: float = 0.0
	## Zigarette am Mund, Zug (0..1); lässt die Glut aufleuchten.
	var draw: float = 0.0
	## Wie weit der Gegenstand nach dem Loslassen schon unterwegs ist (s), −1 = noch in der Hand.
	var released: float = -1.0
	## Rauch, der gerade aus dem Mund kommt (Partikel je Sekunde, 0 = keiner).
	var exhale: float = 0.0
	## Rauchfaden aus der Glut (Partikel je Sekunde).
	var wisp: float = 0.0
	## Leere Flasche statt voller (nach dem Trinken).
	var empty: bool = false
	## Hand und Gegenstand in der Tasche verschwunden (Flachmann am Ende).
	var stowed: bool = false
	## Hand außerhalb des Bildes unten (1 = ganz weg, am Anfang und Ende der Animation).
	var away: float = 1.0
	## Hand ist noch im Bild (false: Animation vorbei).
	var active: bool = true


## Eigenschaften der Nebenwirkungs-Effekte zu einem Zeitpunkt.
class Look:
	extends RefCounted
	## Schwanken 0..1 (leichtes Rollen und Nicken der Kamera).
	var sway: float = 0.0
	## Warmer Farbstich 0..1.
	var tint: float = 0.0
	## Weiche Unschärfe bzw. Doppelbild 0..1.
	var blur: float = 0.0
	## Grauer Dunst 0..1 (Rauch).
	var haze: float = 0.0

	func is_off() -> bool:
		return sway < 0.001 and tint < 0.001 and blur < 0.001 and haze < 0.001


## Art der Animation zum Verbrauchsgut [param item] ("" = keine Darstellung).
static func kind_of(item: String) -> String:
	match item:
		"beer":
			return KIND_DRINK
		"cig":
			return KIND_SMOKE
		"flask":
			return KIND_FLASK
	return ""


## Dauer der Animation [param kind] (s), 0 für unbekannte Arten.
static func duration(kind: String) -> float:
	return DURATION.get(kind, 0.0)


## Sanfte Rampe 0..1 zwischen [param a] und [param b] (Sekunden), Smoothstep.
static func ramp(t: float, a: float, b: float) -> float:
	if b <= a:
		return 1.0 if t >= b else 0.0
	return smoothstep(0.0, 1.0, clampf((t - a) / (b - a), 0.0, 1.0))


## Zustand der Hand der Animation [param kind] nach [param t] Sekunden.
static func beat(kind: String, t: float) -> Beat:
	var b: Beat = Beat.new()
	if t >= duration(kind) or t < 0.0:
		b.active = false
		b.released = _released_since(kind, t)
		b.empty = kind == KIND_DRINK
		return b
	match kind:
		KIND_DRINK:
			_drink(b, t)
		KIND_SMOKE:
			_smoke(b, t)
		KIND_FLASK:
			_flask(b, t)
	var d: float = duration(kind)
	b.away = 1.0 - ramp(t, 0.0, AWAY_TIME) + ramp(t, d - AWAY_TIME - 0.05, d - 0.05)
	b.released = _released_since(kind, t)
	return b


static func _released_since(kind: String, t: float) -> float:
	var at: float = RELEASE_AT.get(kind, -1.0)
	return t - at if at >= 0.0 and t >= at else -1.0


## Trinken: heben, Bügel auf, kippen, trinken (leichtes Auf und Ab), zurück, leere Flasche
## wird losgelassen und fällt aus dem Bild, die Hand geht zurück.
static func _drink(b: Beat, t: float) -> void:
	var raise: float = ramp(t, 0.0, 0.75)
	var lower: float = ramp(t, 2.55, 3.4)
	b.lift = raise * (1.0 - lower)
	b.open = ramp(t, 0.3, 0.55)
	b.tilt = ramp(t, 0.7, 1.15) * (1.0 - ramp(t, 2.25, 2.7))
	# Schlucken: zwei sanfte Bewegungen während des Trinkens.
	if t > 1.15 and t < 2.25:
		b.tilt += 0.05 * sin((t - 1.15) * TAU * 1.4) + 0.03
	b.empty = t >= 2.0
	if t >= RELEASE_AT[KIND_DRINK]:
		b.stowed = true


## Rauchpause: Hand zum Mund, Zug mit Glut, ausatmen (Rauch vor dem Bild), Hand unten mit
## Rauchfaden, zweiter Zug, ausatmen, die Kippe wird weggeschnippt.
static func _smoke(b: Beat, t: float) -> void:
	var raise: float = ramp(t, 0.0, 0.65)
	var lower1: float = ramp(t, 1.45, 2.05)
	var raise2: float = ramp(t, 2.9, 3.4)
	var lower2: float = ramp(t, 3.95, 4.45)
	b.lift = raise * (1.0 - lower1) + raise2 * (1.0 - lower2)
	b.lift = clampf(b.lift, 0.0, 1.0)
	b.draw = (
		ramp(t, 0.55, 1.0) * (1.0 - ramp(t, 1.15, 1.5))
		+ ramp(t, 3.15, 3.55) * (1.0 - ramp(t, 3.7, 4.0))
	)
	b.draw = clampf(b.draw, 0.0, 1.0)
	# Ausatmen: kurz nach dem Zug, der Rauch steigt vor dem Gesicht auf.
	if t > 1.3 and t < 2.4:
		b.exhale = 26.0 * (1.0 - ramp(t, 1.8, 2.4))
	elif t > 3.85 and t < 4.9:
		b.exhale = 22.0 * (1.0 - ramp(t, 4.3, 4.9))
	b.wisp = 7.0 if t < RELEASE_AT[KIND_SMOKE] else 0.0
	b.stowed = t >= RELEASE_AT[KIND_SMOKE]


## Flachmann: heben, kippen, einen Schluck, zurück, in die Jackentasche.
static func _flask(b: Beat, t: float) -> void:
	var raise: float = ramp(t, 0.0, 0.7)
	var lower: float = ramp(t, 2.2, 3.0)
	b.lift = raise * (1.0 - lower)
	b.tilt = ramp(t, 0.65, 1.0) * (1.0 - ramp(t, 1.75, 2.15))
	if t > 1.0 and t < 1.75:
		b.tilt += 0.04 * sin((t - 1.0) * TAU * 1.5)
	b.open = 1.0
	b.stowed = t >= 2.95


## Schwanken, Farbstich, Unschärfe und Dunst für den Spieler [param p] im Takt [param at].
## Reine Rechnung aus den Buffs; [param strength] (0..1) ist die Einstellung (0 = aus).
static func look(p: PlayerState, at: int, strength: float = 1.0) -> Look:
	var out: Look = Look.new()
	if p == null or strength <= 0.0:
		return out
	var sway: float = 0.0
	var haze: float = 0.0
	for b: Array in p.buffs:
		var from: int = b[1]
		var until: int = b[2]
		if at < from or at >= until:
			continue
		var id: String = b[0]
		var stacks: int = maxi(b[3] as int, 1)
		var ws: float = SWAY_WEIGHT.get(id, 0.0)
		var wh: float = HAZE_WEIGHT.get(id, 0.0)
		sway += ws * minf(stacks, 2.0)
		haze += wh * minf(stacks, 6.0)
	var k: float = clampf(strength, 0.0, 1.0)
	out.sway = clampf(sway, 0.0, 1.0) * k
	out.tint = out.sway * TINT_PER_SWAY
	out.blur = out.sway * BLUR_PER_SWAY
	out.haze = clampf(haze, 0.0, 0.6) * k
	return out


## Kamerawinkel (rad: Nicken, Gieren, Rollen) des leichten Schwankens zur Zeit [param t] bei
## Stärke [param k] (0..1): langsam, höchstens etwa ein Grad.
static func sway_angles(t: float, k: float) -> Vector3:
	var roll: float = sin(t * 0.85) * 0.014 + sin(t * 0.37 + 1.3) * 0.008
	var pitch: float = sin(t * 0.61 + 0.7) * 0.007
	var yaw: float = sin(t * 0.43 + 2.1) * 0.006
	return Vector3(pitch, yaw, roll) * k
