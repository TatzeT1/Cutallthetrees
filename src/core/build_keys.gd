class_name BuildKeys
extends RefCounted
## Tastenbelegung des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2), als reine
## Zuordnung Taste -> Aktion, damit sie ohne Fenster getestet werden kann. Der Bau-Modus selbst
## liegt auf B (Input-Aktion `toggle_build`); alles andere gilt nur bei eingeschaltetem Bau-Modus:
##
## | Taste | Aktion |
## | B | Bau-Modus an/aus |
## | 1 … 9 | Hotbar-Gruppe (nochmal drücken: nächstes Teil der Gruppe) |
## | R / Umschalt+R | drehen um 90° bzw. zurück |
## | Q | Pipette (Typ, Drehung, Rezept, Bandstufe übernehmen; überstimmt den Schnellkauf) |
## | X (und Rechtsklick) | Abriss-Modus an/aus |
## | Strg+Z | rückgängig (bis 20 Bau-Befehle) |
## | Strg+C / Strg+V | Blaupause aufnehmen / einsetzen |
## | E | Werks-Karte des Teils im Fadenkreuz |
## | Strg (beim Band-Ziehen) | Ecke des L-Pfads wechseln |
## | Esc | Ziehen abbrechen, Abriss-/Blaupausen-Modus verlassen |

enum Act {
	NONE,
	TOGGLE,
	GROUP,
	ROTATE,
	ROTATE_BACK,
	PIPETTE,
	DEMOLISH,
	UNDO,
	COPY,
	PASTE,
	CARD,
	CORNER,
	CANCEL,
}

## Tasten der Gruppen 1 bis 9 (Reihenfolge = Gruppen-Index).
const GROUP_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9]


## Aktion zu einem Tastendruck ([param key] = physische Taste, [param ctrl]/[param shift] =
## Zustand der Modifikatoren).
static func resolve(key: Key, ctrl: bool = false, shift: bool = false) -> Act:
	if key == KEY_CTRL:
		return Act.CORNER
	if ctrl:
		match key:
			KEY_Z:
				return Act.UNDO
			KEY_C:
				return Act.COPY
			KEY_V:
				return Act.PASTE
		return Act.NONE
	match key:
		KEY_B:
			return Act.TOGGLE
		KEY_R:
			return Act.ROTATE_BACK if shift else Act.ROTATE
		KEY_Q:
			return Act.PIPETTE
		KEY_X:
			return Act.DEMOLISH
		KEY_E:
			return Act.CARD
		KEY_ESCAPE:
			return Act.CANCEL
	if GROUP_KEYS.has(key):
		return Act.GROUP
	return Act.NONE


## Gruppen-Index (0 … 8) zu den Tasten 1 bis 9, sonst −1.
static func group_of(key: Key) -> int:
	return GROUP_KEYS.find(key)
