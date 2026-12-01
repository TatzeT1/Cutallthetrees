class_name PlayerState
extends RefCounted
## Zustand eines Spielers (M5.6 Koop-Fundament, `docs/MULTIPLAYER.md` R3/R4): Körper,
## Sitzplatz, angefangene Kerbe und eigene Zähler. Alles, was dem Konzern gehört (Kapital,
## Fuhrpark-Besitz, Wald), steht in [GameState]. Schlüssel in [member GameState.players] ist
## [member id]. Reine Daten, keine Logik außer (De-)Serialisierung.
##
## Körperposition und Blick ([member x], [member z], [member yaw]) meldet der Client selbst
## (Befehl `body`); sie gehen nicht in den Zustands-Hash ein ([method GameState.digest]).

## Spieler-ID eines Einzelspieler-Stands von vor M5.6 und von Werkzeug-Partien.
const DEFAULT_ID: String = "p-host"
## Höchstlänge von ID und Anzeigename beim Laden.
const MAX_ID_LEN: int = 32
const MAX_NAME_LEN: int = 40

var id: String = DEFAULT_ID
## Anzeigename ("" = noch keiner; im Einzelspiel ungenutzt).
var name: String = ""
## Füße in Weltmetern und Blickrichtung (rad).
var x: float = 0.0
var z: float = 0.0
var yaw: float = 0.0
## Instanz-ID des Fahrzeugs, in dem der Spieler sitzt ("" = zu Fuß), siehe [VehicleInstance].
var vehicle: String = ""
## Angefangene Kerbe (in Ä, mittleren Bäumen; das Ziel fällt, wenn sie sein Gewicht erreicht)
## und Zellen-Schlüssel des Ziels (−1: keins, dann ist [member notch] ein Rest, der dem Muster
## fehlt; siehe [HandFelled]).
var notch: float = 0.0
var notch_key: int = -1
## Eigene Zähler (Endstatistik „Mitarbeiter“): Schläge mit Ziel und von Hand gefällte Bäume.
var strikes: int = 0
var felled: float = 0.0
## Handholz (M5.7 Teil 2, [HandLogs]): Stämme auf der Trage bzw. dem Handkarren und auf der
## Pritsche des eigenen Pick-ups (Codes aus [method HandLogs.code]).
var logs: PackedInt32Array = []
var truck_logs: PackedInt32Array = []


static func create(p_id: String) -> PlayerState:
	var p: PlayerState = PlayerState.new()
	p.id = p_id
	return p


## true, wenn [param s] als Spieler-ID taugt (1–32 Zeichen aus Buchstaben, Ziffern, - und _).
static func is_valid_id(s: String) -> bool:
	if s.is_empty() or s.length() > MAX_ID_LEN:
		return false
	for c: String in s:
		if not (c.is_valid_identifier() or c == "-" or (c >= "0" and c <= "9")):
			return false
	return true


func to_dict() -> Dictionary:
	var d: Dictionary = {
		"name": name,
		"x": x,
		"z": z,
		"yaw": yaw,
		"vehicle": vehicle,
		"strikes": strikes,
		"felled": felled,
	}
	if not logs.is_empty():
		d["logs"] = Array(logs)
	if not truck_logs.is_empty():
		d["truck"] = Array(truck_logs)
	if notch_key != -1 and notch > 0.0:
		d["notch"] = [ForestCells.key_gx(notch_key), ForestCells.key_gz(notch_key), notch]
	elif notch > 0.0:
		d["notch_rest"] = notch
	return d


## Liest einen Eintrag aus [method to_dict] tolerant (kaputte Felder fallen auf Standardwerte).
static func from_dict(p_id: String, d: Variant) -> PlayerState:
	var p: PlayerState = PlayerState.create(p_id)
	if typeof(d) != TYPE_DICTIONARY:
		return p
	var dict: Dictionary = d
	var nm: Variant = dict.get("name", "")
	p.name = (nm as String).left(MAX_NAME_LEN) if typeof(nm) == TYPE_STRING else ""
	p.x = GameState._signed(dict, "x", GameState.MAX_COORD)
	p.z = GameState._signed(dict, "z", GameState.MAX_COORD)
	p.yaw = wrapf(GameState._signed(dict, "yaw", 1e6), -PI, PI)
	p.vehicle = GameState._str(dict.get("vehicle", ""))
	p.strikes = GameState._int(dict, "strikes", 0)
	p.felled = GameState._num(dict, "felled")
	p.logs = HandLogs.codes_from(dict.get("logs", []), DefsFactory.MAX_CARRY)
	p.truck_logs = HandLogs.codes_from(dict.get("truck", []), DefsFactory.MAX_CARRY)
	var nv: PackedFloat64Array = HandFelled.numbers(dict.get("notch", null), 3)
	if not nv.is_empty():
		p.notch_key = ForestCells.cell_key(int(nv[0]), int(nv[1]))
		p.notch = clampf(nv[2], 0.0, HandFelled.MAX_WEIGHT)
	else:
		var rest: PackedFloat64Array = HandFelled.numbers([dict.get("notch_rest", 0.0)], 1)
		if not rest.is_empty():
			p.notch = clampf(rest[0], 0.0, 0.999999)
	return p
