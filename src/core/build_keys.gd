class_name BuildKeys
extends RefCounted
## Tastenbelegung des Bau-Modus (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2, Fabrik-Umbau Paket A:
## Q-Menü und Schnellleiste statt Gruppen), als reine Zuordnung Taste -> Aktion, damit sie ohne
## Fenster getestet werden kann. Der Bau-Modus selbst liegt auf B (Input-Aktion `toggle_build`);
## alles andere gilt nur bei eingeschaltetem Bau-Modus:
##
## | Taste | Aktion |
## | B | Bau-Modus an/aus |
## | Q | Bau-Menü (Kategorien, Vorschaubilder; überstimmt den Schnellkauf) |
## | 1 … 9, 0 | Platz 1 … 10 der Schnellleiste (im Menü: Teil auf den Platz legen) |
## | Mittelklick | Pipette (Typ, Drehung, Rezept, Bandstufe übernehmen) |
## | R / Umschalt+R | drehen um 90° bzw. zurück |
## | X (und Rechtsklick) | Abriss-Modus an/aus |
## | Strg+Z | rückgängig (bis 20 Bau-Befehle) |
## | Strg+C / Strg+V | Blaupause aufnehmen / einsetzen |
## | E | Werks-Karte des Teils im Fadenkreuz |
## | Strg (beim Band-Ziehen) | Ecke des L-Pfads wechseln |
## | Esc | Ziehen abbrechen, Abriss-/Blaupausen-Modus verlassen |

enum Act {
	NONE,
	TOGGLE,
	MENU,
	SLOT,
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

## Tasten der Plätze 1 bis 10 der Schnellleiste (Reihenfolge = Platz-Index; die Null ist Platz 10).
const SLOT_KEYS: Array[Key] = [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]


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
			return Act.MENU
		KEY_X:
			return Act.DEMOLISH
		KEY_E:
			return Act.CARD
		KEY_ESCAPE:
			return Act.CANCEL
	if SLOT_KEYS.has(key):
		return Act.SLOT
	return Act.NONE


## Aktion zu einer Maustaste (Mittelklick = Pipette; Links, Rechts und Rad behandelt der Bau-Modus
## selbst).
static func resolve_mouse(button: MouseButton) -> Act:
	return Act.PIPETTE if button == MOUSE_BUTTON_MIDDLE else Act.NONE


## Platz-Index (0 … 9) zu den Tasten 1 bis 9 und 0, sonst −1.
static func slot_of(key: Key) -> int:
	return SLOT_KEYS.find(key)
