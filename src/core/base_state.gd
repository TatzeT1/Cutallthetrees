class_name BaseState
extends RefCounted
## Zustand der Basis (Paket B2, `docs/PLAN_BASIS.md` 3.10 und 4.4): der geschlossene Innenraum
## mit Werk, Räumen, Ausbaustufe, Röhren-Puffer und Hand-Stationen. Ein Werk für alle Welten.
## Der Kern simuliert die Basis immer mit ([SessionFactory.tick]), egal wo ein Spieler steht.
## Reine Daten, keine Logik außer (De-)Serialisierung; Block `base` des Spielstands.
##
## Räume, Röhre und Hand-Stationen füllen die Pakete B3 bis B5; bis dahin tragen [member rooms],
## [member tube] und [member hand] nur ihre Startwerte.

## Start-Raum und Start-Stufe der Basis.
const START_ROOM: String = "hall_a"
const START_STAGE: int = 1
## Grenzen beim Laden (Schutz vor absurden Werten).
const MAX_STAGE: int = 16
const MAX_ROOMS: int = 64

## Ausbaustufe der Optik (1 = „Bruchbude“).
var stage: int = START_STAGE
## Freigeschaltete Räume (IDs aus `balance.json` `base.rooms`, ab B4).
var rooms: PackedStringArray = [START_ROOM]
## Das Werk der Basis ([FactoryWorks]); null = noch nichts gebaut.
var works: FactoryWorks = null
## Geladener Werks-Block, bis [method GameState.sanitize] mit den Spieldaten das Werk baut.
var factory_raw: Dictionary = {}
## Röhre Annahmestelle -> Werk (B3): `{"buffer": [Lose], "rate_level": n}`.
var tube: Dictionary = {"buffer": [], "rate_level": 0}
## Fortschritt der Hand-Stationen (B5), roh.
var hand: Dictionary = {}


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
		"tube": tube.duplicate(true),
		"hand": hand.duplicate(true),
	}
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
	var tb: Dictionary = GameState._dict(d, "tube")
	var buf: Variant = tb.get("buffer", [])
	b.tube = {
		"buffer": GameState._ints(buf) if typeof(buf) == TYPE_ARRAY else [],
		"rate_level": GameState._int(tb, "rate_level", 0),
	}
	b.hand = GameState._ints(GameState._dict(d, "hand"))
	var fa: Variant = d.get("factory", {})
	if typeof(fa) == TYPE_DICTIONARY:
		b.factory_raw = (fa as Dictionary).duplicate(true)
	return b
