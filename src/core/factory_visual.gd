class_name FactoryVisual
extends RefCounted
## Darstellungs-Logik des Werks in der Welt (M5.7 Holzwirtschaft Teil 3, `docs/HOLZWIRTSCHAFT.md`
## 2.1, 4.1, 4.2, 9.6). Reine Ansicht: liest Layout und Ergebnis des Fluss-Rechners
## ([FactoryFlow.Result]) und rechnet daraus Lagen, Lose auf den Bändern, Animationstempo,
## Statusleuchten, Reststoff-Haufen, Rampen-Lkw, Zaun und Kollision. Nichts davon wirkt auf den
## Spielstand oder den Koop-Determinismus; die Szene baut [code]FactoryView[/code].
##
## Lage (vermessen mit `tools/factory_site.gd`, Änderungslog 2026-11-28 Teil 3): Das Raster
## beginnt mit seiner Südwest-Ecke bei [constant SITE_ORIGIN] (Welt-x/z, 17 m östlich des
## Flugfelds) und wächst mit der Ausbaustufe nach Osten (+x) und Norden (−z). Feld (x, y) liegt
## bei Welt (SITE_ORIGIN.x + 2x, SITE_ORIGIN.y − 2y); die Werks-Front +y zeigt nach −z, wie die
## Modell-Front (Blender +Y) nach dem Import. Drehung rot = rot · 90° um die Hochachse.
##
## Lose sind zustandslos: Los i von n auf einem Band steht bei s = fract(t · v / L + i / n)
## entlang des Bandwegs; aufeinanderfolgende Bänder mit gleichem Fluss passen damit ohne
## Sprung aneinander. Ein gestautes Band zeigt volle, stehende Lose.

## Südwest-Ecke des Werksrasters in Weltmetern (x, z). Seit M5.13 (Gelände aus Blender) die
## Südwest-Ecke des Baulands der Karte (X 80…240 / Z 30…190, eben, `manifest.json` `factory_site`):
## das Raster wächst von Z 190 nach Norden bis Z 46 und liegt damit nicht mehr im Hauptfluss.
const SITE_ORIGIN: Vector2 = Vector2(88.0, 190.0)
## Kantenlänge eines Felds (m).
const CELL_M: float = 2.0
## Kante des größten Werksgeländes (m; `balance.json` factory.phases.area höchstens 72 Felder,
## geprüft in test_factory_visual.gd). Dort liegen keine Stümpfe, Steine und kein Gras.
const SITE_MAX_EDGE_M: float = 144.0
## Höhe der Bandoberfläche über dem Boden (Ports der Manifeste, m) und eines Stapels im Stau.
const BELT_Y: float = 0.8
const STACK_Y: float = 0.45
## Ab dieser Entfernung (m) zeigt das Werk die `_far`-Modelle; Lose nur bis [constant LOT_RANGE],
## höchstens [constant MAX_LOTS]; Animationen (Szenen) nur bis [constant ANIM_RANGE].
const FAR_RANGE: float = 300.0
const LOT_RANGE: float = 80.0
## Schwere Los-Modelle (über [constant LOT_HEAVY_TRIS] Dreiecke) zeigen jenseits von
## [constant LOT_DETAIL_RANGE] einen einfachen Quader (9.6: Lose ≤ 0,3 Mio. Dreiecke).
const LOT_DETAIL_RANGE: float = 15.0
const LOT_HEAVY_TRIS: int = 400
const MAX_LOTS: int = 600
const ANIM_RANGE: float = 45.0
const MAX_ANIMATED: int = 12
## Rauch- und Fackel-Systeme (9.6: höchstens 12); ab FAR_RANGE nur Großblock und Kohle.
const MAX_SMOKE: int = 12
const SMOKE_FAR_MODELS: PackedStringArray = ["power/power_megablock", "power/power_coal"]
## Los-Modelle nach dem Konzernstatistik-Faktor N (2.1): Rang 1 unter 10, 2 unter 100, 3 unter
## 1.000, 4 unter 100.000, sonst 5.
const LOT_RANK_LIMITS: PackedFloat64Array = [10.0, 100.0, 1000.0, 100000.0]
## Längste Los-Länge auf dem Band (m); größere Los-Modelle werden verkleinert.
const LOT_MAX_LEN: float = 1.8
## Breiteste Los-Breite quer zum Band (m, Gurt ohne Seitenholme; Paket Q, N9: Stämme ragten
## über das Band). Gilt auch für das schräg obenauf liegende Stau-Los.
const LOT_MAX_W: float = 0.95
## Drehung (rad) des Stau-Loses obenauf gegen das untere.
const JAM_TWIST: float = 0.12
## Zaun: Feldlänge (m) und Tor in der Mitte der Westseite (zum Basislager).
const FENCE_SEG_M: float = 4.0
## Rampen-Lkw: Ladung je Fahrt (Einheiten) und Grenzen des Takts (s).
const TRUCK_LOAD: float = 40.0
const TRUCK_PERIOD_MIN: float = 14.0
const TRUCK_PERIOD_MAX: float = 90.0
## Anteil des Takts für An- und Abfahrt (je) und Anfahrtsweg (m).
const TRUCK_DRIVE_SHARE: float = 0.15
const TRUCK_APPROACH_M: float = 22.0
## Maße des Lkw-Modells `vehicles/logging_truck` (halbe Länge und Breite, m) und Abstand des
## Hecks zur Rampe (Playtest-Runde 2, A2: Lkw ragten 3,7 m in die Rampe und darüber hinaus in
## die Maschinen dahinter).
const TRUCK_HALF_LEN: float = 7.2
const TRUCK_HALF_WIDTH: float = 1.45
const TRUCK_GAP: float = 0.4
## Reststoff-Haufen nach Überlauf (Einheiten/s): Größe 2 ab 2, Größe 3 ab 8.
const PILE_STEPS: PackedFloat64Array = [2.0, 8.0]

## Farben der Statusleuchten je [code]FactoryFlow.STATUS_*[/code].
const BEACON_COLORS: Array[Color] = [
	Color(0.55, 0.57, 0.6),  # Leerlauf
	Color(0.25, 0.9, 0.35),  # läuft
	Color(1.0, 0.82, 0.15),  # Eingang fehlt
	Color(0.95, 0.2, 0.15),  # Ausgang voll
	Color(1.0, 0.5, 0.1),  # gedrosselt
	Color(0.4, 0.55, 0.95),  # kein Rezept
]


## Lage eines Bauteils in der Welt.
class Pose:
	extends RefCounted
	## Mitte der Grundfläche (Welt-x/z).
	var at: Vector2 = Vector2.ZERO
	## Drehung um die Hochachse (rad, wie `rotation.y`).
	var yaw: float = 0.0
	## Halbe Ausdehnung der Grundfläche nach der Drehung (m, Welt-x/z).
	var half: Vector2 = Vector2.ONE


## Ein Los auf einem Band: Lage (Welt-x/z), Kurs, Modell und Bauteil (Index im Layout).
class Lot:
	extends RefCounted
	var at: Vector2 = Vector2.ZERO
	var yaw: float = 0.0
	var good: String = ""
	var entity: int = -1
	## Lage im Stapel: gestaute Bänder schieben die Lose übereinander (0 = auf dem Band).
	var level: int = 0


# --- Lage ------------------------------------------------------------------------------------


## Welt-x/z eines Punkts im Werksraster in Metern ([param mx], [param my]; Ports, Mitten).
static func to_world(mx: float, my: float) -> Vector2:
	return Vector2(SITE_ORIGIN.x + mx, SITE_ORIGIN.y - my)


## Werksraster in Metern zu einem Weltpunkt (Umkehrung von [method to_world]).
static func to_grid(w: Vector2) -> Vector2:
	return Vector2(w.x - SITE_ORIGIN.x, SITE_ORIGIN.y - w.y)


## Drehung (rad) zu rot = 0 … 3.
static func yaw_of(rot: int) -> float:
	return float(posmod(rot, 4)) * PI * 0.5


## Mitte, Drehung und halbe Ausdehnung von [param e].
static func pose(m: DefsFactory.PartDef, e: FactoryLayout.Entity) -> Pose:
	var s: Vector2i = FactoryLayout.rotated_size(m, e.rot)
	var p: Pose = Pose.new()
	p.at = to_world(CELL_M * e.x + s.x, CELL_M * e.y + s.y)
	p.yaw = yaw_of(e.rot)
	p.half = Vector2(s.x, s.y)
	return p


## Werksgelände der Kantenlänge [param area] Felder als Rechteck in Weltmetern (x, z, Breite,
## Tiefe; z wächst nach Süden).
static func site_rect(area: int) -> Rect2:
	var edge: float = float(area) * CELL_M
	return Rect2(SITE_ORIGIN.x, SITE_ORIGIN.y - edge, edge, edge)


## true, wenn der Weltpunkt (wx, wz) auf dem größten Werksgelände liegt (plus [param margin] m).
static func in_site(wx: float, wz: float, margin: float = 0.0) -> bool:
	return (
		wx >= SITE_ORIGIN.x - margin
		and wx <= SITE_ORIGIN.x + SITE_MAX_EDGE_M + margin
		and wz <= SITE_ORIGIN.y + margin
		and wz >= SITE_ORIGIN.y - SITE_MAX_EDGE_M - margin
	)


## Neues Layout nur mit den Bauteilen, deren Eintrag in [param mask] ≠ 0 ist (dieselben Objekte;
## die Ansicht rechnet damit Wände und Annahmen nur für sichtbare Teile).
static func subset(layout: FactoryLayout, mask: PackedByteArray) -> FactoryLayout:
	var out: FactoryLayout = FactoryLayout.new()
	for i: int in mini(layout.entities.size(), mask.size()):
		if mask[i] != 0:
			out.entities.append(layout.entities[i])
	return out


## Mitte der belegten Fläche (Welt-x/z) oder die Mitte des Geländes, wenn das Werk leer ist.
static func center_of(fd: DefsFactory.FactoryDef, layout: FactoryLayout, area: int) -> Vector2:
	var lo: Vector2 = Vector2(INF, INF)
	var hi: Vector2 = Vector2(-INF, -INF)
	for e: FactoryLayout.Entity in layout.entities:
		var m: DefsFactory.PartDef = fd.part(e.type)
		if m == null:
			continue
		var p: Pose = pose(m, e)
		lo = Vector2(minf(lo.x, p.at.x - p.half.x), minf(lo.y, p.at.y - p.half.y))
		hi = Vector2(maxf(hi.x, p.at.x + p.half.x), maxf(hi.y, p.at.y + p.half.y))
	if lo.x > hi.x:
		return site_rect(maxi(area, 1)).get_center()
	return (lo + hi) * 0.5


# --- Modelle, Lose, Tempo --------------------------------------------------------------------


## Los-Rang 1 … 5 zum Konzernstatistik-Faktor [param n] (Statistik-Bäume je Weltstamm).
static func lot_rank(n: float) -> int:
	for i: int in LOT_RANK_LIMITS.size():
		if n < LOT_RANK_LIMITS[i]:
			return i + 1
	return LOT_RANK_LIMITS.size() + 1


## Modell ("ordner/id") eines Guts auf dem Band; Stämme wechseln mit dem Los-Rang.
static func lot_model(fd: DefsFactory.FactoryDef, good: String, rank: int) -> String:
	if good == "log":
		return "goods/lot_rank%d" % clampi(rank, 1, LOT_RANK_LIMITS.size() + 1)
	var it: DefsFactory.ItemDef = fd.item(good)
	return it.model if it != null and it.belt else ""


## Maßstab (≤ 1) eines Los-Modells der Länge [param len_m] (längs zum Band) und Breite
## [param width_m] (quer), damit es höchstens [constant LOT_MAX_LEN] lang ist und, um
## [param twist] (rad) gedreht, höchstens [constant LOT_MAX_W] breit über dem Gurt liegt.
static func lot_scale(len_m: float, width_m: float, twist: float = 0.0) -> float:
	var s: float = minf(1.0, LOT_MAX_LEN / maxf(len_m, 0.1))
	var a: float = absf(twist)
	var across: float = maxf(width_m, 0.0) * cos(a) + maxf(len_m, 0.0) * sin(a)
	if across > 1e-6:
		s = minf(s, LOT_MAX_W / across)
	return s


## Modell-Name eines Bandes: gerade oder Kurve.
static func belt_model(m: DefsFactory.PartDef, e: FactoryLayout.Entity) -> String:
	if m.kind == DefsFactory.KIND_BELT and e.recipe != "":
		return m.model.get_base_dir().path_join("belt_curve")
	return m.model


## Sichtbares Bandtempo (m/s) zur Werksnorm [param norm] (St/s): 30 → 1 m/s, je Verdopplung
## +0,5 m/s, höchstens 3 m/s.
static func belt_speed(norm: float) -> float:
	if not norm > 0.0:
		return 0.0
	return clampf(1.0 + 0.5 * log(norm / 30.0) / log(2.0), 0.5, 3.0)


## Lose je Bandfeld (2 m) für ein Los-Modell der Länge [param len_m] (m).
static func slots_per_cell(len_m: float) -> int:
	return clampi(floori(CELL_M / maxf(minf(len_m, LOT_MAX_LEN), 0.5) + 1e-6), 1, 3)


## Zahl der Lose auf einem Band mit Fluss [param flow] bei Werksnorm [param norm]: Anteil der
## Plätze nach Auslastung, ab dem ersten Stamm mindestens einer; gestaut alle Plätze.
static func lot_count(flow: float, norm: float, slots: int, jammed: bool) -> int:
	if jammed:
		return slots
	if not flow > 1e-9 or not norm > 0.0:
		return 0
	return clampi(roundi(float(slots) * clampf(flow / norm, 0.0, 1.0)), 1, slots)


## Weg-Anteil s (0 … 1) von Los [param i] aus [param n] zur Zeit [param t] (s) bei Tempo
## [param speed] (m/s) und Weglänge [param len_m]; gestaut stehen die Lose gleichmäßig verteilt.
static func lot_offset(t: float, speed: float, len_m: float, i: int, n: int, jammed: bool) -> float:
	var k: float = float(i) / float(maxi(n, 1))
	if jammed or not len_m > 0.0:
		return k + 0.5 / float(maxi(n, 1))
	return fposmod(t * speed / len_m + k, 1.0)


## Punkt (Werksraster, m) und Richtung auf dem Bandweg von [param a] (Eingang) über
## [param c] (Mitte) nach [param b] (Ausgang) beim Anteil [param s] (quadratische Kurve; bei
## geraden Bändern liegt c auf der Strecke).
static func path_point(a: Vector2, c: Vector2, b: Vector2, s: float) -> PackedVector2Array:
	var u: float = clampf(s, 0.0, 1.0)
	var p: Vector2 = a * (1.0 - u) * (1.0 - u) + c * 2.0 * (1.0 - u) * u + b * u * u
	var d: Vector2 = (c - a) * 2.0 * (1.0 - u) + (b - c) * 2.0 * u
	return PackedVector2Array([p, d.normalized() if d.length() > 1e-6 else Vector2(0.0, 1.0)])


## Bandweg eines Bauteils (Werksraster, m): [Eingang, Mitte, Ausgang]; leer ohne Weg.
static func belt_path(m: DefsFactory.PartDef, e: FactoryLayout.Entity) -> PackedVector2Array:
	var a: Vector2 = Vector2.INF
	var b: Vector2 = Vector2.INF
	for p: FactoryLayout.Port in FactoryLayout.ports_of(m, e):
		if p.name == "in":
			a = Vector2(p.pos.x, p.pos.y)
		elif p.name == "out_main":
			b = Vector2(p.pos.x, p.pos.y)
	var s: Vector2i = FactoryLayout.rotated_size(m, e.rot)
	var c: Vector2 = Vector2(CELL_M * e.x + s.x, CELL_M * e.y + s.y)
	if a == Vector2.INF:
		return PackedVector2Array()
	if b == Vector2.INF:
		# Senken (Rampe): bis zur Mitte.
		b = c
		c = (a + b) * 0.5
	elif m.kind != DefsFactory.KIND_BELT or e.recipe == "":
		c = (a + b) * 0.5
	return PackedVector2Array([a, c, b])


## Länge eines Bandwegs (m), angenähert über acht Teilstrecken.
static func path_length(path: PackedVector2Array) -> float:
	if path.size() < 3:
		return 0.0
	var total: float = 0.0
	var prev: Vector2 = path[0]
	for k: int in range(1, 9):
		var q: Vector2 = path_point(path[0], path[1], path[2], float(k) / 8.0)[0]
		total += prev.distance_to(q)
		prev = q
	return total


## Bauteile mit Bandweg (Bänder, Weichen, Zusammenführungen, Rampen).
static func carries_lots(m: DefsFactory.PartDef) -> bool:
	return (
		m.kind
		in [
			DefsFactory.KIND_BELT,
			DefsFactory.KIND_SPLITTER,
			DefsFactory.KIND_OVERFLOW,
			DefsFactory.KIND_MERGER,
			DefsFactory.KIND_SINK,
		]
	)


## Lose aller Bänder im Umkreis [param range_m] um [param eye] (Welt-x/z) zur Zeit [param t]:
## höchstens [param cap] Stück, nächste Bänder zuerst. [param n_stat] = Konzernstatistik-Faktor
## (Los-Rang), [param lot_len] = Länge je Los-Modell (m, fehlend = 1,6 m).
static func lots(
	fd: DefsFactory.FactoryDef,
	layout: FactoryLayout,
	res: FactoryFlow.Result,
	norm: float,
	n_stat: float,
	t: float,
	eye: Vector2,
	range_m: float = LOT_RANGE,
	cap: int = MAX_LOTS,
	lot_len: Dictionary[String, float] = {}
) -> Array[Lot]:
	var out: Array[Lot] = []
	if res == null or res.in_flow.size() != layout.entities.size():
		return out
	var order: Array[Vector2] = []
	for i: int in layout.entities.size():
		var e: FactoryLayout.Entity = layout.entities[i]
		var m: DefsFactory.PartDef = fd.part(e.type)
		if m == null or not carries_lots(m):
			continue
		var d: float = pose(m, e).at.distance_to(eye)
		if d <= range_m and (res.in_flow[i] > 1e-9 or res.jam[i] != 0):
			order.append(Vector2(d, i))
	order.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var rank: int = lot_rank(n_stat)
	var speed: float = belt_speed(norm)
	for o: Vector2 in order:
		var i: int = int(o.y)
		var e: FactoryLayout.Entity = layout.entities[i]
		var m: DefsFactory.PartDef = fd.part(e.type)
		var good: String = res.in_good[i]
		var model: String = lot_model(fd, good, rank)
		if model == "":
			continue
		var path: PackedVector2Array = belt_path(m, e)
		var len_m: float = path_length(path)
		if len_m <= 0.0:
			continue
		var jammed: bool = res.jam[i] != 0
		var ll: float = lot_len.get(model, 1.6)
		var slots: int = maxi(roundi(len_m / CELL_M * slots_per_cell(ll)), 1)
		var n: int = lot_count(res.in_flow[i], norm, slots, jammed)
		for k: int in n:
			if out.size() >= cap:
				return out
			var s: float = lot_offset(t, speed, len_m, k, n, jammed)
			var pd: PackedVector2Array = path_point(path[0], path[1], path[2], s)
			var lot: Lot = Lot.new()
			lot.at = to_world(pd[0].x, pd[0].y)
			# Richtung im Raster (x, y) -> Welt (x, −z); Kurs wie rotation.y (Front −Z).
			lot.yaw = atan2(-pd[1].x, pd[1].y)
			lot.good = model
			lot.entity = i
			out.append(lot)
			if jammed and out.size() < cap:
				# Stau: ein zweites Los liegt schräg obenauf.
				var top: Lot = Lot.new()
				top.at = lot.at
				top.yaw = lot.yaw + JAM_TWIST
				top.good = model
				top.entity = i
				top.level = 1
				out.append(top)
	return out


## Animationstempo einer Maschine (0 = steht): läuft 1, gedrosselt φ, Eingang fehlt nach
## Auslastung (mindestens 0,25), Ausgang voll/Leerlauf 0.
static func anim_speed(status: int, rate: float, full_rate: float, phi: float) -> float:
	match status:
		FactoryFlow.STATUS_RUNNING:
			return 1.0
		FactoryFlow.STATUS_THROTTLED:
			return clampf(phi, 0.15, 1.0)
		FactoryFlow.STATUS_MISSING_INPUT:
			if rate > 1e-9 and full_rate > 0.0:
				return clampf(rate / full_rate, 0.25, 1.0)
	return 0.0


## Farbe der Statusleuchte.
static func beacon_color(status: int) -> Color:
	return BEACON_COLORS[clampi(status, 0, BEACON_COLORS.size() - 1)]


## true, wenn das Bauteil eine Statusleuchte trägt (Maschinen und Kraftwerke).
static func has_beacon(m: DefsFactory.PartDef) -> bool:
	return m.is_machine() or m.is_plant()


## true, wenn das Bauteil raucht: laufende Kraftwerke mit Brennstoff, Köhlerofen und Papiermühle.
static func smokes(m: DefsFactory.PartDef, status: int, rate: float) -> bool:
	if m.is_plant():
		return rate > 1e-9
	return (
		m.is_machine()
		and m.model.get_file() in ["charcoal_kiln", "pulp"]
		and status in [FactoryFlow.STATUS_RUNNING, FactoryFlow.STATUS_THROTTLED]
	)


# --- Reststoff, Lkw, Zaun, Kollision ---------------------------------------------------------


## Größe 1 … 3 des Reststoff-Haufens bei Überlauf [param spill] (Einheiten/s); 0 = keiner.
static func pile_size(spill: float) -> int:
	if not spill > 1e-9:
		return 0
	var k: int = 1
	for step: float in PILE_STEPS:
		if spill >= step:
			k += 1
	return k


## Lage (Welt-x/z) des Haufens vor dem Nebenausgang von [param e], 1,5 m nach außen.
static func pile_at(m: DefsFactory.PartDef, e: FactoryLayout.Entity) -> Vector2:
	for p: FactoryLayout.Port in FactoryLayout.ports_of(m, e):
		if p.name == "out_side":
			var q: Vector2 = Vector2(p.pos.x, p.pos.y) + Vector2(p.normal) * 2.2
			return to_world(q.x, q.y)
	return pose(m, e).at


## Takt (s) des Rampen-Lkw bei [param flow] Einheiten/s.
static func truck_period(flow: float) -> float:
	if not flow > 1e-9:
		return 0.0
	return clampf(TRUCK_LOAD / flow, TRUCK_PERIOD_MIN, TRUCK_PERIOD_MAX)


## Rampen-Lkw zur Zeit [param t]: Abstand (m) vor der Rampe (0 = steht an der Rampe, < 0 = nicht
## zu sehen). [param seed_i] versetzt die Rampen gegeneinander.
static func truck_distance(t: float, flow: float, seed_i: int) -> float:
	var period: float = truck_period(flow)
	if period <= 0.0:
		return -1.0
	var u: float = fposmod(t / period + float(seed_i) * 0.37, 1.0)
	if u < TRUCK_DRIVE_SHARE:
		return TRUCK_APPROACH_M * (1.0 - u / TRUCK_DRIVE_SHARE)
	if u > 1.0 - TRUCK_DRIVE_SHARE:
		return TRUCK_APPROACH_M * (u - (1.0 - TRUCK_DRIVE_SHARE)) / TRUCK_DRIVE_SHARE
	return 0.0


## Ladestelle der Rampe (Werksraster, m: Mitte des geparkten Lkw, Heck an der Rampe) und
## Richtung nach außen (Front der Rampe).
static func dock_bay(m: DefsFactory.PartDef, e: FactoryLayout.Entity) -> PackedVector2Array:
	var p: Pose = pose(m, e)
	var grid: Vector2 = to_grid(p.at)
	var front: Vector2 = Vector2(FactoryLayout.rotate(Vector2i(0, 1), e.rot))
	var off: float = float(m.size.y) + TRUCK_GAP + TRUCK_HALF_LEN
	return PackedVector2Array([grid + front * off, front])


## Fahrspur des Rampen-Lkw vor Rampe [param i]: Vector2(frei, Anfahrt). frei = 1, wenn der
## geparkte Lkw kein anderes Bauteil berührt (sonst 0: kein Lkw an dieser Rampe); Anfahrt =
## freie Strecke (m, höchstens [constant TRUCK_APPROACH_M]), über die er gerade heranfährt, ohne
## ein Bauteil zu durchfahren. Außerhalb des Geländes ist frei (der Zaun öffnet sich dort, siehe
## [method fence_openings]).
static func dock_lane(fd: DefsFactory.FactoryDef, layout: FactoryLayout, i: int) -> Vector2:
	var e: FactoryLayout.Entity = layout.entities[i]
	var bay: PackedVector2Array = dock_bay(fd.part(e.type), e)
	var rects: Array[Rect2] = _grid_rects(fd, layout, i)
	if _truck_hits(rects, bay[0], bay[1]):
		return Vector2.ZERO
	var free: float = 0.0
	while free < TRUCK_APPROACH_M:
		var nxt: float = minf(free + 1.0, TRUCK_APPROACH_M)
		if _truck_hits(rects, bay[0] + bay[1] * nxt, bay[1]):
			break
		free = nxt
	return Vector2(1.0, free)


## Grundflächen (Weltrechtecke) der Lkw-Spuren vor allen Rampen mit freiem Parkplatz, vom
## Heck bis zum Ende der Anfahrt: Dort hat der Zaun Tore ([method fence]).
static func fence_openings(fd: DefsFactory.FactoryDef, layout: FactoryLayout) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for i: int in layout.entities.size():
		var m: DefsFactory.PartDef = fd.part(layout.entities[i].type)
		if m == null or m.kind != DefsFactory.KIND_SINK:
			continue
		var lane: Vector2 = dock_lane(fd, layout, i)
		if lane.x < 0.5:
			continue
		var bay: PackedVector2Array = dock_bay(m, layout.entities[i])
		var a: Vector2 = bay[0] - bay[1] * TRUCK_HALF_LEN
		var b: Vector2 = bay[0] + bay[1] * (TRUCK_HALF_LEN + lane.y)
		var side: Vector2 = Vector2(absf(bay[1].y), absf(bay[1].x)) * TRUCK_HALF_WIDTH
		var wa: Vector2 = to_world(minf(a.x, b.x) - side.x, minf(a.y, b.y) - side.y)
		var wb: Vector2 = to_world(maxf(a.x, b.x) + side.x, maxf(a.y, b.y) + side.y)
		out.append(Rect2(wa, Vector2.ZERO).expand(wb))
	return out


## Rechtecke (Werksraster, m) aller Bauteile außer [param skip].
static func _grid_rects(
	fd: DefsFactory.FactoryDef, layout: FactoryLayout, skip: int
) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for j: int in layout.entities.size():
		var m: DefsFactory.PartDef = fd.part(layout.entities[j].type)
		if j == skip or m == null:
			continue
		var p: Pose = pose(m, layout.entities[j])
		var c: Vector2 = to_grid(p.at)
		var s: Vector2 = Vector2(FactoryLayout.rotated_size(m, layout.entities[j].rot))
		out.append(Rect2(c - s, s * 2.0))
	return out


## true, wenn der Lkw mit Mitte [param c] (Werksraster) längs [param dir] ein Rechteck berührt.
static func _truck_hits(rects: Array[Rect2], c: Vector2, dir: Vector2) -> bool:
	var half: Vector2 = (
		Vector2(absf(dir.x), absf(dir.y)) * TRUCK_HALF_LEN
		+ Vector2(absf(dir.y), absf(dir.x)) * TRUCK_HALF_WIDTH
	)
	var me: Rect2 = Rect2(c - half, half * 2.0).grow(-0.05)
	for r: Rect2 in rects:
		if me.intersects(r):
			return true
	return false


## Zaunfelder um das Gelände der Kantenlänge [param area]: je Feld (Welt-x, Welt-z, Drehung,
## Tor 1/0). Das Tor sitzt in der Mitte der Westseite (zum Basislager).
static func fence(area: int, openings: Array[Rect2] = []) -> Array[Vector4]:
	var out: Array[Vector4] = []
	if area <= 0:
		return out
	var r: Rect2 = site_rect(area)
	var n: int = maxi(roundi(r.size.x / FENCE_SEG_M), 1)
	var seg: float = r.size.x / float(n)
	var gate: int = n >> 1
	for k: int in n:
		var f: float = (float(k) + 0.5) * seg
		out.append(Vector4(r.position.x + f, r.position.y, 0.0, 0.0))
		out.append(Vector4(r.position.x + f, r.end.y, PI, 0.0))
		out.append(Vector4(r.end.x, r.position.y + f, -PI * 0.5, 0.0))
		out.append(Vector4(r.position.x, r.position.y + f, PI * 0.5, 1.0 if k == gate else 0.0))
	# Ladetore: Wo eine Lkw-Spur den Zaun kreuzt, steht statt des Felds ein Tor.
	for i: int in out.size():
		var p: Vector2 = Vector2(out[i].x, out[i].y)
		for o: Rect2 in openings:
			if o.grow(FENCE_SEG_M * 0.5).has_point(p):
				out[i].w = 1.0
				break
	return out


## Lage des Losgrößen-Schilds (Welt-x/z, Drehung): neben dem Tor, Blick nach Westen.
static func sign_pose(area: int) -> Vector3:
	var g: Vector2 = gate_point(area)
	return Vector3(g.x + 3.0, g.y - FENCE_SEG_M * 0.5 - 2.5, PI * 0.5)


## Wände ([WallBoxes], Welt-x/z) der Maschinen, Kraftwerke, Annahmen, Rampen, Tanklager und des
## Zauns (ohne Tor). Bänder, Weichen und Zusammenführungen sind niedrig und bleiben begehbar.
static func walls(
	fd: DefsFactory.FactoryDef, layout: FactoryLayout, area: int
) -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	for e: FactoryLayout.Entity in layout.entities:
		var m: DefsFactory.PartDef = fd.part(e.type)
		if m == null or (carries_lots(m) and m.kind != DefsFactory.KIND_SINK):
			continue
		var p: Pose = pose(m, e)
		WallBoxes.add(out, p.at.x, p.at.y, p.half.x * 0.95, p.half.y * 0.95, 0.0)
	for f: Vector4 in fence(area, fence_openings(fd, layout)):
		if f.w < 0.5:
			WallBoxes.add(out, f.x, f.y, FENCE_SEG_M * 0.5, 0.15, f.z)
	return out


## Engpass-Stellen: gestaute Bänder, deren Ausgang in ein anderes Bauteil als ein Band führt
## (dort steht der Stau an), und Maschinen mit „Ausgang voll“. Je Stelle die Weltlage des
## Schilds (x, z) und seine Drehung; höchstens [param cap] Stück.
static func bottlenecks(
	fd: DefsFactory.FactoryDef, layout: FactoryLayout, res: FactoryFlow.Result, cap: int
) -> Array[Vector3]:
	var out: Array[Vector3] = []
	if res == null or res.jam.size() != layout.entities.size():
		return out
	for i: int in layout.entities.size():
		if out.size() >= cap:
			break
		var e: FactoryLayout.Entity = layout.entities[i]
		var m: DefsFactory.PartDef = fd.part(e.type)
		if m == null:
			continue
		var p: Pose = pose(m, e)
		if m.is_machine() and res.status[i] == FactoryFlow.STATUS_OUTPUT_BLOCKED:
			var side: Vector2 = Vector2(FactoryLayout.rotate(Vector2i(-1, 0), e.rot))
			var g: Vector2 = to_grid(p.at) + side * (float(maxi(m.size.x, m.size.y)) + 0.8)
			out.append(Vector3(to_world(g.x, g.y).x, to_world(g.x, g.y).y, p.yaw))
			continue
		if m.kind != DefsFactory.KIND_BELT or res.jam[i] == 0:
			continue
		for port: FactoryLayout.Port in FactoryLayout.ports_of(m, e):
			if port.name != "out_main":
				continue
			var ahead: Vector2 = Vector2(port.pos.x, port.pos.y) + Vector2(port.normal) * 0.5
			var j: int = layout.index_at(fd, floori(ahead.x / CELL_M), floori(ahead.y / CELL_M))
			if j >= 0 and fd.part(layout.entities[j].type).kind != DefsFactory.KIND_BELT:
				var side: Vector2 = Vector2(FactoryLayout.rotate(Vector2i(1, 0), e.rot))
				var g: Vector2 = to_grid(p.at) + side * 1.6
				out.append(Vector3(to_world(g.x, g.y).x, to_world(g.x, g.y).y, p.yaw))
	return out


## Offene Bandenden (Paket Q, N9: „Förderband endet im Nichts“): je Band, vor dessen Ausgang
## kein Bauteil steht, der Punkt am Bandende (Welt-x, Welt-z) und der Kurs in Laufrichtung
## (wie rotation.y); dort steht ein Prellbock. Höchstens [param cap] Stück; mit [param mask]
## (je Bauteil, 0 = noch nicht sichtbar) nur sichtbare Bänder.
static func open_ends(
	fd: DefsFactory.FactoryDef,
	layout: FactoryLayout,
	cap: int,
	mask: PackedByteArray = PackedByteArray()
) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i: int in layout.entities.size():
		if out.size() >= cap:
			break
		if i < mask.size() and mask[i] == 0:
			continue
		var e: FactoryLayout.Entity = layout.entities[i]
		var m: DefsFactory.PartDef = fd.part(e.type)
		if m == null or m.kind != DefsFactory.KIND_BELT:
			continue
		for port: FactoryLayout.Port in FactoryLayout.ports_of(m, e):
			if port.name != "out_main":
				continue
			var n: Vector2 = Vector2(port.normal)
			var ahead: Vector2 = Vector2(port.pos.x, port.pos.y) + n * 0.5
			if layout.index_at(fd, floori(ahead.x / CELL_M), floori(ahead.y / CELL_M)) >= 0:
				continue
			var w: Vector2 = to_world(port.pos.x, port.pos.y)
			out.append(Vector3(w.x, w.y, atan2(-n.x, n.y)))
	return out


## Holzannahmen (Welt-x/z) als Ziele der Holz-Lkw der Crews ([method CrewPlan.truck_route]):
## je Annahme die Mitte des geparkten Lkw, das Heck [constant TRUCK_GAP] m hinter ihrer
## Rückseite (Playtest-Runde 2, A2: vorher stand die Lkw-Mitte 3 m dahinter, der Lkw ragte
## 4 m in die Annahme).
static func intake_points(fd: DefsFactory.FactoryDef, layout: FactoryLayout) -> PackedVector2Array:
	return _intake_offsets(fd, layout, TRUCK_GAP + TRUCK_HALF_LEN)


## Ausfahrt je Annahme (gleiche Reihenfolge wie [method intake_points]): eine Lkw-Länge weiter
## hinaus, damit der Lkw gerade aus der Annahme fährt, bevor er abbiegt.
static func intake_exits(fd: DefsFactory.FactoryDef, layout: FactoryLayout) -> PackedVector2Array:
	return _intake_offsets(fd, layout, TRUCK_GAP + TRUCK_HALF_LEN * 3.0 + 2.0)


static func _intake_offsets(
	fd: DefsFactory.FactoryDef, layout: FactoryLayout, off: float
) -> PackedVector2Array:
	var out: PackedVector2Array = []
	for e: FactoryLayout.Entity in layout.sorted_entities():
		var m: DefsFactory.PartDef = fd.part(e.type)
		if m == null or m.kind != DefsFactory.KIND_SOURCE:
			continue
		var back: Vector2 = Vector2(FactoryLayout.rotate(Vector2i(0, -1), e.rot))
		var g: Vector2 = to_grid(pose(m, e).at) + back * (float(m.size.y) + off)
		out.append(to_world(g.x, g.y))
	return out


## Tor (Welt-x/z, 6 m außen vor dem Zaun) des Geländes der Kantenlänge [param area]; dieselbe
## Feldteilung wie [method fence].
static func gate_point(area: int) -> Vector2:
	var r: Rect2 = site_rect(maxi(area, 1))
	var n: int = maxi(roundi(r.size.y / FENCE_SEG_M), 1)
	var seg: float = r.size.y / float(n)
	return Vector2(r.position.x - 6.0, r.position.y + (float(n >> 1) + 0.5) * seg)
