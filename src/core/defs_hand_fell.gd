class_name DefsHandFell
extends RefCounted
## Parsen und Prüfen von `felling.hand_fell` (Minigame „Fallkerb + Fällschnitt“, Entscheidung
## 2026-12-06) für [Defs]. Reine Logik ohne Nodes. Je Werkzeug ein Eintrag mit Zeitfenstern und
## Dauer, dazu die gemeinsamen Regeln für Güte, Richtung und Ertrag ([HandFellRules]).

const MODE_TAP: String = "tap"
const MODE_HOLD: String = "hold"
const KEYS: PackedStringArray = [
	"click_hz",
	"notch_depth",
	"hinge_center",
	"dir_s",
	"yield_min",
	"yield_max",
	"quick_mult",
	"quick_quality",
	"pickup_deg",
	"pickup_mult",
	"hang_width_m",
	"hang_mult",
	"hang_effort",
	"snap_mult",
	"clean_quality",
	"scatter_deg",
	"snap_scatter_deg",
	"near_deg",
	"near_m",
	"near_sp",
	"tools",
]
const TOOL_KEYS: PackedStringArray = [
	"id",
	"mode",
	"notch_hits",
	"marker_s",
	"window",
	"notch_s",
	"cut_s",
	"hinge_tol",
	"duration_s",
]


class ToolDef:
	extends RefCounted
	var id: String = ""
	var mode: String = MODE_TAP
	## Treffer bis zur Kerbtiefe (tap) und Sekunden für eine Markierungs-Überfahrt.
	var notch_hits: int = 0
	var marker_s: float = 1.0
	## Halbe Breite des Trefferfensters (tap) bzw. der Schnittlinien-Toleranz (hold), 0..1.
	var window: float = 0.1
	## Sekunden auf der Linie bis zur Kerbtiefe (hold).
	var notch_s: float = 0.0
	## Sekunden Sägen bis zur Mitte der Bruchleiste.
	var cut_s: float = 3.0
	## Halbe Breite der grünen Zone der Bruchleiste (Anteil des Durchmessers).
	var hinge_tol: float = 0.08
	## Durchschnittliche Dauer des Fällens je Baum (s).
	var duration_s: float = 10.0

	func is_hold() -> bool:
		return mode == MODE_HOLD


class HandFellDef:
	extends RefCounted
	var enabled: bool = false
	var click_hz: float = 3.0
	var notch_depth: float = 0.3
	var hinge_center: float = 0.12
	var dir_s: float = 1.0
	var yield_min: float = 0.85
	var yield_max: float = 1.25
	var quick_mult: float = 0.7
	var quick_quality: float = 0.5
	var pickup_deg: float = 40.0
	var pickup_mult: float = 1.15
	var hang_width_m: float = 0.7
	var hang_mult: float = 0.6
	var hang_effort: float = 1.5
	var snap_mult: float = 0.85
	var clean_quality: float = 0.75
	var scatter_deg: float = 40.0
	var snap_scatter_deg: float = 75.0
	var near_deg: float = 25.0
	var near_m: float = 12.0
	var near_sp: float = 6.0
	var tools: Array[ToolDef] = []

	## Eintrag für die Werkzeug-ID [param id] (null, wenn unbekannt).
	func tool(id: String) -> ToolDef:
		for t: ToolDef in tools:
			if t.id == id:
				return t
		return null


static func parse(d: Defs, e: Dictionary, out: HandFellDef) -> void:
	var p: String = "felling.hand_fell"
	d._check_keys(e, KEYS, p)
	out.enabled = true
	out.click_hz = d._opt_num(e, "click_hz", p, out.click_hz)
	out.notch_depth = d._opt_num(e, "notch_depth", p, out.notch_depth)
	out.hinge_center = d._opt_num(e, "hinge_center", p, out.hinge_center)
	out.dir_s = d._opt_num(e, "dir_s", p, out.dir_s)
	out.yield_min = d._opt_num(e, "yield_min", p, out.yield_min)
	out.yield_max = d._opt_num(e, "yield_max", p, out.yield_max)
	out.quick_mult = d._opt_num(e, "quick_mult", p, out.quick_mult)
	out.quick_quality = d._opt_num(e, "quick_quality", p, out.quick_quality)
	out.pickup_deg = d._opt_num(e, "pickup_deg", p, out.pickup_deg)
	out.pickup_mult = d._opt_num(e, "pickup_mult", p, out.pickup_mult)
	out.hang_width_m = d._opt_num(e, "hang_width_m", p, out.hang_width_m)
	out.hang_mult = d._opt_num(e, "hang_mult", p, out.hang_mult)
	out.hang_effort = d._opt_num(e, "hang_effort", p, out.hang_effort)
	out.snap_mult = d._opt_num(e, "snap_mult", p, out.snap_mult)
	out.clean_quality = d._opt_num(e, "clean_quality", p, out.clean_quality)
	out.scatter_deg = d._opt_num(e, "scatter_deg", p, out.scatter_deg)
	out.snap_scatter_deg = d._opt_num(e, "snap_scatter_deg", p, out.snap_scatter_deg)
	out.near_deg = d._opt_num(e, "near_deg", p, out.near_deg)
	out.near_m = d._opt_num(e, "near_m", p, out.near_m)
	out.near_sp = d._opt_num(e, "near_sp", p, out.near_sp)
	for t: Dictionary in d._req_list(e, "tools", p):
		var tp: String = "%s.tools[%d]" % [p, out.tools.size()]
		d._check_keys(t, TOOL_KEYS, tp)
		var td: ToolDef = ToolDef.new()
		td.id = d._req_str(t, "id", tp)
		td.mode = d._opt_str(t, "mode", tp, MODE_TAP)
		td.notch_hits = d._opt_int(t, "notch_hits", tp, 0)
		td.marker_s = d._opt_num(t, "marker_s", tp, td.marker_s)
		td.window = d._opt_num(t, "window", tp, td.window)
		td.notch_s = d._opt_num(t, "notch_s", tp, 0.0)
		td.cut_s = d._opt_num(t, "cut_s", tp, td.cut_s)
		td.hinge_tol = d._opt_num(t, "hinge_tol", tp, td.hinge_tol)
		td.duration_s = d._opt_num(t, "duration_s", tp, td.duration_s)
		out.tools.append(td)


static func validate(d: Defs, h: HandFellDef) -> void:
	if not h.enabled:
		return
	var p: String = "felling.hand_fell"
	d._positive(h.click_hz, p + ".click_hz")
	d._in_range(h.notch_depth, 0.1, 0.6, p + ".notch_depth")
	d._in_range(h.hinge_center, 0.04, 0.3, p + ".hinge_center")
	d._in_range(h.yield_min, 0.1, 1.0, p + ".yield_min")
	d._at_least(h.yield_max, h.yield_min, p + ".yield_max")
	d._in_range(h.quick_mult, 0.1, 1.0, p + ".quick_mult")
	d._in_range(h.quick_quality, 0.0, 1.0, p + ".quick_quality")
	d._in_range(h.clean_quality, 0.1, 1.0, p + ".clean_quality")
	d._at_least(h.hang_effort, 1.0, p + ".hang_effort")
	d._at_least(h.near_sp, 0.0, p + ".near_sp")
	d._at_least(h.hang_width_m, 0.0, p + ".hang_width_m")
	var prev: float = INF
	for i: int in d.tools.size():
		var td: ToolDef = h.tool(d.tools[i].id)
		var tp: String = "%s.tools[%s]" % [p, d.tools[i].id]
		if td == null:
			d._err(tp, "Pflichtfeld fehlt (jedes Werkzeug braucht einen Eintrag)")
			continue
		if td.mode != MODE_TAP and td.mode != MODE_HOLD:
			d._err(tp + ".mode", "erlaubt: tap, hold")
		d._in_range(td.window, 0.02, 0.5, tp + ".window")
		d._in_range(td.hinge_tol, 0.01, h.hinge_center - 0.01, tp + ".hinge_tol")
		d._positive(td.cut_s, tp + ".cut_s")
		d._positive(td.marker_s, tp + ".marker_s")
		d._positive(td.duration_s, tp + ".duration_s")
		if td.is_hold():
			d._positive(td.notch_s, tp + ".notch_s")
		else:
			d._at_least(float(td.notch_hits), 1.0, tp + ".notch_hits")
		if td.duration_s > prev:
			d._err(tp + ".duration_s", "darf nicht länger sein als beim schwächeren Werkzeug")
		prev = td.duration_s
	for td: ToolDef in h.tools:
		if ToolKit.index_of(d, td.id) < 0:
			d._err(p + ".tools." + td.id, "unbekanntes Werkzeug")
