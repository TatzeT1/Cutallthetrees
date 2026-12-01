class_name EngineSound
extends RefCounted
## Motorton des eigenen Fahrzeugs als Zustand (Playtest-Runde 2, Paket A; User-Feedback vom
## 2026-11-30: „beim Fahren höre ich nichts“). Reine Logik: Gaspedal, Tempo und Bodenkontakt →
## Drehzahl, Last und die Pegel der Schichten, die der [AudioManager] abspielt.
##
## Schichten je Antrieb ([constant AudioCues.ENGINES]):
## - **Leerlauf** (`idle`) und **Last** (`load`): gleiche Grundfrequenz, verschiedene Klangfarbe;
##   die Drehzahl blendet von Leerlauf zu Last über, das Gaspedal hebt die Last zusätzlich.
##   Beide folgen der Drehzahl in der Tonhöhe. Bodenfahrzeuge schalten durch
##   [constant GEARS] Gänge (die Drehzahl fällt beim Hochschalten), im Stand dreht Gasgeben
##   den Motor hoch.
## - **Reifen** (nur Bodenfahrzeuge) und **Fahrtwind**: dezent, nach Tempo.
##
## Die Pegel sind lineare Faktoren 0..1 (dB rechnet [AudioMix]); der Grundpegel je Datei steht
## in [constant AudioCues.ENGINES].

## Gänge der Bodenfahrzeuge.
const GEARS: int = 4
## Drehzahl (0 = Leerlauf, 1 = Höchstdrehzahl): Leerlauf, Bereich im Gang, Gasstoß im Stand.
const RPM_IDLE: float = 0.0
const RPM_GEAR_LOW: float = 0.3
const RPM_GEAR_HIGH: float = 0.95
const RPM_REV_STANDING: float = 0.45
## Drehzahl-Änderung je Sekunde: hoch, runter.
const RPM_RISE: float = 2.2
const RPM_FALL: float = 1.6
## Last folgt dem Gaspedal (je Sekunde).
const LOAD_RATE: float = 5.0
## Tonhöhe: Leerlauf, zusätzlich bei Höchstdrehzahl.
const PITCH_IDLE: float = 0.72
const PITCH_SPAN: float = 1.0
## Reifen ab diesem Tempo-Anteil voll, Fahrtwind über diesen Tempi (m/s) ein.
const TIRE_FULL: float = 0.55
const TIRE_MAX: float = 0.7
const WIND_FROM: float = 6.0
const WIND_FULL: float = 70.0
const WIND_MAX: float = 0.55

## Antrieb ("motor", "heli", …; "" = aus).
var kind: String = ""
var rpm: float = 0.0
var load_level: float = 0.0
var gear: int = 0
## Tempo-Anteil (0..1 der Höchstgeschwindigkeit) und Tempo (m/s) des letzten Bildes.
var speed_frac: float = 0.0
var speed: float = 0.0
var on_ground: bool = true


## true für Antriebe mit Gängen und Reifen (Bodenfahrzeuge).
static func is_ground_kind(p_kind: String) -> bool:
	return p_kind == "motor"


## Ein Bild: [param gas] = Gaspedal bzw. Schub 0..1, [param p_speed_frac] = Tempo-Anteil,
## [param p_speed] = Tempo in m/s, [param p_on_ground] = Bodenkontakt.
func step(gas: float, p_speed_frac: float, p_speed: float, p_on_ground: bool, dt: float) -> void:
	var g: float = clampf(gas, 0.0, 1.0)
	speed_frac = clampf(p_speed_frac, 0.0, 1.0)
	speed = maxf(p_speed, 0.0)
	on_ground = p_on_ground
	load_level = AudioMix.approach(load_level, g, LOAD_RATE, dt)
	var target: float = target_rpm(g)
	var rate: float = RPM_RISE if target > rpm else RPM_FALL
	rpm = AudioMix.approach(rpm, target, rate, dt)


## Soll-Drehzahl zum Gaspedal [param gas] beim aktuellen Tempo.
func target_rpm(gas: float) -> float:
	if not is_ground_kind(kind):
		# Rotor, Propeller, Turbine: Drehzahl folgt der Leistung.
		return clampf(0.15 + 0.85 * maxf(gas, speed_frac), 0.0, 1.0)
	if speed_frac < 0.03:
		gear = 0
		return RPM_IDLE + RPM_REV_STANDING * gas
	var g: float = speed_frac * float(GEARS)
	gear = mini(floori(g), GEARS - 1)
	var in_gear: float = clampf(g - float(gear), 0.0, 1.0)
	var r: float = lerpf(RPM_GEAR_LOW, RPM_GEAR_HIGH, in_gear)
	# Ohne Gas rollt der Motor mit niedrigerer Drehzahl mit.
	return lerpf(r * 0.8, r, gas)


## Tonhöhe beider Motor-Schichten (Luftfahrzeuge: schmaler, die Aufnahmen klingen sonst
## verzerrt).
func pitch() -> float:
	if not is_ground_kind(kind):
		return 0.85 + 0.4 * rpm
	return PITCH_IDLE + PITCH_SPAN * rpm


## Pegel der Leerlauf-Schicht (0..1): Bodenfahrzeuge voll im Leerlauf, mit der Drehzahl
## leiser; Luftfahrzeuge haben nur diese eine Aufnahme, sie wird mit der Leistung lauter.
func idle_gain() -> float:
	if kind == "":
		return 0.0
	if not is_ground_kind(kind):
		return lerpf(0.6, 1.0, rpm)
	return lerpf(1.0, 0.25, smoothstep(0.1, 0.7, rpm))


## Pegel der Last-Schicht (0..1): mit der Drehzahl lauter, Gas gibt Druck.
func load_gain() -> float:
	if kind == "":
		return 0.0
	return smoothstep(0.05, 0.6, rpm) * lerpf(0.6, 1.0, load_level)


## Reifen-Abrollgeräusch (nur Bodenfahrzeuge am Boden).
func tire_gain() -> float:
	if not is_ground_kind(kind) or not on_ground:
		return 0.0
	return TIRE_MAX * smoothstep(0.02, TIRE_FULL, speed_frac)


## Fahrtwind (alle Fahrzeuge, dezent).
func wind_gain() -> float:
	if kind == "":
		return 0.0
	return WIND_MAX * smoothstep(WIND_FROM, WIND_FULL, speed)


## Zurück in den Leerlauf (Ein- und Aussteigen).
func reset(p_kind: String) -> void:
	kind = p_kind
	rpm = 0.0
	load_level = 0.0
	gear = 0
	speed_frac = 0.0
	speed = 0.0
	on_ground = true
