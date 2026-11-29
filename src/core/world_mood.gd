class_name WorldMood
extends RefCounted
## Welt-Feedback (Plan 2.4 und 3.4, M3 Schritt 3, Farben seit M5 aus [Palette]): reine
## Abbildung Fortschritt -> Stimmung der Welt. Keine Nodes; [GameWorld] überträgt das
## Ergebnis auf Himmel, Nebel, Sonne, Sättigung und den Boden-Shader.
##
## Grundlage ist der logarithmische Fortschritt p = log10(1 + gefällt) / log10(1 + Ziel)
## (wie die Log-Leiste im HUD, Plan 2.4), damit sich die Stimmung in jeder Stufe sichtbar
## ändert und nicht erst in den letzten Minuten.
## - **Boden** ([member ground_state]): gerodeter Boden von frischem Gras über warmes Ocker
##   zu hellem Terrakotta-Sand (M5: Cartoon-Look, warm statt braun-grau). Die Front ist immer
##   etwas frischer als das alte Rodungsland ([member ground_fresh], [member ground_old]).
## - **Dunst** ([member smog]): ab etwa Stufe 3 pfirsichfarbener Dunst in Nebel und Horizont,
##   die Sonne wird wärmer und etwas schwächer, der Nebel dichter.
## - **Sättigung** ([member saturation]): anfangs überhöht (Cartoon-Look), am Ende nur noch
##   neutral – nie grau.
## Ton-Regel: nüchtern, kein Endzeit-Look; der Wald selbst bleibt satt grün.

## Bodenfarben (sRGB) der Zustände 0 (Gras), 0,5 (Ocker), 1 (Terrakotta-Sand).
const GROUND_LUSH: Color = Palette.GROUND_GRASS
const GROUND_MID: Color = Palette.GROUND_OCHRE
const GROUND_SPENT: Color = Palette.GROUND_SPENT
## Dunstfarbe (sRGB) für Nebel und Horizont.
const SMOG_COLOR: Color = Palette.HAZE
## Sonnenfarbe ohne und mit vollem Dunst.
const SUN_CLEAN: Color = Palette.SUN_CLEAN
const SUN_SMOG: Color = Palette.SUN_HAZE
## Fortschritt, ab dem der Boden austrocknet bzw. bis zu dem er ganz ausgelaugt ist.
const GROUND_START: float = 0.2
const GROUND_END: float = 0.94
## Fortschritt, ab dem Dunst aufzieht (etwa Stufe 3) und ab dem er voll ist.
const SMOG_START: float = 0.36
const SMOG_END: float = 1.0
## Altes Rodungsland ist weiter: Zustand × Faktor + Versatz.
const OLD_GROUND_FACTOR: float = 1.4
const OLD_GROUND_OFFSET: float = 0.04
const SATURATION_START: float = 1.15
const SATURATION_END: float = 1.02
## Höchster Anteil der Dunstfarbe in Nebel und Horizont.
const HAZE_MAX: float = 0.38

## Logarithmischer Fortschritt 0..1.
var progress: float = 0.0
## Bodenzustand 0 (Gras) .. 1 (ausgelaugt).
var ground_state: float = 0.0
## Bodenfarbe an der Front und auf altem Rodungsland (sRGB).
var ground_fresh: Color = GROUND_LUSH
var ground_old: Color = GROUND_LUSH
## Dunst 0..1 (Name aus M3: smog).
var smog: float = 0.0
## Farbsättigung der Szene (1 = neutral).
var saturation: float = SATURATION_START
## Faktor auf die Nebeldichte des Standorts.
var fog_density_scale: float = 1.0
## Anteil der Dunstfarbe in Nebel und Horizont 0..1.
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
	m.fog_density_scale = 1.0 + 0.3 * m.smog
	m.haze = HAZE_MAX * m.smog
	m.sun_color = SUN_CLEAN.lerp(SUN_SMOG, m.smog * 0.8)
	m.sun_energy_scale = 1.0 - 0.15 * m.smog
	return m


## Bodenzustand 0..1 beim Fortschritt [param p] (sanfter Verlauf zwischen
## [constant GROUND_START] und [constant GROUND_END]).
static func ground_state_at(p: float) -> float:
	var x: float = clampf((p - GROUND_START) / (GROUND_END - GROUND_START), 0.0, 1.0)
	# Etwas schneller am Anfang, damit schon Stufe 1 sichtbar austrocknet.
	return clampf(pow(x, 0.85), 0.0, 1.0)


## Bodenfarbe (sRGB) zum Zustand [param state]: 0 Gras, 0,5 Ocker, 1 Terrakotta-Sand;
## darüber bleibt es beim Sand.
static func ground_color(state: float) -> Color:
	var s: float = clampf(state, 0.0, 1.0)
	if s < 0.5:
		return GROUND_LUSH.lerp(GROUND_MID, smoothstep(0.0, 1.0, s * 2.0))
	return GROUND_MID.lerp(GROUND_SPENT, smoothstep(0.0, 1.0, (s - 0.5) * 2.0))


## Nebel- bzw. Horizontfarbe: [param base] mit dem Dunst-Anteil dieser Stimmung. Die
## Sättigung bleibt erhalten (M5): eine reine Mischung von Blau und Rosé würde grau.
func tint_haze(base: Color) -> Color:
	if haze <= 0.0:
		return base
	var mixed: Color = base.lerp(SMOG_COLOR, haze)
	var sat: float = lerpf(base.s, SMOG_COLOR.s, haze)
	if mixed.s >= sat:
		return mixed
	return Color.from_hsv(mixed.h, sat, mixed.v, mixed.a)
