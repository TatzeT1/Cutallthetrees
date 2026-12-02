class_name MusicMood
extends RefCounted
## Stimmung der Musik (M6 Teil 5, reine Logik): welche Signale aus der Spielwelt zählen und wie
## lange sie anliegen müssen, bevor die Musik wechselt. Ohne Entprellung würde ein kurzes
## Aussteigen oder ein Tippen auf B das Stück sofort tauschen. Das Überblenden selbst
## erledigen die zwei Musik-Player im AudioManager; welche Stücke zu welcher Lage laufen,
## steht in [MusicPlan].

## Signale der Szene als Bitmaske (vom Haupt-Szenenbaum geliefert).
const FLAG_SHOP: int = 1
const FLAG_BUILD: int = 2
const FLAG_VEHICLE: int = 4
const FLAG_CREDITS: int = 8
## Anlaufzeit (s) bis „treibend“ einsetzt und Nachlaufzeit, bevor es wieder ruhig wird:
## kurze Aus- und Einstiege oder Bau-Modus-Wechsel lösen keinen Musikwechsel aus.
const DRIVE_ON_S: float = 2.0
const DRIVE_OFF_S: float = 6.0


## true, wenn die Bits für Bau-Modus oder Fahrzeug/Flug eine treibende Stimmung wünschen.
static func wants_drive(flags: int) -> bool:
	return (flags & (FLAG_BUILD | FLAG_VEHICLE)) != 0


## Entprellter Schalter: der Zustand wechselt erst, wenn der gewünschte Wert [member on_s]
## (an) bzw. [member off_s] (aus) Sekunden ununterbrochen angelegen hat.
class Filter:
	extends RefCounted
	var on_s: float = DRIVE_ON_S
	var off_s: float = DRIVE_OFF_S
	var state: bool = false
	var _held: float = 0.0

	## Führt den Filter um [param dt] s weiter und liefert den entprellten Zustand.
	func update(wanted: bool, dt: float) -> bool:
		if wanted == state:
			_held = 0.0
			return state
		_held += dt
		if _held >= (on_s if wanted else off_s):
			state = wanted
			_held = 0.0
		return state

	func reset() -> void:
		state = false
		_held = 0.0
