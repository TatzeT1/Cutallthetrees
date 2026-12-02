class_name DefsLogistics
extends RefCounted
## Daten der Werks-Logistik in der Welt (M5.11 Teil 1; `docs/HOLZWIRTSCHAFT.md` 4.3, 4.4, 5.1):
## der Abschnitt `factory3.logistics` von `balance.json` (Händler-Bucht, Hafen mit Kai und Schiff).
## Ausgelagert aus [DefsFactory3] (Dateigrenze). Reine Logik ohne Nodes; alle Zeiten in Takten.

const KEYS: PackedStringArray = [
	"bay",
	"ship_dock_ticks",
	"ship_dwell_ticks",
	"ship_max_dwell_ticks",
	"ship_depart_ticks",
	"ship_away_ticks",
	"ship_load_per_tick",
	"quay_scan_m",
	"quay_water_m",
]


## Der Abschnitt "logistics".
class LogisticsDef:
	extends RefCounted
	## Händler-Bucht: Weltlage (x, z) der Anfahrt und Blickrichtung in Grad (Gierwinkel).
	var bay: Vector2 = Vector2(18.0, 6.0)
	var bay_yaw_deg: float = 0.0
	## Schiff: Anlegen, Mindest- und Höchst-Liegezeit, Ablegen, Wegbleiben, Ladeleistung (Teile je
	## Takt).
	var ship_dock_ticks: int = 150
	var ship_dwell_ticks: int = 80
	var ship_max_dwell_ticks: int = 600
	var ship_depart_ticks: int = 150
	var ship_away_ticks: int = 300
	var ship_load_per_tick: int = 6
	## Kai-Suche: Radius (m) um die Werksmitte und geforderte Wasserstrecke (m) hinter dem Ufer.
	var quay_scan_m: int = 600
	var quay_water_m: int = 24


## Liest [param s] (Abschnitt "logistics", darf fehlen) nach [param out].
static func parse(d: Defs, s: Dictionary, out: LogisticsDef, p: String) -> void:
	d._check_keys(s, KEYS, p)
	if s.has("bay"):
		var a: Variant = s["bay"]
		if typeof(a) != TYPE_ARRAY or (a as Array).size() != 3:
			d._err(p + ".bay", "muss [x, z, Gierwinkel] sein")
		else:
			var arr: Array = a
			out.bay = Vector2(d._as_num(arr[0], p + ".bay[0]"), d._as_num(arr[1], p + ".bay[1]"))
			out.bay_yaw_deg = d._as_num(arr[2], p + ".bay[2]")
	out.ship_dock_ticks = d._opt_int(s, "ship_dock_ticks", p, out.ship_dock_ticks)
	out.ship_dwell_ticks = d._opt_int(s, "ship_dwell_ticks", p, out.ship_dwell_ticks)
	out.ship_max_dwell_ticks = d._opt_int(s, "ship_max_dwell_ticks", p, out.ship_max_dwell_ticks)
	out.ship_depart_ticks = d._opt_int(s, "ship_depart_ticks", p, out.ship_depart_ticks)
	out.ship_away_ticks = d._opt_int(s, "ship_away_ticks", p, out.ship_away_ticks)
	out.ship_load_per_tick = d._opt_int(s, "ship_load_per_tick", p, out.ship_load_per_tick)
	out.quay_scan_m = d._opt_int(s, "quay_scan_m", p, out.quay_scan_m)
	out.quay_water_m = d._opt_int(s, "quay_water_m", p, out.quay_water_m)
	d._at_least(float(out.ship_dock_ticks), 1.0, p + ".ship_dock_ticks")
	d._at_least(float(out.ship_depart_ticks), 1.0, p + ".ship_depart_ticks")
	d._at_least(float(out.ship_load_per_tick), 1.0, p + ".ship_load_per_tick")
	d._at_least(
		float(out.ship_max_dwell_ticks - out.ship_dwell_ticks), 0.0, p + ".ship_max_dwell_ticks"
	)
	d._in_range(float(out.quay_scan_m), 50.0, 2000.0, p + ".quay_scan_m")
