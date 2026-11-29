class_name WorldMood
extends RefCounted
## Welt-Feedback (Plan 2.4 und 3.4, M3 Schritt 3): reine Abbildung Fortschritt -> Stimmung
## der Welt. Keine Nodes; [GameWorld] überträgt das Ergebnis auf Himmel, Nebel, Sonne,
## Sättigung und den Boden-Shader.
##
## Grundlage ist der logarithmische Fortschritt p = log10(1 + gefällt) / log10(1 + Ziel)
## (wie die Log-Leiste im HUD, Plan 2.4), damit sich die Stimmung in jeder Stufe sichtbar
## ändert und nicht erst in den letzten Minuten.
## - **Boden** ([member ground_state]): gerodeter Boden von sattem Grün (frisch, Gras und
##   Farnreste) über Beige (ausgetrocknet) zu Grau (ausgelaugt). Die Front ist immer etwas
##   frischer als das alte Rodungsland ([member ground_fresh], [member ground_old]).
## - **Smog** ([member smog]): ab etwa Stufe 3 bräunlicher Dunst in Nebel und Himmel, die
##   Sonne wird wärmer und schwächer, der Nebel dichter.
## - **Sättigung** ([member saturation]): anfangs leicht überhöht (Cartoon-Look), am Ende
##   deutlich entsättigt.
## Ton-Regel: nüchtern, kein Endzeit-Look; der Wald selbst bleibt grün.

## Bodenfarben (sRGB) der Zustände 0 (satt grün), 0,5 (beige), 1 (grau).
const GROUND_LUSH: Color = Color(0.34, 0.64, 0.2)
const GROUND_BEIGE: Color = Color(0.84, 0.7, 0.47)
const GROUND_GREY: Color = Color(0.66, 0.65, 0.62)
## Smogfarbe (sRGB) für Nebel und Horizont.
const SMOG_COLOR: Color = Color(0.74, 0.65, 0.48)
## Sonnenfarbe ohne und mit vollem Smog.
const SUN_CLEAN: Color = Color(1.0, 0.93, 0.8)
const SUN_SMOG: Color = Color(1.0, 0.76, 0.52)
## Fortschritt, ab dem der Boden vergraut bzw. bis zu dem er vollständig grau ist.
const GROUND_START: float = 0.2
const GROUND_END: float = 0.94
## Fortschritt, ab dem Smog aufzieht (etwa Stufe 3) und ab dem er voll ist.
const SMOG_START: float = 0.36
const SMOG_END: float = 1.0
## Altes Rodungsland ist weiter: Zustand × Faktor + Versatz.
const OLD_GROUND_FACTOR: float = 1.4
const OLD_GROUND_OFFSET: float = 0.04
const SATURATION_START: float = 1.12
const SATURATION_END: float = 0.84

## Logarithmischer Fortschritt 0..1.
var progress: float = 0.0
## Bodenzustand 0 (satt grün) .. 1 (grau).
var ground_state: float = 0.0
## Bodenfarbe an der Front und auf altem Rodungsland (sRGB).
var ground_fresh: Color = GROUND_LUSH
var ground_old: Color = GROUND_LUSH
## Smog 0..1.
var smog: float = 0.0
## Farbsättigung der Szene (1 = neutral).
var saturation: float = SATURATION_START
## Faktor auf die Nebeldichte des Standorts.
var fog_density_scale: float = 1.0
## Anteil der Smogfarbe in Nebel und Horizont 0..1.
var haze: float = 0.0
## Sonnenfarbe (sRGB) und Faktor auf die Sonnenenergie.
var sun_color: Color = SUN_CLEAN
var sun_energy_scale: float = 1.0


## Logarithmischer Fortschritt p = log10(1 + gefällt) / log10(1 + Ziel), begrenzt auf 0..1.
static func progress_of(felled: float, target: float) -> float:
	if not (target > 0.0) or not (felled > 0.0) or not is_finite(felled):
		return 0.0
	return clampf(log(1.0 + felled) / log(1.0 + target), 0.0, 1.0)


## Stimmung für [param felled] von [param target] Bäumen.
static func compute(felled: float, target: float) -> WorldMood:
	return from_progress(progress_of(felled, target))


## Stimmung für den logarithmischen Fortschritt [param p] (0..1).
static func from_progress(p: float) -> WorldMood:
	var m: WorldMood = WorldMood.new()
	m.progress = clampf(p, 0.0, 1.0)
	m.ground_state = ground_state_at(m.progress)
	m.ground_fresh = ground_color(m.ground_state)
	m.ground_old = ground_color(m.ground_state * OLD_GROUND_FACTOR + OLD_GROUND_OFFSET)
	m.smog = smoothstep(SMOG_START, SMOG_END, m.progress)
	m.saturation = lerpf(
		SATURATION_START, SATURATION_END, smoothstep(SMOG_START - 0.08, SMOG_END, m.progress)
	)
	m.fog_density_scale = 1.0 + 0.6 * m.smog
	m.haze = 0.5 * m.smog
	m.sun_color = SUN_CLEAN.lerp(SUN_SMOG, m.smog * 0.8)
	m.sun_energy_scale = 1.0 - 0.22 * m.smog
	return m


## Bodenzustand 0..1 beim Fortschritt [param p] (sanfter Verlauf zwischen
## [constant GROUND_START] und [constant GROUND_END]).
static func ground_state_at(p: float) -> float:
	var x: float = clampf((p - GROUND_START) / (GROUND_END - GROUND_START), 0.0, 1.0)
	# Etwas schneller am Anfang, damit schon Stufe 1 sichtbar austrocknet.
	return clampf(pow(x, 0.85), 0.0, 1.0)


## Bodenfarbe (sRGB) zum Zustand [param state]: 0 satt grün, 0,5 beige, 1 grau; darüber
## bleibt es grau.
static func ground_color(state: float) -> Color:
	var s: float = clampf(state, 0.0, 1.0)
	if s < 0.5:
		return GROUND_LUSH.lerp(GROUND_BEIGE, smoothstep(0.0, 1.0, s * 2.0))
	return GROUND_BEIGE.lerp(GROUND_GREY, smoothstep(0.0, 1.0, (s - 0.5) * 2.0))


## Nebel- bzw. Horizontfarbe: [param base] mit dem Smog-Anteil dieser Stimmung.
func tint_haze(base: Color) -> Color:
	return base.lerp(SMOG_COLOR, haze)
