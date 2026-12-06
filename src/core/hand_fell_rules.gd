class_name HandFellRules
extends RefCounted
## Regeln des Hand-Fällens als Minigame (Entscheidung 2026-12-06): Streuung der Fallrichtung bei
## Pfusch, Richtungsbewertung (Annahme, Hängenbleiben, Fall auf den Spieler), Ertrag in
## Klick-Äquivalenten und Dauer je Werkzeug. Reine Logik; [HandFellCommand] führt sie im Befehl
## `fell` aus, [HandFellGame] liefert das Ergebnis des Spiels. Richtungen sind Winkel in der
## Welt-Ebene (rad): Vektor (cos, sin) auf (x, z).

const OUT_CLEAN: String = "clean"
const OUT_ROUGH: String = "rough"
const OUT_SNAP: String = "snap"
const OUTCOMES: PackedStringArray = [OUT_CLEAN, OUT_ROUGH, OUT_SNAP]
## Richtungs-Bewertung des Falls.
const TAG_FREE: String = "free"
const TAG_PICKUP: String = "pickup"
const TAG_HANG: String = "hang"
const TAG_NEAR: String = "near"
## Mindestdauer eines Spiels als Anteil der Durchschnittsdauer (schneller zählt anteilig weniger).
const MIN_SHARE: float = 0.4
## Näher als das (m) am Stamm zählt ein stehender Baum nicht als Hindernis.
const HANG_NEAR_M: float = 1.5
## Hindernis nur innerhalb dieses Anteils der Baumhöhe.
const HANG_REACH: float = 0.9
## Erwartete Wartezeit je Hieb (Anteil einer Überfahrt) und Zeit für den Fall (s) für
## [method expected_s].
const NOTCH_WAIT: float = 0.75
const FALL_S: float = 0.3


## Ergebnis von [method plan].
class Plan:
	extends RefCounted
	## Tatsächliche Fallrichtung (rad) nach Streuung und Bewertung.
	var dir: float = 0.0
	var outcome: String = OUT_CLEAN
	var tag: String = TAG_FREE
	## Faktor auf den Ertrag (Güte, Richtung, Bruch, Zeit) und Anzahl der Hiebe für Ausdauer/XP.
	var mult: float = 1.0
	var effort: int = 1
	## Zusätzliche Ausdauer-Kosten (Fall auf den Spieler).
	var sp_penalty: float = 0.0
	## Getroffener Baum bei [constant TAG_HANG] (Zelle), sonst (-1, -1).
	var hung_on: Vector2i = Vector2i(-1, -1)


## true, wenn das Hand-Fällen als Minigame in den Daten steht.
static func enabled(defs: Defs) -> bool:
	return defs.felling.hand.enabled and not defs.felling.hand.tools.is_empty()


## Eintrag des aktiven Werkzeugs (null ohne Daten).
static func tool_of(defs: Defs, state: GameState) -> DefsHandFell.ToolDef:
	if defs.tools.is_empty():
		return null
	var i: int = clampi(state.tool_level, 0, defs.tools.size() - 1)
	return defs.felling.hand.tool(defs.tools[i].id)


## Schnellfällen freigeschaltet (Shop `quick_saw`, Effekt `quick_fell`)?
static func quick_unlocked(defs: Defs, state: GameState, p: PlayerState) -> bool:
	return Character.base_mods(defs, state, p).f(DefsProgress.FX_QUICK_FELL) > 0.0


## Erwartete Dauer (s) eines durchschnittlichen Spiels mit Werkzeug [param td].
static func expected_s(g: DefsHandFell.HandFellDef, td: DefsHandFell.ToolDef) -> float:
	var notch: float = (
		td.notch_s if td.is_hold() else float(td.notch_hits) * td.marker_s * NOTCH_WAIT
	)
	return g.dir_s + notch + td.cut_s + FALL_S


## Dauer (s) des Schnellfällens je Baum.
static func quick_s(g: DefsHandFell.HandFellDef, td: DefsHandFell.ToolDef) -> float:
	return td.duration_s / maxf(g.quick_mult, 0.01)


## Klick-Äquivalente (Hiebe) eines durchschnittlichen Spiels.
static func base_hits(g: DefsHandFell.HandFellDef, td: DefsHandFell.ToolDef) -> int:
	return maxi(roundi(td.duration_s * g.click_hz), 1)


## Streuung der Fallrichtung (rad) bei Pfusch, deterministisch aus Zelle und Güte.
static func scatter(
	g: DefsHandFell.HandFellDef, outcome: String, quality: float, cell: Vector2i
) -> float:
	var h: int = (
		((cell.x * 73856093) ^ (cell.y * 19349663) ^ (int(quality * 1000.0) * 83492791))
		& 0x7fffffff
	)
	var u: float = float(h % 2001) / 1000.0 - 1.0
	var sign_u: float = 1.0 if u >= 0.0 else -1.0
	var mag: float = maxf(absf(u), 0.5)
	match outcome:
		OUT_SNAP:
			return deg_to_rad(g.snap_scatter_deg) * sign_u * mag
		OUT_ROUGH:
			var w: float = clampf(1.0 - quality / maxf(g.clean_quality, 1e-6), 0.0, 1.0)
			return deg_to_rad(g.scatter_deg) * sign_u * mag * w
	return 0.0


## Tatsächliche Fallrichtung zur gewählten [param intended] (rad).
static func actual_dir(
	g: DefsHandFell.HandFellDef, intended: float, outcome: String, quality: float, cell: Vector2i
) -> float:
	return wrapf(intended + scatter(g, outcome, quality, cell), -PI, PI)


## Richtung (rad) vom Baum [param t] zur nächsten Annahme (NAN ohne Annahme).
static func pickup_dir(defs: Defs, state: GameState, t: ForestCells.TreeInfo) -> float:
	var best: float = INF
	var out: float = NAN
	for id: int in WorldIntakes.ids(state):
		var at: Vector2 = WorldIntakes.position(defs, state, id)
		if at == Vector2.INF:
			continue
		var d: Vector2 = at - Vector2(t.wx, t.wz)
		if d.length() < best:
			best = d.length()
			out = d.angle()
	return out


## Bewertung der Richtung [param dir] (rad) für den Baum [param t]: [constant TAG_NEAR], wenn der
## Stamm auf den Spieler bei [param player] fällt, [constant TAG_HANG], wenn ein stehender Baum
## im Weg ist (Zelle in [param hung_on]), [constant TAG_PICKUP], wenn er zur Annahme fällt.
static func tag_of(
	defs: Defs,
	state: GameState,
	cells: ForestCells,
	standing: Callable,
	t: ForestCells.TreeInfo,
	dir: float,
	player: Vector2,
	hung_on: Array[Vector2i] = []
) -> String:
	var g: DefsHandFell.HandFellDef = defs.felling.hand
	var tree_pos: Vector2 = Vector2(t.wx, t.wz)
	var fall: Vector2 = Vector2.from_angle(dir)
	var to_player: Vector2 = player - tree_pos
	if (
		to_player.length() <= g.near_m
		and to_player.length_squared() > 1e-6
		and absf(fall.angle_to(to_player)) <= deg_to_rad(g.near_deg)
	):
		return TAG_NEAR
	var length: float = ForestCells.TREE_HEIGHT * t.height_scale() * HANG_REACH
	for o: ForestCells.TreeInfo in cells.trees_in_radius(t.wx, t.wz, length, standing):
		if o.key() == t.key():
			continue
		var v: Vector2 = Vector2(o.wx, o.wz) - tree_pos
		var along: float = v.dot(fall)
		if along < HANG_NEAR_M or along > length:
			continue
		if absf(v.cross(fall)) <= g.hang_width_m:
			hung_on.append(Vector2i(o.gx, o.gz))
			return TAG_HANG
	var pd: float = pickup_dir(defs, state, t)
	if not is_nan(pd) and absf(angle_difference(dir, pd)) <= deg_to_rad(g.pickup_deg):
		return TAG_PICKUP
	return TAG_FREE


## Plan des Fällens: Richtung, Bewertung, Ertragsfaktor. [param secs] = gemeldete Dauer des Spiels
## (zu kurze zählen anteilig), [param quick] = Schnellfällen (feste Güte, Richtung weg vom Spieler).
static func plan(
	defs: Defs,
	state: GameState,
	cells: ForestCells,
	standing: Callable,
	t: ForestCells.TreeInfo,
	player: Vector2,
	intended: float,
	outcome: String,
	quality: float,
	secs: float,
	quick: bool
) -> Plan:
	var g: DefsHandFell.HandFellDef = defs.felling.hand
	var td: DefsHandFell.ToolDef = tool_of(defs, state)
	var out: Plan = Plan.new()
	var q: float = clampf(quality, 0.0, 1.0)
	var oc: String = outcome if OUTCOMES.has(outcome) else OUT_ROUGH
	if quick:
		q = g.quick_quality
		oc = OUT_ROUGH if q < g.clean_quality else OUT_CLEAN
		intended = (Vector2(t.wx, t.wz) - player).angle()
	out.outcome = oc
	out.dir = actual_dir(g, intended, oc, q, Vector2i(t.gx, t.gz))
	var hung: Array[Vector2i] = []
	out.tag = tag_of(defs, state, cells, standing, t, out.dir, player, hung)
	if not hung.is_empty():
		out.hung_on = hung[0]
	var m: float = lerpf(g.yield_min, g.yield_max, q)
	if oc == OUT_SNAP:
		m *= g.snap_mult
	var effort: float = float(base_hits(g, td))
	match out.tag:
		TAG_PICKUP:
			m *= g.pickup_mult
		TAG_HANG:
			m *= g.hang_mult
			effort *= g.hang_effort
		TAG_NEAR:
			out.sp_penalty = g.near_sp
	var need: float = quick_s(g, td) if quick else td.duration_s
	var least: float = need * (0.9 if quick else MIN_SHARE)
	m *= clampf(secs / maxf(least, 0.1), 0.0, 1.0)
	out.mult = m
	out.effort = maxi(roundi(effort), 1)
	return out
