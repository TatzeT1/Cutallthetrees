class_name BaseState
extends RefCounted
## Zustand der Basis (Paket B2, `docs/PLAN_BASIS.md` 3.10 und 4.4): der geschlossene Innenraum
## mit Werk, Räumen, Ausbaustufe, Röhren-Puffer und Hand-Stationen. Ein Werk für alle Welten.
## Der Kern simuliert die Basis immer mit ([SessionFactory.tick]), egal wo ein Spieler steht.
## Reine Daten, keine Logik außer (De-)Serialisierung; Block `base` des Spielstands.
##
## Räume und Hand-Stationen füllen die Pakete B4 und B5; bis dahin tragen [member rooms] und
## [member hand] nur ihre Startwerte. Die Röhre ([Tube]) füllt Paket B3.

## Start-Raum und Start-Stufe der Basis.
const START_ROOM: String = "foyer"
## Gratis-Räume ab Spielstart (Flur, Annahme, Werkstatt, Gym); die Maschinenhalle kommt per Tür.
const START_ROOMS: PackedStringArray = ["foyer", "intake", "workshop", "gym"]
const START_STAGE: int = 1
## Grenzen beim Laden (Schutz vor absurden Werten).
const MAX_STAGE: int = 16
const MAX_ROOMS: int = 64
const MAX_BALCONY_IDS: int = 16
const MAX_TICK: int = 2000000000

## Ausbaustufe der Optik (1 = „Bruchbude“).
var stage: int = START_STAGE
## Freigeschaltete Räume (IDs aus `balance.json` `base.rooms`, ab B4).
var rooms: PackedStringArray = START_ROOMS.duplicate()
## Das Werk der Basis ([FactoryWorks]); null = noch nichts gebaut.
var works: FactoryWorks = null
## Geladener Werks-Block, bis [method GameState.sanitize] mit den Spieldaten das Werk baut.
var factory_raw: Dictionary = {}
## Röhre Annahmestelle -> Werk (B3, [Tube]): Lose, angefangenes Los, Durchsatz-Stufe.
var tube: Tube = Tube.new()
## Fortschritt der Hand-Stationen (B5), roh.
var hand: Dictionary = {}
## Leuchtmittel getauscht ([BaseLight]): ruhiges, wärmeres Licht. Nur im Spielstand, wenn gekauft.
var bulb: bool = false
## Balkon-Pause ([BalconyBreak]): je Spieler-ID der Takt, ab dem die nächste Pause zählt. Nur im
## Spielstand, wenn jemand eine Pause genommen hat (optionaler Schlüssel `balcony_ready`).
var balcony_ready: Dictionary[String, int] = {}


## Werks-Block für den Spielstand; leer ohne Werk (dann fehlt er im Spielstand).
func factory_block() -> Dictionary:
	if works != null:
		return {} if works.is_empty() else works.to_block()
	return factory_raw.duplicate(true)


## JSON-taugliche Darstellung (Block `base`).
func to_dict() -> Dictionary:
	var out: Dictionary = {
		"stage": stage,
		"rooms": Array(rooms),
		"tube": tube.to_dict(),
		"hand": hand.duplicate(true),
	}
	if bulb:
		out["bulb"] = true
	if not balcony_ready.is_empty():
		out["balcony_ready"] = balcony_ready.duplicate()
	var fb: Dictionary = factory_block()
	if not fb.is_empty():
		out["factory"] = fb
	return out


## Liest die Basis tolerant (fehlende oder kaputte Felder fallen auf Startwerte).
static func from_dict(v: Variant) -> BaseState:
	var b: BaseState = BaseState.new()
	if typeof(v) != TYPE_DICTIONARY:
		return b
	var d: Dictionary = v
	b.stage = clampi(GameState._int(d, "stage", START_STAGE), 1, MAX_STAGE)
	var rl: Variant = d.get("rooms", null)
	if typeof(rl) == TYPE_ARRAY:
		var rooms_in: PackedStringArray = []
		for e: Variant in rl as Array:
			var id: String = GameState._str(e)
			if id != "" and not rooms_in.has(id) and rooms_in.size() < MAX_ROOMS:
				rooms_in.append(id)
		if not rooms_in.is_empty():
			b.rooms = rooms_in
	b.tube = Tube.from_dict(GameState._dict(d, "tube"))
	b.hand = GameState._ints(GameState._dict(d, "hand"))
	var bv: Variant = d.get("bulb", false)
	b.bulb = typeof(bv) == TYPE_BOOL and bv
	var br: Variant = d.get("balcony_ready", null)
	if typeof(br) == TYPE_DICTIONARY:
		for k: Variant in br as Dictionary:
			var t: Variant = (br as Dictionary)[k]
			if typeof(k) == TYPE_STRING and (typeof(t) == TYPE_FLOAT or typeof(t) == TYPE_INT):
				var tf: float = t
				if is_finite(tf) and b.balcony_ready.size() < MAX_BALCONY_IDS:
					b.balcony_ready[k as String] = clampi(int(tf), 0, MAX_TICK)
	var fa: Variant = d.get("factory", {})
	if typeof(fa) == TYPE_DICTIONARY:
		b.factory_raw = (fa as Dictionary).duplicate(true)
	return b
