class_name SkyPalette
extends RefCounted
## Farben und Helligkeiten von Nacht, Dämmerung, Regen, Gewitter und Morgennebel (M5.13 Punkt 4):
## reine Abbildung [SkyLook] -> Farben/Faktoren, ohne Nodes ([WorldLook] überträgt sie auf
## Environment, Himmel und Sonne). Stil Cartoon: die Nacht ist blau und lesbar, nie schwarz;
## Gewitter drücken Himmel und Licht grau-blau, ohne den Wald zu verschlucken. Bei Mittag und
## klarem Himmel ändert nichts etwas (alle Faktoren 1, alle Farben unverändert).

const NIGHT_TOP: Color = Color(0.035, 0.07, 0.2)
const NIGHT_HORIZON: Color = Color(0.12, 0.22, 0.44)
const NIGHT_STORM_TOP: Color = Color(0.05, 0.07, 0.13)
const NIGHT_STORM_HORIZON: Color = Color(0.1, 0.14, 0.22)
const TWILIGHT_HORIZON: Color = Color(1.0, 0.56, 0.34)
const TWILIGHT_TOP: Color = Color(0.36, 0.34, 0.68)
const STORM_TOP: Color = Color(0.21, 0.26, 0.33)
const STORM_HORIZON: Color = Color(0.4, 0.46, 0.5)
const MIST_COLOR: Color = Color(0.86, 0.93, 0.94)
const MIST_WARM: Color = Color(1.0, 0.86, 0.72)
const NIGHT_FOG: Color = Color(0.1, 0.18, 0.36)
const NIGHT_AMBIENT: Color = Color(0.34, 0.48, 0.92)
const STORM_AMBIENT: Color = Color(0.5, 0.58, 0.7)
const MOON_LIGHT: Color = Color(0.64, 0.76, 1.0)
const SUN_LOW: Color = Color(1.0, 0.6, 0.32)
const CLOUD_LIGHT_NIGHT: Color = Color(0.25, 0.31, 0.54)
const CLOUD_SHADE_NIGHT: Color = Color(0.12, 0.17, 0.34)
const CLOUD_LIGHT_STORM: Color = Color(0.5, 0.54, 0.6)
const CLOUD_SHADE_STORM: Color = Color(0.22, 0.26, 0.32)
const FLASH_COLOR: Color = Color(0.82, 0.88, 1.0)
## Mondlicht (Energie der Sonnen-Lichtquelle bei vollem Mond) und Nacht-Umgebungslicht (Energie).
const MOON_ENERGY: float = 0.78
const NIGHT_AMBIENT_ENERGY: float = 0.85
## Anteil, um den Wolken das Sonnenlicht dämpfen (Regen, Gewitter).
const CLOUD_SUN_CUT: float = 0.72
## Blitz: Zusatz-Energie auf Licht und Umgebungslicht bei voller Stärke.
const FLASH_SUN_ENERGY: float = 2.2
const FLASH_AMBIENT_ENERGY: float = 1.0
## Nebel: Dichtefaktor je Einheit Regen/Gewitter/Morgennebel/Nacht.
const FOG_RAIN: float = 0.9
const FOG_STORM: float = 0.7
const FOG_MIST: float = 7.0
const FOG_NIGHT: float = 0.2
## Morgennebel verschwindet mit der Augenhöhe (m): voll bis [constant MIST_FULL_H], weg ab
## [constant MIST_GONE_H].
const MIST_FULL_H: float = 25.0
const MIST_GONE_H: float = 150.0


## Himmel oben: Tagfarbe [param day_top] nach Wetter, Dämmerung und Nacht.
static func sky_top(day_top: Color, l: SkyLook) -> Color:
	var c: Color = day_top.lerp(STORM_TOP, l.cloud * 0.85)
	c = c.lerp(TWILIGHT_TOP, l.twilight * 0.55 * (1.0 - l.cloud * 0.6))
	c = c.lerp(MIST_COLOR.darkened(0.08), l.mist * 0.3)
	return c.lerp(NIGHT_TOP.lerp(NIGHT_STORM_TOP, l.cloud), l.night())


## Himmel am Horizont (und Boden unter dem Horizont): wie [method sky_top].
static func sky_horizon(day_horizon: Color, l: SkyLook) -> Color:
	var c: Color = day_horizon.lerp(STORM_HORIZON, l.cloud * 0.8)
	c = c.lerp(TWILIGHT_HORIZON, l.twilight * 0.8 * (1.0 - l.cloud * 0.5))
	var mist_c: Color = MIST_COLOR.lerp(MIST_WARM, l.twilight * 0.5 + (1.0 - l.day) * 0.2)
	c = c.lerp(mist_c, l.mist * 0.8)
	return c.lerp(NIGHT_HORIZON.lerp(NIGHT_STORM_HORIZON, l.cloud), l.night())


## Nebelfarbe: folgt dem Horizont, nachts dunkelblau.
static func fog_color(day_fog: Color, l: SkyLook) -> Color:
	var c: Color = day_fog.lerp(STORM_HORIZON, l.cloud * 0.7)
	c = c.lerp(TWILIGHT_HORIZON.lerp(day_fog, 0.35), l.twilight * 0.55)
	c = c.lerp(MIST_COLOR.lerp(MIST_WARM, l.twilight * 0.6), l.mist * 0.85)
	return c.lerp(NIGHT_FOG.lerp(NIGHT_STORM_HORIZON, l.cloud * 0.6), l.night())


## Faktor auf die Nebeldichte des Standorts; Morgennebel nur in Bodennähe ([param eye_height]).
static func fog_scale(l: SkyLook, eye_height: float) -> float:
	var low: float = 1.0 - smoothstep(MIST_FULL_H, MIST_GONE_H, maxf(eye_height, 0.0))
	return (
		1.0
		+ FOG_RAIN * l.rain
		+ FOG_STORM * l.storm
		+ FOG_MIST * l.mist * low
		+ FOG_NIGHT * l.night()
	)


## Umgebungslicht: Farbe aus der Tagfarbe [param day_color], nachts blau, im Gewitter grau-blau.
static func ambient_color(day_color: Color, l: SkyLook) -> Color:
	var c: Color = day_color.lerp(STORM_AMBIENT, l.cloud * 0.6)
	c = c.lerp(TWILIGHT_TOP.lerp(TWILIGHT_HORIZON, 0.35), l.twilight * 0.35)
	return c.lerp(NIGHT_AMBIENT, l.night())


## Energie des Umgebungslichts aus der Tagenergie [param day_energy].
static func ambient_energy(day_energy: float, l: SkyLook) -> float:
	var e: float = day_energy * (1.0 - 0.15 * l.cloud)
	return lerpf(e, NIGHT_AMBIENT_ENERGY * (1.0 - 0.25 * l.cloud), l.night())


## Sonnenfarbe aus [param base]: tief stehend orange.
static func sun_color(base: Color, l: SkyLook) -> Color:
	var low: float = 1.0 - smoothstep(0.0, 0.35, sin(l.sun_elev))
	return base.lerp(SUN_LOW, low * 0.85)


## Faktor auf die Sonnen-Energie: 0 unter dem Horizont, 1 ab etwa 17° Höhe, durch Wolken gedämpft.
static func sun_energy(l: SkyLook) -> float:
	return smoothstep(0.0, 0.3, sin(l.sun_elev)) * (1.0 - CLOUD_SUN_CUT * l.cloud)


## Energie des Mondlichts (die Lichtquelle schwenkt nachts auf den Mond).
static func moon_energy(l: SkyLook) -> float:
	return MOON_ENERGY * smoothstep(0.7, 1.0, l.night()) * (1.0 - 0.45 * l.cloud)


## Blitzstärke 0..1 aus der Zeit [param t] seit dem Einschlag (s): zwei schnelle Pulse und
## Nachglimmen. Negativ oder sehr groß: 0.
static func flash(t: float) -> float:
	if t < 0.0 or t > 0.9:
		return 0.0
	var a: float = exp(-t / 0.07)
	var b: float = 0.75 * exp(-absf(t - 0.2) / 0.05) if t > 0.1 else 0.0
	var tail: float = 0.25 * exp(-t / 0.35)
	return clampf(maxf(a, b) + tail, 0.0, 1.0)


## Sterne: 0 bei Tag, Wolken und Nebel löschen sie.
static func star_amount(l: SkyLook) -> float:
	return smoothstep(0.55, 1.0, l.night()) * (1.0 - l.cloud) * (1.0 - l.mist)


## Wolkenfarben (hell, Schatten) für den Himmel.
static func cloud_light(day_light: Color, l: SkyLook) -> Color:
	var c: Color = day_light.lerp(CLOUD_LIGHT_STORM, l.cloud * 0.8)
	c = c.lerp(TWILIGHT_HORIZON.lerp(Color.WHITE, 0.4), l.twilight * 0.35)
	return c.lerp(CLOUD_LIGHT_NIGHT, l.night())


static func cloud_shade(day_shade: Color, l: SkyLook) -> Color:
	var c: Color = day_shade.lerp(CLOUD_SHADE_STORM, l.cloud * 0.85)
	return c.lerp(CLOUD_SHADE_NIGHT, l.night())


## Deckungsgrad der Wolken 0..1 (Regen und Gewitter schließen die Wolkendecke).
static func cloud_cover(l: SkyLook) -> float:
	return clampf(l.cloud * 1.15, 0.0, 1.0)
