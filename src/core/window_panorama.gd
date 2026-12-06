class_name WindowPanorama
extends RefCounted
## Auswahl des Fensterbilds der Basis nach Tageszeit und Wetter (Basis-Räume, `docs/PLAN_BASIS.md`
## 4.4): drei Regenwald-Panoramen (Morgen, Gewitter, Abend), Gewichte aus [SkyLook]. Reine Logik;
## [WindowPane] überblendet die Bilder im Shader nach diesen Gewichten.

const MORNING: int = 0
const STORM: int = 1
const EVENING: int = 2
const COUNT: int = 3
## Dateien in `assets/textures/fenster/` (ohne Endung), in der Reihenfolge der Bilder.
const FILES: PackedStringArray = ["blick_morgen", "blick_gewitter", "blick_abend"]
## Nacht-Untergrenze der Helligkeit (die Bilder bleiben erkennbar).
const NIGHT_FLOOR: float = 0.22


## Gewichte [Morgen, Gewitter, Abend] (Summe 1) zur Himmelslage [param look]; ohne Lage
## (null) das Morgenbild.
static func weights(look: SkyLook) -> PackedFloat32Array:
	var w: PackedFloat32Array = PackedFloat32Array([1.0, 0.0, 0.0])
	if look == null:
		return w
	var storm: float = clampf(maxf(look.storm, look.rain * 0.85) * 1.25, 0.0, 1.0)
	# Nach Mittag (Sonnenphase > 0,5) wechselt das Bild zum Abend, vor Mittag bleibt es der Morgen.
	var evening: float = smoothstep(0.52, 0.7, look.solar) if look.solar >= 0.5 else 0.0
	var rest: float = 1.0 - storm
	w[STORM] = storm
	w[EVENING] = rest * evening
	w[MORNING] = rest * (1.0 - evening)
	return w


## Helligkeit des Bilds 0..1 (Nacht dunkel, Gewitter etwas gedämpft).
static func brightness(look: SkyLook) -> float:
	if look == null:
		return 1.0
	var b: float = lerpf(NIGHT_FLOOR, 1.0, clampf(look.day, 0.0, 1.0))
	return b * lerpf(1.0, 0.8, clampf(look.storm, 0.0, 1.0))


## Das Bild mit dem größten Gewicht (Tests, Anzeige): MORNING, STORM oder EVENING.
static func dominant(w: PackedFloat32Array) -> int:
	var best: int = MORNING
	for i: int in COUNT:
		if w[i] > w[best]:
			best = i
	return best
