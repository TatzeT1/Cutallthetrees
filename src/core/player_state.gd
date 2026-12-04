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
## Waren auf der Trage (M5.9 Paket D, `docs/HOLZWIRTSCHAFT.md` 5.2): Gut -> [Anzahl, Wert]; der Wert
## ist die Summe V · B(Etikett) in Einheiten von P₀ ohne Markt-Faktor ([FactoryCarry]).
var goods: Dictionary = {}
## Charakter (M5.8 Teil B1, `docs/FORTSCHRITT.md` 3 und 9.3, Topf Spieler, im Digest): Ausdauer
## in Milli-SP (−1 = voll), Erschöpfung, XP je Wert (Kraft, Ausdauer, Tempo), Buffs
## [id, ab_takt, bis_takt, stapel], Inventar der Verbrauchsgüter, benutztes Gym-Gerät,
## persönliche Ausrüstung, letzte Einnahmen [id, takt], Sprint-Bit der letzten Körpermeldung und
## die Takte der letzten Anstrengung bzw. Bewegung ([Character]).
var sp: int = -1
var exhausted: bool = false
var xp: PackedFloat64Array = [0.0, 0.0, 0.0]
var buffs: Array = []
var inv: Dictionary[String, int] = {}
var gym: String = ""
var gear: PackedStringArray = []
var consumed: Array = []
## Belegung der Schnellleiste 1 bis 0 ([HotbarSlots]; leer = Standardbelegung).
var hotbar: PackedStringArray = []
var run: bool = false
var exert_tick: int = -1000
var move_tick: int = -1000
## Takt des letzten Pflanzens von Hand (nur Laufzeit, [LogCommands]).
var plant_tick: int = -1000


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
	d["char"] = _char_dict()
	if not logs.is_empty():
		d["logs"] = Array(logs)
	if not truck_logs.is_empty():
		d["truck"] = Array(truck_logs)
	if not goods.is_empty():
		var gk: Array = goods.keys()
		gk.sort()
		var gout: Dictionary = {}
		for k: Variant in gk:
			gout[k] = (goods[k] as Array).duplicate()
		d["goods"] = gout
	if notch_key != -1 and notch > 0.0:
		d["notch"] = [ForestCells.key_gx(notch_key), ForestCells.key_gz(notch_key), notch]
	elif notch > 0.0:
		d["notch_rest"] = notch
	return d


func _char_dict() -> Dictionary:
	var inv_out: Dictionary = {}
	var keys: Array = inv.keys()
	keys.sort()
	for k: Variant in keys:
		inv_out[k] = inv[k]
	var out: Dictionary = {
		"sp": sp,
		"exhausted": exhausted,
		"xp": Array(xp),
		"buffs": buffs.duplicate(true),
		"inv": inv_out,
		"gym": gym,
		"gear": Array(gear),
		"consumed": consumed.duplicate(true),
		"run": run,
		"exert_tick": exert_tick,
		"move_tick": move_tick,
	}
	if not hotbar.is_empty():
		out["hotbar"] = Array(hotbar)
	return out


func _read_char(c: Dictionary) -> void:
	var spv: Variant = c.get("sp", -1)
	if typeof(spv) == TYPE_INT or typeof(spv) == TYPE_FLOAT:
		var f: float = spv
		sp = int(clampf(floorf(f), -1.0, 1.0e9)) if is_finite(f) else -1
	exhausted = _flag(c, "exhausted")
	var xv: PackedFloat64Array = HandFelled.numbers(c.get("xp", null), 3)
	if not xv.is_empty():
		for i: int in 3:
			xp[i] = clampf(xv[i], 0.0, 1.0e12)
	var bl: Variant = c.get("buffs", [])
	if typeof(bl) == TYPE_ARRAY:
		for e: Variant in bl as Array:
			if typeof(e) == TYPE_ARRAY and (e as Array).size() == 4 and typeof(e[0]) == TYPE_STRING:
				var n: PackedFloat64Array = HandFelled.numbers((e as Array).slice(1), 3)
				if not n.is_empty() and buffs.size() < Character.MAX_BUFFS:
					buffs.append([e[0], int(n[0]), int(n[1]), maxi(int(n[2]), 1)])
	var iv: Variant = c.get("inv", {})
	if typeof(iv) == TYPE_DICTIONARY:
		for k: Variant in iv as Dictionary:
			var n: int = GameState._int(iv as Dictionary, k, 0)
			if typeof(k) == TYPE_STRING and n > 0:
				inv[k as String] = mini(n, 10000)
	gym = GameState._str(c.get("gym", "")).left(MAX_ID_LEN)
	var gv: Variant = c.get("gear", [])
	if typeof(gv) == TYPE_ARRAY:
		for e: Variant in gv as Array:
			if typeof(e) == TYPE_STRING and not gear.has(e as String) and gear.size() < 64:
				gear.append(e as String)
	var cv: Variant = c.get("consumed", [])
	if typeof(cv) == TYPE_ARRAY:
		for e: Variant in cv as Array:
			if typeof(e) == TYPE_ARRAY and (e as Array).size() == 2 and typeof(e[0]) == TYPE_STRING:
				var n: PackedFloat64Array = HandFelled.numbers([e[1]], 1)
				if not n.is_empty() and consumed.size() < Character.MAX_CONSUMED:
					consumed.append([e[0], int(n[0])])
	hotbar = HotbarSlots.normalize(c.get("hotbar", null))
	run = _flag(c, "run")
	exert_tick = _tick_of(c, "exert_tick")
	move_tick = _tick_of(c, "move_tick")


static func _flag(c: Dictionary, key: String) -> bool:
	var v: Variant = c.get(key, false)
	return typeof(v) == TYPE_BOOL and v as bool


static func _tick_of(c: Dictionary, key: String) -> int:
	var v: Variant = c.get(key, -1000)
	if typeof(v) != TYPE_INT and typeof(v) != TYPE_FLOAT:
		return -1000
	var f: float = v
	return int(clampf(f, -1000.0, 9.0e15)) if is_finite(f) else -1000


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
	p.goods = FactoryCarry.read(dict.get("goods", {}))
	var ch: Variant = dict.get("char", {})
	if typeof(ch) == TYPE_DICTIONARY:
		p._read_char(ch as Dictionary)
	var nv: PackedFloat64Array = HandFelled.numbers(dict.get("notch", null), 3)
	if not nv.is_empty():
		p.notch_key = ForestCells.cell_key(int(nv[0]), int(nv[1]))
		p.notch = clampf(nv[2], 0.0, HandFelled.MAX_WEIGHT)
	else:
		var rest: PackedFloat64Array = HandFelled.numbers([dict.get("notch_rest", 0.0)], 1)
		if not rest.is_empty():
			p.notch = clampf(rest[0], 0.0, 0.999999)
	return p
