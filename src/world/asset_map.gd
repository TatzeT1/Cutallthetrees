class_name AssetMap
extends RefCounted
## Asset-Schicht der Ego-Welt (M3 Teil B): lädt und prüft `data/asset_map.json`, das Rollen
## (tree_near_a, stump_a, fern, station_solar …) Modellen aus `assets/vendor/` zuordnet.
## Keine Nodes; die Meshes baut [AssetMeshes] aus den hier beschriebenen Rollen.
##
## Schema (Version 1), Felder mit "_" am Anfang werden ignoriert, jedes andere unbekannte
## Feld ist ein Fehler (Tippfehler-Schutz wie bei balance.json):
## - `palette`: Name -> "#RRGGBB"
## - `roles`: Name -> {model, mode (textured|baked|scene), height_m, width_m,
##   max_triangles, recolor?}; height_m/width_m sind für textured/baked Pflicht.
## - `tree_variants`: [{id, near, mid, far, weight, stretch: [min, max], bloom, trunk?}]
##   (`bloom`: darf blühen, d. h. eine Blütenfarbe statt Laubfarbe bekommen; Standard false;
##   `trunk`: Stammdicke als Faktor, Standard 1; `far_range`: Sichtweite des Fern-Modells in m;
##   `class`: Baumklasse aus balance.json `world.tree_classes`, M5.5b Teil 3; `weight` gilt dann
##   innerhalb der Klasse)
## - `leaf_tints`, `bloom_tints`: Palettennamen (Instanzfarben)
## - `stumps`: Rollen; `undergrowth`, `clump_crowns`: [{role, weight}]
## - `rocks` (optional, M5.5 Teil 2): Rollen der Steine – erst Felsbrocken, dann kleiner Stein
## - Rollen optional mit `tint: "palette"` (M5.5b: grüne Paletten-Texel tönbar, nur baked)
## - Rollen optional mit `sway` (Wind, m an der Spitze) bzw. `animation` (nur `scene`)
## - `fleeing_animals`: [{role, weight, speed_mps}] (M3 Teil C, Szenen mit Animation)
## - `machine_extras`: [{id, producer, roles | procedural, stages: [von, bis] (1-basiert),
##   per_doubling, cap, placement, size_m, hover?, yaw_deg?}] (M5 Teil B, Maschinen-
##   Statisten; Logik in [MachineExtras])
## - `held_tools` (M5.6b): Ego-Werkzeuge der Werkzeug-Leiter in der Reihenfolge von
##   balance.json `tools`: [{tool, model, motion, actions?: {idle, strike, inspect}, tint?,
##   wobble?}]. `model` ist eine eigene Szene (Ursprung am Griff, Werkzeug nach −Z,
##   Echtmaßstab); fehlt die Datei, baut [ToolModels] einen Platzhalter. `motion` ist die
##   Schlag-Bewegung ([method ToolSwing.style_named]); `actions` nennt die Animationen der Szene
##   (Standard idle/strike/inspect, fehlende werden übersprungen); `tint: "rust"` tönt rostrot,
##   `wobble` lässt das Werkzeug nach dem Schlag schlackern. `grip` (Paket Q, H4) beschreibt,
##   wie die Ego-Hand das Werkzeug hält: {pose: fist|pinch, curl, thumb, roll, slide, scale}
##   ([HandGrip]).

const DEFAULT_PATH: String = "res://data/asset_map.json"
const SCHEMA_VERSION: int = 1
const MODES: PackedStringArray = ["textured", "baked", "scene"]
const ROLE_FIELDS: PackedStringArray = [
	"model",
	"mode",
	"height_m",
	"width_m",
	"max_triangles",
	"recolor",
	"sway",
	"hang",
	"shade",
	"animation",
	"yaw_deg",
	"tint",
	"demoss",
	"lift",
	"unbloom",
]
const TOP_FIELDS: PackedStringArray = [
	"version",
	"palette",
	"roles",
	"tree_variants",
	"leaf_tints",
	"bloom_tints",
	"stumps",
	"undergrowth",
	"rocks",
	"clump_crowns",
	"fleeing_animals",
	"machine_extras",
	"held_tools",
]
const HELD_TOOL_FIELDS: PackedStringArray = [
	"tool", "model", "motion", "actions", "tint", "wobble", "grip"
]
const HELD_TOOL_ACTIONS: PackedStringArray = ["idle", "strike", "inspect"]
const HELD_TOOL_TINTS: PackedStringArray = ["", "rust"]
## Prozedurale Statisten (ohne Paket-Modell), siehe MachineExtrasView.
const PROCEDURAL_EXTRAS: PackedStringArray = ["smoke", "laser"]

static var _shared: AssetMap = null

## Fehlermeldungen; leer = gültig.
var errors: PackedStringArray = []
var palette: Dictionary[String, Color] = {}
var roles: Dictionary[String, Role] = {}
var tree_variants: Array[TreeVariant] = []
var leaf_tints: Array[Color] = []
var bloom_tints: Array[Color] = []
var stumps: PackedStringArray = []
var rocks: PackedStringArray = []
var undergrowth: Array[Weighted] = []
var clump_crowns: Array[Weighted] = []
var fleeing_animals: Array[Animal] = []
var machine_extras: Array[MachineExtras.Kind] = []
## Ego-Werkzeuge je Stufe der Werkzeug-Leiter (M5.6b).
var held_tools: Array[HeldToolDef] = []
## Bezugsfarbe der Paletten-Tönung (M5.5b): Mittel der Laubfarben. Die Instanzfarbe wirkt als
## Faktor Instanzfarbe / tint_ref auf die grünen Paletten-Texel.
var tint_ref: Color = Color.WHITE


## Ein Modell mit Normierung.
class Role:
	extends RefCounted
	var name: String = ""
	var model: String = ""
	var mode: String = "baked"
	var height_m: float = 1.0
	var width_m: float = 1.0
	var max_triangles: int = 0
	## Material-Präfix -> Farbe (nur baked).
	var recolor: Dictionary[String, Color] = {}
	## Wind: Auslenkung der Spitze in m (0 = still), M3 Teil C.
	var sway: float = 0.0
	## Hängendes Tier (Faultier): Pendel-Amplitude in m am Fuß (0 = keine), nur `baked`.
	var hang: float = 0.0
	## Helligkeitsfaktor der Vertex-Farben (nur `baked`; 1 = Palette unverändert).
	var shade: float = 1.0
	## Animation der Szene, die abgespielt wird (nur `scene`, z. B. Tiere), sonst "".
	var animation: String = ""
	## Drehung des Paket-Modells um die Hochachse (Grad), damit seine Front nach −Z zeigt
	## (Godot-Vorwärts, Konzept Freie Welt 0c.4). Wird beim Backen eingerechnet bzw. bei
	## Szenen-Rollen auf die Instanz gelegt, damit alle Nutzer dieselbe Konvention sehen.
	var yaw_deg: float = 0.0
	## Tönung (M5.5b, eigene Modelle mit Paletten-Textur): "palette" = grüne Texel der Palette
	## (Laub, Moos, Lianen) nehmen die Instanzfarbe relativ zu [member AssetMap.tint_ref] an;
	## "" = nur weiß umgefärbte Flächen sind tönbar (Paket-Modelle).
	var tint: String = ""
	## Paket Q (H11, Moos-Kappen): grüne Paletten-Texel (Moos) nehmen diese Palettenfarbe an
	## (Alpha 0 = aus). Stümpfe und Stämme mit grüner Kappe wirkten aus der Ferne wie Steine
	## oder Müllsäcke.
	var demoss: Color = Color(0.0, 0.0, 0.0, 0.0)
	## Paket Q: übrige Texel um diesen Anteil zur `demoss`-Farbe ziehen (ohne `demoss`: zu Weiß;
	## 0 = unverändert), z. B. die grau-dunkle Rinde des alten Stumpfs.
	var lift: float = 0.0
	## Paket Q (N4): rote Blüten-Texel nehmen diese Palettenfarbe an und werden wie Laub tönbar
	## (Alpha 0 = aus). Im Mittel- und Fern-Modell der Blütenbäume sind die Blüten große rote
	## Dreiecke, die von unten wie im Kronendach schwebende Fähnchen aussahen.
	var unbloom: Color = Color(0.0, 0.0, 0.0, 0.0)


## Baumart der Einzelbäume: Nah- und Mittel-Modell, Häufigkeit, Streckung in der Höhe.
class TreeVariant:
	extends RefCounted
	var id: String = ""
	var near: String = ""
	var mid: String = ""
	## Fern-Modell derselben Art (M5.5b, gleiche Silhouette wie Nah/Mittel).
	var far: String = ""
	## Stammdicke als Faktor auf ForestCells.TRUNK_RADIUS (M5.5b; Standard 1).
	var trunk: float = 1.0
	## Sichtweite des Fern-Modells (m; 0 = Standard des Streamers). Kleine Bäume verschwinden
	## in der Ferne unter dem Kronendach – dort spart eine kürzere Sichtweite Dreiecke (M5.5b).
	var far_range: float = 0.0
	## Baumklasse (ID aus balance.json `world.tree_classes`; "" = keine Zuordnung).
	var tree_class: String = ""
	var weight: float = 1.0
	var stretch_min: float = 1.0
	var stretch_max: float = 1.0
	## Darf eine Blütenfarbe bekommen (nur Arten, deren Krone dabei nach Baum aussieht).
	var bloom: bool = false


class Weighted:
	extends RefCounted
	var role: String = ""
	var weight: float = 1.0


## Ego-Werkzeug einer Stufe der Werkzeug-Leiter (M5.6b).
class HeldToolDef:
	extends RefCounted
	## ID aus balance.json `tools`.
	var tool: String = ""
	var model: String = ""
	var motion: String = "axe"
	## Animationsnamen der Szene je Aktion (idle, strike, inspect).
	var actions: Dictionary[String, String] = {}
	var tint: String = ""
	var wobble: bool = false
	## Griff der Ego-Hand (Paket Q, H4; `grip`, [HandGrip]).
	var grip: HandGrip.Def = HandGrip.Def.new()


## Fliehendes Tier (M3 Teil C): Szenen-Rolle, Häufigkeit, Laufgeschwindigkeit (m/s).
class Animal:
	extends RefCounted
	var role: String = ""
	var weight: float = 1.0
	var speed: float = 6.0


## Gemeinsame, gültige Instanz aus [constant DEFAULT_PATH] (einmal geladen). Bei Fehlern
## werden sie gemeldet; die Instanz bleibt dann leer.
static func shared() -> AssetMap:
	if _shared == null:
		_shared = load_file()
		for e: String in _shared.errors:
			push_error("asset_map.json: " + e)
	return _shared


static func load_file(path: String = DEFAULT_PATH) -> AssetMap:
	if not FileAccess.file_exists(path):
		var missing: AssetMap = AssetMap.new()
		missing.errors.append("%s: Datei nicht gefunden" % path)
		return missing
	return from_json_string(FileAccess.get_file_as_string(path))


static func from_json_string(text: String) -> AssetMap:
	var json: JSON = JSON.new()
	if json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		var broken: AssetMap = AssetMap.new()
		broken.errors.append("JSON-Fehler oder kein Objekt: %s" % json.get_error_message())
		return broken
	var data: Dictionary = json.data
	return from_dict(data)


static func from_dict(data: Dictionary) -> AssetMap:
	var m: AssetMap = AssetMap.new()
	m._parse(data)
	return m


func is_valid() -> bool:
	return errors.is_empty()


func has_role(role_name: String) -> bool:
	return roles.has(role_name)


func role(role_name: String) -> Role:
	return roles.get(role_name, null)


## Alle referenzierten Modellpfade (für Tests und Export-Prüfung).
func model_paths() -> PackedStringArray:
	var out: PackedStringArray = []
	for r: Role in roles.values():
		if not out.has(r.model):
			out.append(r.model)
	return out


## Index aus einer gewichteten Liste für einen Zufallswert [param x] in [0, 1).
static func pick_weighted(weights: PackedFloat32Array, x: float) -> int:
	var total: float = 0.0
	for w: float in weights:
		total += maxf(w, 0.0)
	if total <= 0.0 or weights.is_empty():
		return 0
	var acc: float = 0.0
	var target: float = clampf(x, 0.0, 1.0) * total
	for i: int in weights.size():
		acc += maxf(weights[i], 0.0)
		if target < acc:
			return i
	return weights.size() - 1


func variant_weights() -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	for v: TreeVariant in tree_variants:
		out.append(v.weight)
	return out


## Mittelwert der Farben (weiß bei leerer Liste).
static func mean_color(colors: Array[Color]) -> Color:
	if colors.is_empty():
		return Color.WHITE
	var sum: Vector3 = Vector3.ZERO
	for c: Color in colors:
		sum += Vector3(c.r, c.g, c.b)
	sum /= float(colors.size())
	return Color(sum.x, sum.y, sum.z)


static func weights_of(list: Array[Weighted]) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	for w: Weighted in list:
		out.append(w.weight)
	return out


func _parse(data: Dictionary) -> void:
	_unknown(data, TOP_FIELDS, "")
	var ver: Variant = data.get("version", -1)
	if not (ver is float or ver is int) or int(str(ver).to_float()) != SCHEMA_VERSION:
		_err("version", "erwartet %d" % SCHEMA_VERSION)
	var pal: Variant = data.get("palette", null)
	if pal is Dictionary:
		var pd: Dictionary = pal
		for k: Variant in pd.keys():
			var key: String = str(k)
			if key.begins_with("_"):
				continue
			var hex: String = str(pd[k])
			if not Color.html_is_valid(hex):
				_err("palette." + key, "keine Farbe: '%s'" % hex)
				continue
			palette[key] = Color.html(hex)
	else:
		_err("palette", "fehlt oder ist kein Objekt")
	var rd: Variant = data.get("roles", null)
	if rd is Dictionary and not (rd as Dictionary).is_empty():
		var rdict: Dictionary = rd
		for k: Variant in rdict.keys():
			var key: String = str(k)
			if key.begins_with("_"):
				continue
			var entry: Variant = rdict[k]
			if entry is Dictionary:
				var ed: Dictionary = entry
				_parse_role(key, ed)
			else:
				_err("roles." + key, "muss ein Objekt sein")
	else:
		_err("roles", "fehlt oder ist leer")
	_parse_variants(data.get("tree_variants", null))
	leaf_tints = _colors(data.get("leaf_tints", null), "leaf_tints")
	tint_ref = mean_color(leaf_tints)
	bloom_tints = _colors(data.get("bloom_tints", null), "bloom_tints")
	var st: Variant = data.get("stumps", null)
	if st is Array and not (st as Array).is_empty():
		for s: Variant in st:
			_require_role(str(s), "stumps")
			stumps.append(str(s))
	else:
		_err("stumps", "fehlt oder ist leer")
	undergrowth = _weighted(data.get("undergrowth", null), "undergrowth")
	var rk: Variant = data.get("rocks", [])
	if rk is Array:
		for r: Variant in rk:
			_require_role(str(r), "rocks")
			rocks.append(str(r))
	else:
		_err("rocks", "muss eine Liste sein")
	clump_crowns = _weighted(data.get("clump_crowns", null), "clump_crowns")
	_parse_animals(data.get("fleeing_animals", null))
	_parse_extras(data.get("machine_extras", []))
	_parse_held_tools(data.get("held_tools", []))


func _parse_role(key: String, e: Dictionary) -> void:
	var p: String = "roles." + key
	_unknown(e, ROLE_FIELDS, p)
	var r: Role = Role.new()
	r.name = key
	r.model = str(e.get("model", ""))
	if (
		not r.model.begins_with("res://assets/vendor/")
		and not r.model.begins_with("res://assets/models/")
	):
		_err(p + ".model", "muss unter res://assets/vendor/ oder res://assets/models/ liegen")
	elif not ResourceLoader.exists(r.model):
		_err(p + ".model", "Datei fehlt: %s" % r.model)
	r.mode = str(e.get("mode", ""))
	if not MODES.has(r.mode):
		_err(p + ".mode", "unbekannt: '%s'" % r.mode)
	var needs_size: bool = r.mode != "scene"
	r.height_m = _num(e, "height_m", p, needs_size, 1.0)
	r.width_m = _num(e, "width_m", p, needs_size, 1.0)
	r.max_triangles = int(_num(e, "max_triangles", p, true, 0.0))
	if e.has("sway"):
		r.sway = _num(e, "sway", p, true, 0.0)
	if e.has("shade"):
		r.shade = _num(e, "shade", p, true, 1.0)
	if e.has("hang"):
		r.hang = _num(e, "hang", p, true, 0.0)
	if e.has("yaw_deg"):
		var yaw: Variant = e.get("yaw_deg")
		if yaw is float or yaw is int:
			r.yaw_deg = float(str(yaw).to_float())
		else:
			_err(p + ".yaw_deg", "muss eine Zahl sein")
	r.tint = str(e.get("tint", ""))
	if r.tint != "" and (r.tint != "palette" or r.mode != "baked"):
		_err(p + ".tint", "nur 'palette' bei mode 'baked'")
	if e.has("demoss"):
		var dm: String = str(e.get("demoss"))
		if r.mode != "baked":
			_err(p + ".demoss", "nur bei mode 'baked'")
		elif not palette.has(dm):
			_err(p + ".demoss", "Palettenfarbe fehlt: '%s'" % dm)
		else:
			r.demoss = palette[dm]
	if e.has("unbloom"):
		var ub: String = str(e.get("unbloom"))
		if r.mode != "baked":
			_err(p + ".unbloom", "nur bei mode 'baked'")
		elif not palette.has(ub):
			_err(p + ".unbloom", "Palettenfarbe fehlt: '%s'" % ub)
		else:
			r.unbloom = palette[ub]
	if e.has("lift"):
		r.lift = _num(e, "lift", p, true, 0.0)
		if r.lift < 0.0 or r.lift > 0.8:
			_err(p + ".lift", "muss zwischen 0 und 0,8 liegen")
	r.animation = str(e.get("animation", ""))
	if e.has("animation") and r.mode != "scene":
		_err(p + ".animation", "nur bei mode 'scene'")
	var rc: Variant = e.get("recolor", {})
	if rc is Dictionary:
		var rcd: Dictionary = rc
		for k: Variant in rcd.keys():
			var col: String = str(rcd[k])
			if not palette.has(col):
				_err(p + ".recolor." + str(k), "Palettenfarbe fehlt: '%s'" % col)
			else:
				r.recolor[str(k)] = palette[col]
	else:
		_err(p + ".recolor", "muss ein Objekt sein")
	roles[key] = r


func _parse_variants(v: Variant) -> void:
	if not (v is Array) or (v as Array).is_empty():
		_err("tree_variants", "fehlt oder ist leer")
		return
	var i: int = 0
	for e: Variant in v:
		var p: String = "tree_variants[%d]" % i
		i += 1
		if not (e is Dictionary):
			_err(p, "muss ein Objekt sein")
			continue
		var d: Dictionary = e
		_unknown(
			d,
			[
				"id",
				"near",
				"mid",
				"far",
				"weight",
				"stretch",
				"bloom",
				"trunk",
				"far_range",
				"class"
			],
			p
		)
		var tv: TreeVariant = TreeVariant.new()
		tv.id = str(d.get("id", ""))
		tv.near = str(d.get("near", ""))
		tv.mid = str(d.get("mid", ""))
		_require_role(tv.near, p + ".near")
		_require_role(tv.mid, p + ".mid")
		tv.far = str(d.get("far", ""))
		_require_role(tv.far, p + ".far")
		tv.weight = _num(d, "weight", p, true, 1.0)
		if d.has("trunk"):
			tv.trunk = _num(d, "trunk", p, true, 1.0)
		if d.has("far_range"):
			tv.far_range = _num(d, "far_range", p, true, 0.0)
		tv.tree_class = str(d.get("class", ""))
		var s: Variant = d.get("stretch", null)
		if s is Array and (s as Array).size() == 2:
			var sa: Array = s
			tv.stretch_min = str(sa[0]).to_float()
			tv.stretch_max = str(sa[1]).to_float()
		if not (tv.stretch_min > 0.0 and tv.stretch_max >= tv.stretch_min):
			_err(p + ".stretch", "braucht [min, max] mit 0 < min <= max")
		var bl: Variant = d.get("bloom", false)
		if not (bl is bool):
			_err(p + ".bloom", "muss true oder false sein")
		else:
			tv.bloom = bl
		tree_variants.append(tv)


func _parse_animals(v: Variant) -> void:
	if not (v is Array) or (v as Array).is_empty():
		_err("fleeing_animals", "fehlt oder ist leer")
		return
	var i: int = 0
	for e: Variant in v:
		var q: String = "fleeing_animals[%d]" % i
		i += 1
		if not (e is Dictionary):
			_err(q, "muss ein Objekt sein")
			continue
		var d: Dictionary = e
		_unknown(d, ["role", "weight", "speed_mps"], q)
		var a: Animal = Animal.new()
		a.role = str(d.get("role", ""))
		_require_role(a.role, q + ".role")
		var r: Role = roles.get(a.role, null)
		if r != null and (r.mode != "scene" or r.animation == ""):
			_err(q + ".role", "braucht mode 'scene' mit animation")
		a.weight = _num(d, "weight", q, true, 1.0)
		a.speed = _num(d, "speed_mps", q, true, 6.0)
		fleeing_animals.append(a)


func _parse_extras(v: Variant) -> void:
	if not (v is Array):
		_err("machine_extras", "muss eine Liste sein")
		return
	var fields: PackedStringArray = [
		"id",
		"producer",
		"roles",
		"procedural",
		"stages",
		"per_doubling",
		"cap",
		"placement",
		"size_m",
		"hover",
		"yaw_deg",
	]
	var i: int = 0
	for e: Variant in v:
		var q: String = "machine_extras[%d]" % i
		i += 1
		if not (e is Dictionary):
			_err(q, "muss ein Objekt sein")
			continue
		var d: Dictionary = e
		_unknown(d, fields, q)
		var k: MachineExtras.Kind = MachineExtras.Kind.new()
		k.id = str(d.get("id", ""))
		k.producer = str(d.get("producer", ""))
		if k.id == "" or k.producer == "":
			_err(q, "braucht id und producer")
		var rl: Variant = d.get("roles", [])
		if rl is Array:
			for rn: Variant in rl:
				_require_role(str(rn), q + ".roles")
				k.roles.append(str(rn))
		k.procedural = str(d.get("procedural", ""))
		if k.roles.is_empty() == (k.procedural == ""):
			_err(q, "braucht entweder roles oder procedural")
		elif k.procedural != "" and not PROCEDURAL_EXTRAS.has(k.procedural):
			_err(q + ".procedural", "unbekannt: '%s'" % k.procedural)
		var st: Variant = d.get("stages", null)
		if st is Array and (st as Array).size() == 2:
			var sa: Array = st
			k.stage_min = int(str(sa[0]).to_float()) - 1
			k.stage_max = int(str(sa[1]).to_float()) - 1
		if not (k.stage_min >= 0 and k.stage_max >= k.stage_min):
			_err(q + ".stages", "braucht [von, bis] mit 1 <= von <= bis")
		k.per_doubling = _num(d, "per_doubling", q, true, 1.0)
		k.cap = int(_num(d, "cap", q, true, 1.0))
		var pl: int = MachineExtras.placement_from_name(str(d.get("placement", "")))
		if pl < 0:
			_err(q + ".placement", "unbekannt: '%s'" % str(d.get("placement", "")))
		else:
			k.placement = pl as MachineExtras.Placement
		k.size_m = _num(d, "size_m", q, true, 8.0)
		if d.has("hover"):
			k.hover = _num(d, "hover", q, true, 0.0)
		var yaw: Variant = d.get("yaw_deg", 0.0)
		if yaw is float or yaw is int:
			k.yaw_offset = deg_to_rad(str(yaw).to_float())
		else:
			_err(q + ".yaw_deg", "muss eine Zahl sein")
		machine_extras.append(k)


func _colors(v: Variant, p: String) -> Array[Color]:
	var out: Array[Color] = []
	if not (v is Array) or (v as Array).is_empty():
		_err(p, "fehlt oder ist leer")
		return out
	for c: Variant in v:
		var key: String = str(c)
		if palette.has(key):
			out.append(palette[key])
		else:
			_err(p, "Palettenfarbe fehlt: '%s'" % key)
	return out


func _weighted(v: Variant, p: String) -> Array[Weighted]:
	var out: Array[Weighted] = []
	if not (v is Array) or (v as Array).is_empty():
		_err(p, "fehlt oder ist leer")
		return out
	var i: int = 0
	for e: Variant in v:
		var q: String = "%s[%d]" % [p, i]
		i += 1
		if not (e is Dictionary):
			_err(q, "muss ein Objekt sein")
			continue
		var d: Dictionary = e
		_unknown(d, ["role", "weight"], q)
		var w: Weighted = Weighted.new()
		w.role = str(d.get("role", ""))
		_require_role(w.role, q + ".role")
		w.weight = _num(d, "weight", q, true, 1.0)
		out.append(w)
	return out


func _num(e: Dictionary, key: String, p: String, required: bool, fallback: float) -> float:
	if not e.has(key):
		if required:
			_err(p + "." + key, "fehlt")
		return fallback
	var v: Variant = e[key]
	if not (v is float or v is int):
		_err(p + "." + key, "muss eine Zahl sein")
		return fallback
	var f: float = str(v).to_float()
	if not f > 0.0:
		_err(p + "." + key, "muss > 0 sein")
		return fallback
	return f


func _require_role(role_name: String, p: String) -> void:
	if not roles.has(role_name):
		_err(p, "Rolle fehlt: '%s'" % role_name)


func _parse_held_tools(raw: Variant) -> void:
	if not (raw is Array):
		_err("held_tools", "muss eine Liste sein")
		return
	var seen: Dictionary[String, bool] = {}
	for i: int in (raw as Array).size():
		var e: Variant = (raw as Array)[i]
		var q: String = "held_tools[%d]" % i
		if not (e is Dictionary):
			_err(q, "kein Objekt")
			continue
		var d: Dictionary = e
		_unknown(d, HELD_TOOL_FIELDS, q)
		var h: HeldToolDef = HeldToolDef.new()
		h.tool = str(d.get("tool", ""))
		h.model = str(d.get("model", ""))
		h.motion = str(d.get("motion", "axe"))
		h.tint = str(d.get("tint", ""))
		h.wobble = d.get("wobble", false) == true
		if h.tool == "" or seen.has(h.tool):
			_err(q + ".tool", "fehlt oder doppelt: '%s'" % h.tool)
		seen[h.tool] = true
		if not h.model.begins_with("res://"):
			_err(q + ".model", "muss mit res:// beginnen")
		if not ToolSwing.is_motion(h.motion):
			_err(q + ".motion", "unbekannt: '%s'" % h.motion)
		if not HELD_TOOL_TINTS.has(h.tint):
			_err(q + ".tint", "unbekannt: '%s'" % h.tint)
		var acts: Variant = d.get("actions", {})
		if not (acts is Dictionary):
			_err(q + ".actions", "muss ein Objekt sein")
			acts = {}
		_unknown(acts as Dictionary, HELD_TOOL_ACTIONS, q + ".actions")
		for k: String in HELD_TOOL_ACTIONS:
			h.actions[k] = str((acts as Dictionary).get(k, k))
		var grip: Variant = d.get("grip", {})
		if not (grip is Dictionary):
			_err(q + ".grip", "muss ein Objekt sein")
			grip = {}
		var grip_errors: PackedStringArray = []
		h.grip = HandGrip.parse(grip as Dictionary, q + ".grip", grip_errors)
		errors.append_array(grip_errors)
		held_tools.append(h)


## Ego-Werkzeug der Leiter-Stufe [param level] (begrenzt) oder null ohne Einträge.
func held_tool(level: int) -> HeldToolDef:
	if held_tools.is_empty():
		return null
	return held_tools[clampi(level, 0, held_tools.size() - 1)]


func _unknown(e: Dictionary, allowed: PackedStringArray, p: String) -> void:
	for k: Variant in e.keys():
		var key: String = str(k)
		if not key.begins_with("_") and not allowed.has(key):
			_err((p + "." if p != "" else "") + key, "unbekanntes Feld")


func _err(path: String, msg: String) -> void:
	errors.append("%s: %s" % [path, msg])
