class_name DefsIncidents
extends RefCounted
## Parsen und Prüfen des Abschnitts "incidents" von balance.json (Gegenwind, M6 Teil 2,
## `docs/FORTSCHRITT.md` 18.5, `docs/HOLZWIRTSCHAFT.md` 17.4) für [Defs]. Fehlt der Abschnitt, gibt
## es keine Störungen (`enabled` = false). Reine Logik ohne Nodes.

const KEYS: PackedStringArray = [
	"draw_s",
	"first_after_s",
	"max_active",
	"size_ref_parts",
	"scale_min",
	"scale_max",
	"reach_m",
	"clear_gap_s",
	"resistance_map",
	"kinds"
]
const KIND_KEYS: PackedStringArray = [
	"id",
	"name_key",
	"prompt_key",
	"ticker_keys",
	"end_key",
	"chance_pm",
	"min_s",
	"max_s",
	"share_pm",
	"instant_s",
	"hits",
	"staff_clear_s",
	"qty_min",
	"qty_max",
	"price_mult",
	"max_r_m",
	"start_r_m"
]
## Arten, deren Würfel nicht am Takt, sondern am Blitz hängt (Gewitter-Stromausfall).
const STRIKE_KINDS: PackedStringArray = ["storm"]


## Eine Art von Störung.
class KindDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	## Hinweis für Taste E ("" = nicht behebbar).
	var prompt_key: String = ""
	## Meldungen im Ticker beim Beginn (eine je Fassung, reihum nach Störungs-ID) und am Ende.
	var ticker_keys: PackedStringArray = []
	var end_key: String = ""
	## Eintrittswahrscheinlichkeit je Würfeln in Promille bei Referenzgröße (Gewitter: je Blitz).
	var chance_pm: int = 0
	## Dauer ohne Eingreifen (s, Spanne).
	var min_s: float = 0.0
	var max_s: float = 0.0
	## Anteil des Werks-Durchsatzes, den die Störung bindet, solange sie läuft (Promille).
	var share_pm: int = 0
	## Einmalverlust beim Beginn in Sekunden voller Leistung (z. B. gestohlene Teile).
	var instant_s: float = 0.0
	## Zahl der Handgriffe, die der Spieler zum Beheben braucht (0 = nicht behebbar).
	var hits: int = 0
	## Deckt Personal den Ort ab, endet die Störung nach so vielen Sekunden (0 = keine Wirkung).
	var staff_clear_s: float = 0.0
	## Affen: gestohlene Teile (Spanne). Presse: Preisfaktor. Brand: Start- und Höchstradius (m).
	var qty_min: int = 0
	var qty_max: int = 0
	var price_mult: float = 1.0
	var start_r_m: float = 0.0
	var max_r_m: float = 0.0

	func min_ticks() -> int:
		return maxi(roundi(min_s * float(Simulation.TICK_HZ)), 1)

	func max_ticks() -> int:
		return maxi(roundi(max_s * float(Simulation.TICK_HZ)), min_ticks())

	func is_clearable() -> bool:
		return hits > 0 and prompt_key != ""


class IncidentsDef:
	extends RefCounted
	var enabled: bool = false
	## Würfeln alle so viele Sekunden, erster Wurf nach [member first_after_s].
	var draw_s: float = 60.0
	var first_after_s: float = 300.0
	var max_active: int = 6
	## Die Eintrittswahrscheinlichkeit wächst mit der Zahl der Werksteile: Faktor
	## `Teile / size_ref_parts`, begrenzt auf [scale_min, scale_max].
	var size_ref_parts: int = 12
	var scale_min: float = 0.5
	var scale_max: float = 2.0
	## Abstand (m), aus dem der Spieler eine Störung beheben darf.
	var reach_m: float = 3.0
	## Wartezeit zwischen zwei Handgriffen (s).
	var clear_gap_s: float = 0.8
	## Bestehende Widerstände (Umweltprüfer, Proteste, Presse an der Front, `events.resistance`) →
	## Störungsart, nach der Personal ihren Beginn seltener macht.
	var resistance_map: Dictionary[String, String] = {}
	var kinds: Array[KindDef] = []

	func kind(id: String) -> KindDef:
		for k: KindDef in kinds:
			if k.id == id:
				return k
		return null

	func draw_ticks() -> int:
		return maxi(roundi(draw_s * float(Simulation.TICK_HZ)), 1)

	func first_ticks() -> int:
		return maxi(roundi(first_after_s * float(Simulation.TICK_HZ)), 1)

	func gap_ticks() -> int:
		return maxi(roundi(clear_gap_s * float(Simulation.TICK_HZ)), 1)

	## Größenfaktor in Promille für [param parts] Werksteile.
	func scale_pm(parts: int) -> int:
		var f: float = clampf(float(parts) / float(maxi(size_ref_parts, 1)), scale_min, scale_max)
		return roundi(f * 1000.0)


static func parse(d: Defs, e: Dictionary, out: IncidentsDef) -> void:
	var p: String = "incidents"
	d._check_keys(e, KEYS, p)
	out.enabled = true
	out.draw_s = d._opt_num(e, "draw_s", p, out.draw_s)
	out.first_after_s = d._opt_num(e, "first_after_s", p, out.first_after_s)
	out.max_active = d._opt_int(e, "max_active", p, out.max_active)
	out.size_ref_parts = d._opt_int(e, "size_ref_parts", p, out.size_ref_parts)
	out.scale_min = d._opt_num(e, "scale_min", p, out.scale_min)
	out.scale_max = d._opt_num(e, "scale_max", p, out.scale_max)
	out.reach_m = d._opt_num(e, "reach_m", p, out.reach_m)
	out.clear_gap_s = d._opt_num(e, "clear_gap_s", p, out.clear_gap_s)
	var rm: Variant = e.get("resistance_map", {})
	if typeof(rm) == TYPE_DICTIONARY:
		for k: Variant in rm as Dictionary:
			out.resistance_map[str(k)] = d._as_str((rm as Dictionary)[k], p + ".resistance_map")
	else:
		d._err(p + ".resistance_map", "muss ein Objekt sein")
	for k: Dictionary in d._opt_list(e, "kinds", p):
		out.kinds.append(_parse_kind(d, k, "incidents.kinds[%d]" % out.kinds.size()))


static func _parse_kind(d: Defs, k: Dictionary, p: String) -> KindDef:
	d._check_keys(k, KIND_KEYS, p)
	var kd: KindDef = KindDef.new()
	kd.id = d._req_id(k, p)
	kd.name_key = d._req_key(k, "name_key", p)
	kd.prompt_key = d._opt_str(k, "prompt_key", p, "")
	kd.end_key = d._opt_str(k, "end_key", p, "")
	var tk: Variant = k.get("ticker_keys", [])
	if typeof(tk) == TYPE_ARRAY:
		for v: Variant in tk as Array:
			kd.ticker_keys.append(d._as_str(v, p + ".ticker_keys"))
	else:
		d._err(p + ".ticker_keys", "muss eine Liste sein")
	kd.chance_pm = d._opt_int(k, "chance_pm", p, 0)
	kd.min_s = d._opt_num(k, "min_s", p, 0.0)
	kd.max_s = d._opt_num(k, "max_s", p, kd.min_s)
	kd.share_pm = d._opt_int(k, "share_pm", p, 0)
	kd.instant_s = d._opt_num(k, "instant_s", p, 0.0)
	kd.hits = d._opt_int(k, "hits", p, 0)
	kd.staff_clear_s = d._opt_num(k, "staff_clear_s", p, 0.0)
	kd.qty_min = d._opt_int(k, "qty_min", p, 0)
	kd.qty_max = d._opt_int(k, "qty_max", p, kd.qty_min)
	kd.price_mult = d._opt_num(k, "price_mult", p, 1.0)
	kd.start_r_m = d._opt_num(k, "start_r_m", p, 0.0)
	kd.max_r_m = d._opt_num(k, "max_r_m", p, kd.start_r_m)
	return kd


## Prüft Verweise und Wertebereiche (nach dem Parsen aller Abschnitte).
static func validate(d: Defs, s: IncidentsDef) -> void:
	if not s.enabled:
		return
	d._positive(s.draw_s, "incidents.draw_s")
	d._positive(s.first_after_s, "incidents.first_after_s")
	d._at_least(float(s.max_active), 1.0, "incidents.max_active")
	d._at_least(float(s.size_ref_parts), 1.0, "incidents.size_ref_parts")
	d._in_range(s.scale_min, 0.0, s.scale_max, "incidents.scale_min")
	d._positive(s.reach_m, "incidents.reach_m")
	d._positive(s.clear_gap_s, "incidents.clear_gap_s")
	var ids: Dictionary[String, String] = {}
	for k: KindDef in s.kinds:
		var kp: String = "incidents.kinds[%s]" % k.id
		d._unique(k.id, kp, ids)
		d._in_range(float(k.chance_pm), 0.0, 1000.0, kp + ".chance_pm")
		d._in_range(float(k.share_pm), 0.0, 1000.0, kp + ".share_pm")
		d._at_least(k.max_s, k.min_s, kp + ".max_s")
		d._at_least(float(k.qty_max), float(k.qty_min), kp + ".qty_max")
		d._at_least(k.max_r_m, k.start_r_m, kp + ".max_r_m")
		d._in_range(k.price_mult, 0.0, 1.0, kp + ".price_mult")
		d._at_least(float(k.hits), 0.0, kp + ".hits")
		if k.ticker_keys.is_empty():
			d._err(kp + ".ticker_keys", "mindestens eine Meldung nötig")
		if k.hits > 0 and k.prompt_key == "":
			d._err(kp + ".prompt_key", "behebbare Störung braucht einen Hinweis")
		if d.staff.enabled and not d.staff.incidents.has(k.id):
			d._err(kp, "Art fehlt in staff.incidents")
	for rid: String in s.resistance_map:
		if d.get_resistance_kind(rid) == null:
			d._err("incidents.resistance_map." + rid, "unbekannter Widerstand")
		if s.kind(s.resistance_map[rid]) == null:
			d._err("incidents.resistance_map." + rid, "unbekannte Störungsart")
	for id: String in d.staff.incidents:
		if s.kind(id) == null:
			d._err("incidents.kinds", "Art '%s' aus staff.incidents fehlt" % id)
