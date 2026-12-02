class_name AudioMix
extends RefCounted
## Mischlogik des Tons (M5 Schritt 4, reine Logik ohne Nodes): Busse und Lautstärke-Regler,
## Umrechnung Regler → Dezibel, Regenwald-Ambiente nach Waldanteil und Höhe, weiche
## Überblendungen. Der AudioManager (Autoload) setzt das nur noch auf Godot-Busse und
## -Player um.
##
## Busse: Master ← Musik, Effekte, Ambiente. Die Regler (0..1) wirken je Bus; die Kurve ist
## quadratisch (Regler 0,5 ≈ −12 dB), weil sich lineare Amplitude am Regler zu laut anfühlt.

const BUS_MASTER: String = "Master"
const BUS_MUSIC: String = "Music"
const BUS_SFX: String = "SFX"
const BUS_AMBIENCE: String = "Ambience"

## Regler-IDs (Schlüssel in der Einstellungsdatei, Abschnitt [audio]).
const VOL_MASTER: String = "master"
const VOL_MUSIC: String = "music"
const VOL_SFX: String = "sfx"
const VOL_AMBIENCE: String = "ambience"
const VOLUME_IDS: PackedStringArray = [VOL_MASTER, VOL_MUSIC, VOL_SFX, VOL_AMBIENCE]
## Standardwerte der Regler (Musik leiser als Effekte, damit Fällen im Vordergrund steht).
const DEFAULTS: Dictionary[String, float] = {
	VOL_MASTER: 0.8, VOL_MUSIC: 0.55, VOL_SFX: 0.8, VOL_AMBIENCE: 0.7
}

## Stille in Dezibel (Godot setzt Busse darunter praktisch stumm).
const SILENCE_DB: float = -80.0
## Unterhalb dieser linearen Lautstärke gilt ein Kanal als stumm.
const SILENCE_GAIN: float = 0.0001

## Ambiente nach Rodung: Anteil stehenden Waldes aus dem logarithmischen Fortschritt
## (wie Log-Leiste und [WorldMood]). Vor FADE_START hört man den vollen Regenwald, bei
## FADE_END ist es still. Ab Teil 4 von M5.5 ersetzt der Waldanteil im 150-m-Umkreis diese
## Näherung (gleiche Schnittstelle [method ambience_levels]).
const FOREST_FADE_START: float = 0.15
const FOREST_FADE_END: float = 1.0
## Vögel verschwinden vor dem Grundrauschen (Exponent auf den Waldanteil).
const BIRDS_EXPONENT: float = 1.6
## Umkreis (m) für den Waldanteil um den Spieler (Konzept 5.6).
const FOREST_RADIUS: float = 150.0
## Höhen-Dämpfung: bis GROUND_HEIGHT voll, bis SPACE_HEIGHT auf HEIGHT_FLOOR (log. Verlauf).
## Ganz stumm wird der Wald auch aus der Höhe nicht, sonst wäre die Rodung ab dem
## Hubschrauber nicht mehr zu hören.
const GROUND_HEIGHT: float = 30.0
const SPACE_HEIGHT: float = 400000.0
const HEIGHT_FLOOR: float = 0.4


## Momentaufnahme des Spiels für die Mischung (vom AudioManager gebaut, in Tests von Hand).
class Snapshot:
	extends RefCounted
	## Eine Partie läuft.
	var running: bool = false
	## Der Wald ist leer (Endsequenz: Stille).
	var finished: bool = false
	## Kettenzug-Finale aktiv und seine Wärmelast 0..1.
	var finale_active: bool = false
	var finale_heat: float = 0.0
	## Ein Dialog oder Menü ist offen (Quartalsbericht, Offline, Einstellungen, Lizenzen).
	var dialog_open: bool = false
	## Das Hauptmenü ist zu sehen (M5.6b, keine Partie): Menümusik und voller Regenwald.
	var title_menu: bool = false
	## Der Umweltprüfer ist zu sehen.
	var inspector_visible: bool = false
	## Das Shop-Fenster ist offen (Fahrstuhlmusik).
	var shop_open: bool = false
	## Treibende Stimmung: Bau-Modus oder Fahrzeug/Flug, bereits entprellt ([MusicMood.Filter]).
	var driving: bool = false
	## Der Abspann (Abschlussbericht nach der Endsequenz) ist zu sehen.
	var credits: bool = false
	## Produzentenstufe 0..10 ([method GameSession.tier]).
	var tier: int = 0
	## Logarithmischer Fortschritt 0..1 ([method WorldMood.progress_of]).
	var progress: float = 0.0
	## Augenhöhe der Kamera über dem Boden (m).
	var eye_height: float = 1.7
	## Anteil stehenden Waldes im 150-m-Umkreis um den Spieler (M5.5 Teil 4, Konzept 5.6);
	## negativ = unbekannt, dann zählt der Fortschritt.
	var local_forest: float = -1.0


## Regler-Werte (0..1) mit Prüfung beim Laden.
class Volumes:
	extends RefCounted
	var values: Dictionary[String, float] = {}

	func _init() -> void:
		for id: String in VOLUME_IDS:
			values[id] = DEFAULTS[id]

	## Regler [param id] (0..1; unbekannte IDs liefern 0).
	func get_value(id: String) -> float:
		return values.get(id, 0.0)

	## Setzt Regler [param id] (auf 0..1 begrenzt). true, wenn sich der Wert geändert hat.
	func set_value(id: String, v: float) -> bool:
		if not values.has(id) or is_nan(v):
			return false
		var c: float = clampf(v, 0.0, 1.0)
		if is_equal_approx(values[id], c):
			return false
		values[id] = c
		return true

	func to_dict() -> Dictionary:
		var d: Dictionary = {}
		for id: String in VOLUME_IDS:
			d[id] = values[id]
		return d

	## Aus der Einstellungsdatei: unbekannte Schlüssel werden ignoriert, falsche Typen und
	## NaN fallen auf den Standardwert zurück, Werte außerhalb 0..1 werden begrenzt.
	static func from_dict(d: Dictionary) -> Volumes:
		var v: Volumes = Volumes.new()
		for id: String in VOLUME_IDS:
			var raw: Variant = d.get(id, null)
			if raw is float or raw is int:
				var f: float = raw as float
				if not is_nan(f):
					v.values[id] = clampf(f, 0.0, 1.0)
		return v


## Godot-Busname zur Regler-ID.
static func bus_name(volume_id: String) -> String:
	match volume_id:
		VOL_MUSIC:
			return BUS_MUSIC
		VOL_SFX:
			return BUS_SFX
		VOL_AMBIENCE:
			return BUS_AMBIENCE
	return BUS_MASTER


## Lineare Lautstärke → dB (0 → [constant SILENCE_DB]).
static func gain_to_db(gain: float) -> float:
	if gain <= SILENCE_GAIN:
		return SILENCE_DB
	return maxf(20.0 * log(gain) / log(10.0), SILENCE_DB)


## Regler-Stellung 0..1 → Bus-Lautstärke in dB (quadratische Kurve).
static func slider_to_db(v: float) -> float:
	var c: float = clampf(v, 0.0, 1.0)
	return gain_to_db(c * c)


## Anteil stehenden Waldes (0..1) aus dem logarithmischen Fortschritt.
static func forest_share_from_progress(progress: float) -> float:
	return 1.0 - smoothstep(FOREST_FADE_START, FOREST_FADE_END, clampf(progress, 0.0, 1.0))


## Dämpfung des Ambientes mit der Augenhöhe (1 am Boden, [constant HEIGHT_FLOOR] im Orbit).
static func height_factor(eye_height: float) -> float:
	if eye_height <= GROUND_HEIGHT:
		return 1.0
	var t: float = log(eye_height / GROUND_HEIGHT) / log(SPACE_HEIGHT / GROUND_HEIGHT)
	return lerpf(1.0, HEIGHT_FLOOR, clampf(t, 0.0, 1.0))


## Ambiente-Pegel (linear): x = Regenwald-Grundrauschen, y = Vögel.
static func ambience_levels(forest_share: float, eye_height: float) -> Vector2:
	var s: float = clampf(forest_share, 0.0, 1.0)
	var h: float = height_factor(eye_height)
	return Vector2(s * h, pow(s, BIRDS_EXPONENT) * h)


## Ambiente-Pegel für eine Momentaufnahme (Endsequenz und ohne Partie: still).
static func ambience_for(snap: Snapshot) -> Vector2:
	if not snap.running and snap.title_menu:
		return ambience_levels(1.0, snap.eye_height)
	if not snap.running or snap.finished:
		return Vector2.ZERO
	var share: float = (
		snap.local_forest if snap.local_forest >= 0.0 else forest_share_from_progress(snap.progress)
	)
	return ambience_levels(share, snap.eye_height)


## Messpunkte (relativ zum Spieler, m) für den Waldanteil im Umkreis [param radius]: Mitte
## und drei Ringe zu je [param per_ring] Punkten, flächengleich verteilt.
static func forest_sample_offsets(
	radius: float = FOREST_RADIUS, per_ring: int = 8
) -> PackedVector2Array:
	var out: PackedVector2Array = [Vector2.ZERO]
	for ring: int in 3:
		var r: float = radius * sqrt((float(ring) + 0.5) / 3.0)
		for k: int in per_ring:
			var a: float = TAU * (float(k) + 0.5 * float(ring)) / float(per_ring)
			out.append(Vector2(cos(a), sin(a)) * r)
	return out


## Waldanteil 0..1 aus Messergebnissen [param forest] (true = an diesem Punkt steht Wald).
static func forest_share_of(forest: Array[bool]) -> float:
	if forest.is_empty():
		return 0.0
	var n: int = 0
	for f: bool in forest:
		n += 1 if f else 0
	return float(n) / float(forest.size())


## Lautstärke des Kettenzug-Dröhnens im Finale (0, wenn kein Finale läuft) …
static func finale_hum_level(snap: Snapshot) -> float:
	if not snap.running or snap.finished or not snap.finale_active:
		return 0.0
	return lerpf(0.35, 1.0, clampf(snap.finale_heat, 0.0, 1.0))


## … und seine Tonhöhe: Je heißer die Replikation, desto höher.
static func finale_hum_pitch(heat: float) -> float:
	return 0.85 + 0.5 * clampf(heat, 0.0, 1.0)


## Motorton am eigenen Fahrzeug (M5.5 Teil 3): Pegel und Tonhöhe aus der Leistung 0..1.
## Im Leerlauf leise und tief, unter Volllast laut und hoch; aus der Höhe (Weltraum) bleibt er.
static func engine_level(throttle: float) -> float:
	return lerpf(0.35, 1.0, clampf(throttle, 0.0, 1.0))


static func engine_pitch(throttle: float) -> float:
	return 0.8 + 0.45 * clampf(throttle, 0.0, 1.0)


## Bewegt [param current] mit höchstens [param rate] je Sekunde auf [param target] zu.
static func approach(current: float, target: float, rate: float, dt: float) -> float:
	var step: float = maxf(rate, 0.0) * maxf(dt, 0.0)
	if absf(target - current) <= step:
		return target
	return current + signf(target - current) * step


## Tonhöhe mit Zufallsstreuung: [param roll] 0..1 → base · (1 ± jitter).
static func jittered_pitch(base: float, jitter: float, roll: float) -> float:
	return base * (1.0 + jitter * (2.0 * clampf(roll, 0.0, 1.0) - 1.0))
