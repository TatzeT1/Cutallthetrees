class_name GameEvent
extends RefCounted
## Ereignisse aus dem Core (M5.6 Koop-Fundament, `docs/MULTIPLAYER.md` Regel R9): Was passiert
## ist, meldet [GameSession] als Liste typisierter, JSON-tauglicher Dictionaries mit Takt und
## laufender Nummer:
## [codeblock]
## {"type": "landmark", "tick": 18422, "seq": 31, "id": "football"}
## [/codeblock]
## HUD, Ton, Ticker und Telemetrie hängen an dieser Liste (über die Signale des GameManager,
## je Signal genau ein Ereignistyp). Erzeugt werden Ereignisse nur von der maßgeblichen Partie
## (Host); eine Spiegel-Partie ([member GameSession.mirror]) bekommt sie eingespielt.

## Ein Werkzeug-Klick hat gefällt: player, trees, earned.
const CLICKED: String = "clicked"
## Welt-Delta eines Schlags (Regel R6): player, cells ([[gx, gz], …]), swath ([x, z, r] oder []).
const FELLED: String = "felled"
## Kauf: player, what (z. B. "producer:p1"), amount.
const PURCHASED: String = "purchased"
## Ereignis beigelegt: player, what ("inspector" oder "resistance"), kind.
const RESOLVED: String = "resolved"
## Widerstand begonnen bzw. beendet: started, ended (Art-IDs, "" = keine Änderung).
const RESISTANCE: String = "resistance"
## Wahrzeichen erreicht: id.
const LANDMARK: String = "landmark"
## Baumarten eingestellt bzw. Raten-Schwelle erreicht: keys (Ticker-Meldungen).
const SPECIES: String = "species"
const RATE_NOTICE: String = "rate_notice"
## Quartal abgeschlossen: report ([method QuarterlyReport.to_dict]).
const REPORT: String = "report"
## Kettenzug-Finale: begonnen, angeheizt, Kettenriss.
const FINALE_STARTED: String = "finale_started"
const FINALE_HEATED: String = "finale_heated"
const FINALE_SHUTDOWN: String = "finale_shutdown"
## Der Wald ist leer.
const FINISHED: String = "finished"
## Lange Pause über die Offline-Regel abgerechnet: seconds_away, seconds_counted.
const OFFLINE: String = "offline"
## Das Feldbüro ist umgezogen: rho, angle.
const OFFICE_MOVED: String = "office_moved"
## Der Umweltprüfer ist erschienen: x, z, yaw, player (Bezugsspieler).
const INSPECTOR_APPEARED: String = "inspector_appeared"
## Sitzplatz geändert: player, vehicle (Instanz-ID, "" = ausgestiegen).
const SEAT: String = "seat"
## Spieler beigetreten: player.
const JOINED: String = "joined"
## Debug-Aktion: action.
const DEBUG: String = "debug"
## Werk geändert (M5.7): player, what (Befehlstyp bzw. "interim"/"grant"), revision.
const FACTORY: String = "factory"
## Handholz (M5.7 Teil 2): Spieler, Vorgang (pickup, drop, truck, sell, service, overflow), Stämme
## und Erlös ($).
const HAND_LOGS: String = "hand_logs"
## Charakter (M5.8 Teil B1): player, what (exhausted, gym, gym_stop, consume), item.
const CHARACTER: String = "character"
## Titel (Konzernstufe) gestiegen: rank, key (Ticker-Meldung).
const RANK: String = "rank"
## Menü freigeschaltet (M5.10 B3): what ("tree"), key (Ticker-Meldung).
const UNLOCK: String = "unlock"
## Endlos (FORTSCHRITT 7.6): what = "start" (Weiterwirtschaften gewählt), "achievement" (id),
## "upgrade" (level).
const ENDLESS: String = "endless"
## Gegenwind (M6 Teil 2, [Incidents]): what = "start", "end" (ausgelaufen), "clear" (behoben),
## "burn" (Brand verbrennt Polter bzw. Plantage); kind, id, x, z (cm), key (Ticker-Meldung).
const INCIDENT: String = "incident"
## Ortswechsel (Paket B2, Befehl `travel`): player, from, to (Orte: "base" oder "world:<id>").
const TRAVELLED: String = "travelled"
## Röhre (Paket B3): Lose sind aus der Röhre in den Schacht gefallen (treibt die Fall-Animation):
## lots (in diesem Aufruf), buffer (Lose, die noch in der Röhre warten).
const TUBE_DROP: String = "tube_drop"
## Konzession erneuert (Paket B12, Befehl `world_reset`): player, world, run (neue Nummer), felled
## (Statistik-Bäume der beendeten Konzession), refund ($), intakes, crew (Köpfe, die endeten).
const WORLD_RESET: String = "world_reset"
## Besetzung wieder eingestellt (Befehl `world_rehire`): player, world, heads, spent ($).
const WORLD_REHIRE: String = "world_rehire"

const TYPES: PackedStringArray = [
	CLICKED,
	FELLED,
	PURCHASED,
	RESOLVED,
	RESISTANCE,
	LANDMARK,
	SPECIES,
	RATE_NOTICE,
	REPORT,
	FINALE_STARTED,
	FINALE_HEATED,
	FINALE_SHUTDOWN,
	FINISHED,
	OFFLINE,
	OFFICE_MOVED,
	INSPECTOR_APPEARED,
	SEAT,
	JOINED,
	DEBUG,
	FACTORY,
	HAND_LOGS,
	CHARACTER,
	RANK,
	UNLOCK,
	ENDLESS,
	INCIDENT,
	TRAVELLED,
	TUBE_DROP,
	WORLD_RESET,
	WORLD_REHIRE,
]


## Ereignis vom Typ [param type] mit Nutzlast [param payload] (Takt und Nummer setzt die Partie).
static func make(type: String, payload: Dictionary = {}) -> Dictionary:
	var e: Dictionary = {"type": type, "tick": 0, "seq": 0}
	for k: Variant in payload:
		e[k] = payload[k]
	return e


static func type_of(e: Dictionary) -> String:
	var t: Variant = e.get("type", "")
	return t if typeof(t) == TYPE_STRING else ""


static func text(e: Dictionary, key: String) -> String:
	var v: Variant = e.get(key, "")
	return v if typeof(v) == TYPE_STRING else ""


static func number(e: Dictionary, key: String) -> float:
	var v: Variant = e.get(key, 0.0)
	return v if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT else 0.0


static func texts(e: Dictionary, key: String) -> PackedStringArray:
	var out: PackedStringArray = []
	var v: Variant = e.get(key, [])
	if typeof(v) == TYPE_ARRAY or typeof(v) == TYPE_PACKED_STRING_ARRAY:
		for x: Variant in v:
			if typeof(x) == TYPE_STRING:
				out.append(x as String)
	return out
