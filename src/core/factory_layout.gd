class_name FactoryLayout
extends RefCounted
## Werk-Zustand im Spielstand (M5.7 Holzwirtschaft Teil 1, `docs/HOLZWIRTSCHAFT.md` 4, 9.3):
## Bauteile als ganzzahlige Zellen mit Ebene, Drehung, Rezept und Schichtmodell, dazu die
## Auslastung je Stufe aus der letzten Schichtmeldung ([member u]), die Werksausgaben und die
## Bestandsschutz-Marke der Migration v5 → v6. Fundamente (Teil 6) und eigene Blaupausen
## (Teil 4) sind als Listen vorgesehen. Gehört in den Topf Konzern/Welt (PLAN 3.2, Regel 4).
##
## Raster: ein Feld ist 2 m (Front +Y). Ein Bauteil steht mit seiner kleinsten Zelle (x, y) auf
## Ebene lvl; Drehung rot = 0 … 3 in 90°-Schritten gegen den Uhrzeigersinn. Ports liegen in
## Metern auf dem Rand der Grundfläche ([member DefsFactory.PartDef.ports]); zwei Bauteile sind
## verbunden, wenn ein Ausgang und ein Eingang an derselben Stelle mit entgegengesetzter Normale
## liegen. Bänder haben eine Variante im Rezept-Feld: "" gerade, "l"/"r" Kurve (Eingang links
## bzw. rechts, Ausgang vorn).
##
## Reine Daten mit Geometrie-Hilfen, keine Nodes. Laufzeit-Cache des Fluss-Rechners steht in
## [member cap] und den Strom-Feldern (nicht im Spielstand, beim Laden neu gerechnet).

## Gründe, warum ein Bauteil nicht gesetzt werden kann.
const OK: String = ""
const UNKNOWN_PART: String = "unknown_part"
const LOCKED: String = "locked"
const OUT_OF_AREA: String = "out_of_area"
const OCCUPIED: String = "occupied"
const LIMIT: String = "limit"
const BAD_LEVEL: String = "bad_level"
const BAD_ROTATION: String = "bad_rotation"
const BAD_RECIPE: String = "bad_recipe"
const BAD_SHIFT: String = "bad_shift"
## Band-Varianten im Rezept-Feld.
const BELT_VARIANTS: PackedStringArray = ["", "l", "r"]
## Größte Bandlänge eines Zieh-Befehls (Zellen).
const MAX_BELT_PATH: int = 64
## Höchste Ebene (Teil 1: nur der Boden; Fundamente und Etagen kommen in Teil 6).
const MAX_LEVEL: int = 0
## Anzahl der Stufen ([constant DefsFactory.STAGES]).
const STAGES: int = 10

var entities: Array[Entity] = []
## Fundamente [lvl, x0, y0, x1, y1] (Teil 6) und eigene Blaupausen (Teil 4), roh gespeichert.
var foundations: Array = []
var blueprints: Array = []
## Auslastung je Stufe 0 … 9 aus der letzten Schichtmeldung (u_0 = 1).
var u: PackedFloat64Array = []
## Sekunden Spielzeit bis zur nächsten Schichtmeldung.
var latch_left_s: float = 0.0
## Insgesamt für das Werk ausgegeben (Bauteile, abzüglich Erstattungen).
var spent: float = 0.0
## Bestandsschutz (Migration v5 → v6): beim nächsten Bereinigen Musterwerke übergeben.
var grant: bool = false
## Geschenkte Stücke je Bauteiltyp (Bestandsschutz, Debug): werden beim Abriss zuerst
## abgezogen und nie erstattet.
var free: Dictionary[String, int] = {}
## Sekunden Spielzeit bis zur nächsten Prüfung des Interim-Ausbaus (bis Teil 4).
var interim_left_s: float = 0.0
## Laufzeit (nicht im Spielstand): Ergebnis des Fluss-Rechners.
var cap: PackedFloat64Array = []
var demand_mw: float = 0.0
var supply_mw: float = 0.0
var phi: float = 1.0
## Laufzeit: Die Musterwerke wurden gerade übergeben (Ticker beim Start).
var granted_now: bool = false
## Laufzeit: Das alte Werk wurde beim Laden auf die Fabrik F3 umgestellt ([MigrationFactory]);
## die Partie meldet es einmal im Ticker.
var f3_migrated: bool = false
## Laufzeit: zählt jede Änderung des Layouts (Darstellung, Cache).
var revision: int = 0

var _occ: Dictionary[Vector3i, int] = {}
var _occ_dirty: bool = true


## Ein Bauteil im Werk.
class Entity:
	extends RefCounted
	var x: int = 0
	var y: int = 0
	var lvl: int = 0
	var type: String = ""
	var rot: int = 0
	var recipe: String = ""
	## Schichtmodell in Prozent (100 = Normalbetrieb).
	var shift: int = 100

	static func make(
		p_type: String, px: int, py: int, p_rot: int = 0, p_recipe: String = "", p_lvl: int = 0
	) -> Entity:
		var e: Entity = Entity.new()
		e.type = p_type
		e.x = px
		e.y = py
		e.rot = p_rot
		e.recipe = p_recipe
		e.lvl = p_lvl
		return e

	func to_array() -> Array:
		return [x, y, lvl, type, rot, recipe, shift]

	## Zelle aus [x, y, lvl, typ, rot, rezept, schicht] oder null bei kaputten Daten.
	static func from_array(v: Variant) -> Entity:
		if typeof(v) != TYPE_ARRAY or (v as Array).size() != 7:
			return null
		var a: Array = v
		for i: int in [0, 1, 2, 4, 6]:
			if typeof(a[i]) != TYPE_INT and typeof(a[i]) != TYPE_FLOAT:
				return null
			var f: float = a[i]
			if not is_finite(f) or f != floorf(f) or absf(f) > 1.0e6:
				return null
		if typeof(a[3]) != TYPE_STRING or typeof(a[5]) != TYPE_STRING:
			return null
		var nums: PackedInt32Array = []
		for i: int in [0, 1, 2, 4, 6]:
			var f: float = a[i]
			nums.append(int(f))
		var e: Entity = Entity.new()
		e.x = nums[0]
		e.y = nums[1]
		e.lvl = nums[2]
		e.type = (a[3] as String).left(32)
		e.rot = posmod(nums[3], 4)
		e.recipe = (a[5] as String).left(32)
		e.shift = nums[4]
		return e

	func same_as(o: Entity) -> bool:
		return (
			o != null
			and x == o.x
			and y == o.y
			and lvl == o.lvl
			and type == o.type
			and rot == o.rot
			and recipe == o.recipe
			and shift == o.shift
		)

	## Sortierschlüssel (Ebene, y, x).
	func order_key() -> int:
		return ((lvl + 64) << 40) | ((y + 1048576) << 20) | (x + 524288)


## Ein Port eines gesetzten Bauteils: Lage in Metern (x, y) mit Ebene (z), Außen-Normale.
class Port:
	extends RefCounted
	var name: String = ""
	var pos: Vector3i = Vector3i.ZERO
	var normal: Vector2i = Vector2i.ZERO
	var is_input: bool = false


func _init() -> void:
	u.resize(STAGES)
	u.fill(0.0)
	u[0] = 1.0
	cap.resize(STAGES)
	cap.fill(0.0)


# --- Geometrie -------------------------------------------------------------------------------


## Dreht [param v] um rot × 90° gegen den Uhrzeigersinn.
static func rotate(v: Vector2i, rot: int) -> Vector2i:
	match posmod(rot, 4):
		1:
			return Vector2i(-v.y, v.x)
		2:
			return Vector2i(-v.x, -v.y)
		3:
			return Vector2i(v.y, -v.x)
	return v


## Grundfläche in Feldern nach der Drehung.
static func rotated_size(m: DefsFactory.PartDef, rot: int) -> Vector2i:
	return Vector2i(m.size.y, m.size.x) if posmod(rot, 2) == 1 else m.size


## Alle Felder, die [param e] belegt.
static func cells_of(m: DefsFactory.PartDef, e: Entity) -> Array[Vector3i]:
	var out: Array[Vector3i] = []
	var s: Vector2i = rotated_size(m, e.rot)
	for dy: int in s.y:
		for dx: int in s.x:
			out.append(Vector3i(e.x + dx, e.y + dy, e.lvl))
	return out


## Ports von [param e] in Weltlage (Meter, Ebene als z). Bänder: Eingang je Variante.
static func ports_of(m: DefsFactory.PartDef, e: Entity) -> Array[Port]:
	var out: Array[Port] = []
	var s: Vector2i = rotated_size(m, e.rot)
	var cx: int = 2 * e.x + s.x
	var cy: int = 2 * e.y + s.y
	var names: PackedStringArray = PackedStringArray(m.ports.keys())
	names.sort()
	for name: String in names:
		var local: Vector2i = m.ports[name]
		var normal: Vector2i = DefsFactory.normal_of(m, name)
		if m.kind == DefsFactory.KIND_BELT and name == "in" and e.recipe != "":
			local = Vector2i(-1, 0) if e.recipe == "l" else Vector2i(1, 0)
			normal = local
		var p: Port = Port.new()
		p.name = name
		var w: Vector2i = rotate(local, e.rot)
		p.pos = Vector3i(cx + w.x, cy + w.y, e.lvl)
		p.normal = rotate(normal, e.rot)
		p.is_input = DefsFactory.INPUT_PORTS.has(name)
		out.append(p)
	return out


## Zellen eines L-Pfads von (x0, y0) nach (x1, y1): [param corner] 0 = erst x, dann y; 1 = erst
## y, dann x. Leer, wenn länger als [constant MAX_BELT_PATH].
static func l_path(x0: int, y0: int, x1: int, y1: int, corner: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if absi(x1 - x0) + absi(y1 - y0) + 1 > MAX_BELT_PATH:
		return out
	var corner_pt: Vector2i = Vector2i(x1, y0) if corner == 0 else Vector2i(x0, y1)
	var cur: Vector2i = Vector2i(x0, y0)
	out.append(cur)
	for target: Vector2i in [corner_pt, Vector2i(x1, y1)]:
		while cur != target:
			cur += Vector2i(signi(target.x - cur.x), signi(target.y - cur.y))
			out.append(cur)
	return out


## Drehung, deren Front in Richtung [param dir] zeigt (Einheitsvektor), oder −1.
static func rot_for(dir: Vector2i) -> int:
	for r: int in 4:
		if rotate(Vector2i(0, 1), r) == dir:
			return r
	return -1


## Bänder für einen Pfad: je Zelle [rot, variante]. [param in_dir] = Richtung, in der das Gut
## in die erste Zelle läuft; [param out_dir] = Richtung aus der letzten Zelle heraus.
static func belt_cells(
	path: Array[Vector2i], in_dir: Vector2i, out_dir: Vector2i
) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i: int in path.size():
		var d_in: Vector2i = in_dir if i == 0 else path[i] - path[i - 1]
		var d_out: Vector2i = out_dir if i == path.size() - 1 else path[i + 1] - path[i]
		var r: int = rot_for(d_out)
		var variant: int = 0
		if d_in != d_out:
			# Gut kommt von links (läuft nach rechts) = Kurve "l"; sonst "r".
			variant = 1 if rotate(Vector2i(1, 0), r) == d_in else 2
		out.append(Vector2i(maxi(r, 0), variant))
	return out


# --- Belegung --------------------------------------------------------------------------------


## Bauteil-Index auf Feld (x, y, lvl) oder −1.
func index_at(f: DefsFactory.FactoryDef, x: int, y: int, lvl: int = 0) -> int:
	_ensure_occ(f)
	return _occ.get(Vector3i(x, y, lvl), -1)


## Bauteil auf Feld (x, y, lvl) oder null.
func entity_at(f: DefsFactory.FactoryDef, x: int, y: int, lvl: int = 0) -> Entity:
	var i: int = index_at(f, x, y, lvl)
	return entities[i] if i >= 0 else null


## Zahl der Bauteile vom Typ [param type].
func count(type: String) -> int:
	var n: int = 0
	for e: Entity in entities:
		if e.type == type:
			n += 1
	return n


## Prüft, ob [param e] gesetzt werden darf. [param level] = Veredelungsstufe (Freischaltung),
## [param area] = Kantenlänge des Geländes in Feldern. "" = in Ordnung, sonst der Grund.
func can_place(f: DefsFactory.FactoryDef, e: Entity, level: int, area: int) -> String:
	var m: DefsFactory.PartDef = f.part(e.type)
	var why: String = OK
	if m == null:
		why = UNKNOWN_PART
	elif m.unlock_level > level or area <= 0:
		why = LOCKED
	elif e.lvl < 0 or e.lvl > MAX_LEVEL:
		why = BAD_LEVEL
	elif e.rot < 0 or e.rot > 3:
		why = BAD_ROTATION
	elif entities.size() >= f.max_entities:
		why = LIMIT
	else:
		why = check_config(f, e, level)
	if why != OK:
		return why
	_ensure_occ(f)
	for c: Vector3i in cells_of(m, e):
		if c.x < 0 or c.y < 0 or c.x >= area or c.y >= area:
			return OUT_OF_AREA
		if _occ.has(c):
			return OCCUPIED
	return OK


## Prüft Rezept und Schichtmodell von [param e] (ohne Lage).
func check_config(f: DefsFactory.FactoryDef, e: Entity, level: int) -> String:
	var m: DefsFactory.PartDef = f.part(e.type)
	if m == null:
		return UNKNOWN_PART
	if m.kind == DefsFactory.KIND_BELT:
		if not BELT_VARIANTS.has(e.recipe):
			return BAD_RECIPE
	elif e.recipe != "":
		var r: DefsFactory.RecipeDef = f.recipe(e.recipe)
		if r == null or r.machine != e.type or r.unlock_level > level:
			return BAD_RECIPE
	var shift_max: int = f.phase(level).shift_max
	if e.shift != 100 and (not m.is_machine() or not f.shift_steps.has(e.shift)):
		return BAD_SHIFT
	if e.shift > shift_max:
		return BAD_SHIFT
	return OK


## Setzt [param e] ohne Prüfung (vorher [method can_place]).
func add(e: Entity) -> void:
	entities.append(e)
	_occ_dirty = true
	revision += 1


## Entfernt [param e] (gleiches Objekt). true, wenn es dabei war.
func remove(e: Entity) -> bool:
	var i: int = entities.find(e)
	if i < 0:
		return false
	entities.remove_at(i)
	_occ_dirty = true
	revision += 1
	return true


## Entfernt alle Bauteile (ohne Erstattung; geschenkte Stücke bleiben vermerkt, siehe
## [method clamp_free]).
func clear() -> void:
	entities.clear()
	_occ_dirty = true
	revision += 1


## Alle Bauteile in kanonischer Reihenfolge (Ebene, y, x).
func sorted_entities() -> Array[Entity]:
	var out: Array[Entity] = entities.duplicate()
	out.sort_custom(func(a: Entity, b: Entity) -> bool: return a.order_key() < b.order_key())
	return out


func _ensure_occ(f: DefsFactory.FactoryDef) -> void:
	if not _occ_dirty:
		return
	_occ.clear()
	for i: int in entities.size():
		var m: DefsFactory.PartDef = f.part(entities[i].type)
		if m == null:
			continue
		for c: Vector3i in cells_of(m, entities[i]):
			_occ[c] = i
	_occ_dirty = false


# --- Spielstand ------------------------------------------------------------------------------


func to_dict() -> Dictionary:
	var ents: Array = []
	for e: Entity in sorted_entities():
		ents.append(e.to_array())
	var u_out: Array = []
	for v: float in u:
		u_out.append(v)
	return {
		"entities": ents,
		"foundations": foundations.duplicate(true),
		"blueprints": blueprints.duplicate(true),
		"u": u_out,
		"latch_s": latch_left_s,
		"spent": spent,
		"grant": grant,
		"free": _free_out(),
		"interim_s": interim_left_s,
	}


func _free_out() -> Dictionary:
	var keys: Array[String] = free.keys()
	keys.sort()
	var out: Dictionary = {}
	for k: String in keys:
		if free[k] > 0:
			out[k] = free[k]
	return out


## Begrenzt die geschenkten Stücke auf die tatsächlich stehenden.
func clamp_free() -> void:
	var keys: Array[String] = free.keys()
	for k: String in keys:
		var n: int = mini(free[k], count(k))
		if n > 0:
			free[k] = n
		else:
			free.erase(k)


## Tolerant: kaputte Zellen werden übersprungen (Prüfung gegen die Spieldaten in
## [method Factory.sanitize]).
static func from_dict(v: Variant) -> FactoryLayout:
	var l: FactoryLayout = FactoryLayout.new()
	if typeof(v) != TYPE_DICTIONARY:
		return l
	var d: Dictionary = v
	var ents: Variant = d.get("entities", [])
	if typeof(ents) == TYPE_ARRAY:
		for c: Variant in ents as Array:
			var e: Entity = Entity.from_array(c)
			if e != null and l.entities.size() < 5000:
				l.entities.append(e)
	for key: String in ["foundations", "blueprints"]:
		var raw: Variant = d.get(key, [])
		if typeof(raw) == TYPE_ARRAY:
			var arr: Array = (raw as Array).duplicate(true)
			if key == "foundations":
				l.foundations = arr
			else:
				l.blueprints = arr
	var uv: Variant = d.get("u", [])
	if typeof(uv) == TYPE_ARRAY:
		var ua: Array = uv
		for k: int in mini(ua.size(), STAGES):
			if typeof(ua[k]) == TYPE_FLOAT or typeof(ua[k]) == TYPE_INT:
				var f: float = ua[k]
				l.u[k] = clampf(f, 0.0, 1.0) if is_finite(f) else 0.0
	l.u[0] = 1.0
	l.latch_left_s = _num(d.get("latch_s", 0.0))
	l.spent = _num(d.get("spent", 0.0))
	l.grant = typeof(d.get("grant")) == TYPE_BOOL and d["grant"] as bool
	var fr: Variant = d.get("free", {})
	if typeof(fr) == TYPE_DICTIONARY:
		var fd: Dictionary = fr
		for k: Variant in fd:
			if typeof(k) == TYPE_STRING and (k as String).length() <= 64:
				var n: int = int(minf(_num(fd[k]), 5000.0))
				if n > 0:
					l.free[k as String] = n
	l.interim_left_s = _num(d.get("interim_s", 0.0))
	return l


static func _num(v: Variant) -> float:
	if typeof(v) != TYPE_FLOAT and typeof(v) != TYPE_INT:
		return 0.0
	var f: float = v
	return f if is_finite(f) and f > 0.0 else 0.0
