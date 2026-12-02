class_name SkyLook
extends RefCounted
## Darstellungswerte von Tageszeit und Wetter (M5.13 Punkt 4), aus [SkyState] abgeleitet durch
## [method SkyCycle.look]: Sonne und Mond, Tag/Nacht-Anteil, Niederschlag, Nebel, Nässe und der
## letzte Blitz. Reine Daten; [WorldLook] und [SkyView] machen daraus Licht, Himmel, Regen und Ton.

## Tageszeit 0..1 (0 = Mitternacht) und Sonnenphase (0,25 Aufgang, 0,5 Mittag, 0,75 Untergang).
var phase: float = 0.5
var solar: float = 0.5
## Sonnenhöhe (rad) und Richtung zur Sonne bzw. zum Mond (Einheitsvektoren, Godot-Achsen).
var sun_elev: float = 0.78
var sun_dir: Vector3 = Vector3(0.354, 0.707, 0.612)
var moon_dir: Vector3 = Vector3(-0.3, 0.6, -0.7)
## Helligkeit des Tages 0 (Nacht) .. 1 (Tag), Dämmerung 0..1 (warm um Auf- und Untergang).
var day: float = 1.0
var twilight: float = 0.0
## Wolkendecke durch Wetter 0..1, Niederschlag 0..1, Gewitter 0..1, Morgennebel 0..1, Nässe 0..1.
var cloud: float = 0.0
var rain: float = 0.0
var storm: float = 0.0
var mist: float = 0.0
var wet: float = 0.0
## Letzter Blitz: laufende Nummer, Alter (s), Richtung (rad), Entfernung (m), Schall-Laufzeit (s).
var strike_seq: int = 0
var strike_age_s: float = 1.0e6
var strike_az: float = 0.0
var strike_dist: float = 1000.0
var thunder_delay_s: float = 3.0


## Nacht 0..1.
func night() -> float:
	return 1.0 - day
