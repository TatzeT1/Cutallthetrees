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
## Ort eines Spielers (Paket B2): in der Basis oder in einer Welt (`world:<id>`).
const LOC_BASE: String = "base"
const LOC_WORLD_PREFIX: String = "world:"
## Höchstlänge von ID und Anzeigename beim Laden.
const MAX_ID_LEN: int = 32
const MAX_NAME_LEN: int = 40
## Höchstzahl gemerkter Welt-Lagen beim Laden.
const MAX_WORLD_POS: int = 16

var id: String = DEFAULT_ID
## Anzeigename ("" = noch keiner; im Einzelspiel ungenutzt).
var name: String = ""
## Füße in Weltmetern und Blickrichtung (rad).
var x: float = 0.0
var z: float = 0.0
var yaw: float = 0.0
## Ort ([constant LOC_BASE] oder `world:<id>`). Neue Spieler und jedes Laden beginnen in der
## Basis. [member x], [member z] und [member yaw] sind der Körper am aktuellen Ort; beim Ortswechsel
## ([method leave_loc], Befehl `travel`) merkt sich der Spieler die Lage am alten Ort in
## [member base_pos] bzw. [member world_pos] (je `[x, z, yaw]`, kein Teil des Zustands-Hashs).
var loc: String = LOC_BASE
var base_pos: PackedFloat64Array = []
var world_pos: Dictionary[String, PackedFloat64Array] = {}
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


## Ort der Welt [param wid] als `world:<id>`.
static func world_loc(wid: String) -> String:
	return LOC_WORLD_PREFIX + wid


## true, wenn [param s] ein gültiger Ort ist (`base` oder `world:<id>`).
static func is_valid_loc(s: String) -> bool:
	if s == LOC_BASE:
		return true
	return s.begins_with(LOC_WORLD_PREFIX) and is_valid_id(s.substr(LOC_WORLD_PREFIX.length()))


## true, wenn [param s] als Reiseziel taugt (`base` oder eine Welt-ID).
static func is_valid_dest(s: String) -> bool:
	return s == LOC_BASE or is_valid_id(s)


func in_base() -> bool:
	return loc == LOC_BASE


## ID der Welt, in der der Spieler steht ("" in der Basis).
func world_id() -> String:
	return "" if in_base() else loc.substr(LOC_WORLD_PREFIX.length())


## Merkt die Körperlage am aktuellen Ort (vor dem Wechsel).
func stash_pos() -> void:
	var pos: PackedFloat64Array = PackedFloat64Array([x, z, yaw])
	if in_base():
		base_pos = pos
	else:
		world_pos[world_id()] = pos


## Setzt den Ort und stellt die gemerkte Lage dort wieder her (neuer Ort ohne Merker: 0, 0, 0).
func move_to(p_loc: String) -> void:
	stash_pos()
	loc = p_loc
	var pos: PackedFloat64Array = base_pos if in_base() else world_pos.get(world_id(), [])
	x = pos[0] if pos.size() == 3 else 0.0
	z = pos[1] if pos.size() == 3 else 0.0
	yaw = pos[2] if pos.size() == 3 else 0.0


func to_dict() -> Dictionary:
	var d: Dictionary = {
		"loc": loc,
		"name": name,
		"x": x,
		"z": z,
		"yaw": yaw,
		"vehicle": vehicle,
		"strikes": strikes,
		"felled": felled,
	}
	d["char"] = _char_dict()
	if not base_pos.is_empty():
		d["base_pos"] = Array(base_pos)
	if not world_pos.is_empty():
		var wp: Dictionary = {}
		var wk: Array = world_pos.keys()
		wk.sort()
		for k: Variant in wk:
			wp[k] = Array(world_pos[k as String])
		d["world_pos"] = wp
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


## Lage `[x, z, yaw]` aus [param v] (leer bei kaputten Werten).
static func _pos_of(v: Variant) -> PackedFloat64Array:
	var n: PackedFloat64Array = HandFelled.numbers(v, 3)
	if n.size() != 3:
		return PackedFloat64Array()
	return PackedFloat64Array(
		[
			clampf(n[0], -GameState.MAX_COORD, GameState.MAX_COORD),
			clampf(n[1], -GameState.MAX_COORD, GameState.MAX_COORD),
			wrapf(clampf(n[2], -1e6, 1e6), -PI, PI)
		]
	)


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
	var lc: String = GameState._str(dict.get("loc", ""))
	p.loc = lc if is_valid_loc(lc) else LOC_BASE
	p.base_pos = _pos_of(dict.get("base_pos", null))
	var wpv: Variant = dict.get("world_pos", {})
	if typeof(wpv) == TYPE_DICTIONARY:
		for k: Variant in wpv as Dictionary:
			var pos: PackedFloat64Array = _pos_of((wpv as Dictionary)[k])
			if typeof(k) == TYPE_STRING and is_valid_id(k as String) and pos.size() == 3:
				if p.world_pos.size() < MAX_WORLD_POS:
					p.world_pos[k as String] = pos
	p.strikes = GameState._int(dict, "strikes", 0)
	p.felled = GameState._num(dict, "felled")
	p.logs = HandLogs.codes_from(dict.get("logs", []), DefsHandLogs.MAX_CARRY)
	p.truck_logs = HandLogs.codes_from(dict.get("truck", []), DefsHandLogs.MAX_CARRY)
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
