class_name GymGameDef
extends RefCounted
## Konstanten der Gym-Minigames (User-Wunsch 2026-12-05, `balance.json` `gym_game`): Wertung ->
## XP-Faktor, Punkte je Treffer-Güte, Stempel-Grenzen und die Regeln der beiden Spiele (Timing-Klick
## „timing“, Ziele anklicken „targets“). Eigene Datei, weil `defs_progress.gd` an der Zeilengrenze
## liegt. Lesen und Prüfen laufen über [method parse] und [method validate] (aufgerufen von
## [DefsProgress]).

## Spiele, die ein Gerät (`gym[].game`) wählen kann.
const GAME_TIMING: String = "timing"
const GAME_TARGETS: String = "targets"
const GAMES: PackedStringArray = [GAME_TIMING, GAME_TARGETS]
## Zahl der Stempel-Stufen (Grenzen in [member tiers], also TIER_COUNT − 1 Zahlen).
const TIER_COUNT: int = 5
## Wertung, bei der der Faktor [member factor_mid] gilt.
const MID_RATING: float = 0.5

## Eine Runde gibt XP = Gerät-xp (je s) × [member round_xp_s] × Faktor aus der Wertung.
var round_xp_s: float = 30.0
## Faktor bei Wertung 0 (nie 0: schlechte Runde gibt wenig), bei [constant MID_RATING] und bei 1.
var factor_min: float = 0.4
var factor_mid: float = 1.0
var factor_max: float = 2.0
## Punkte je Treffer-Güte (Fehlschlag darf negativ sein).
var pts_perfect: float = 1.0
var pts_hit: float = 0.7
var pts_miss: float = -0.1
## Wertungs-Grenzen der Stempel (aufsteigend, TIER_COUNT − 1 Zahlen).
var tiers: PackedFloat64Array = [0.2, 0.4, 0.6, 0.8]
## Timing-Klick (Hantelbank): Dauer (s), Wiederholungen, Zeigertempo (Leistenlängen/s) und
## Faktor je Treffer, Zonenbreite (Anteil der Leiste) und Faktor je Treffer, Mindestbreite, Anteil
## der Zone (um die Mitte), der „Perfekt“ ist.
var t_duration_s: float = 15.0
var t_reps: int = 10
var t_speed: float = 0.55
var t_speed_gain: float = 1.08
var t_zone: float = 0.24
var t_zone_shrink: float = 0.92
var t_zone_min: float = 0.08
var t_perfect_frac: float = 0.25
## Ziele anklicken (Hackstumpf): Dauer (s), Abstand der Markierungen am Anfang und am Ende der
## Runde (s), Lebensdauer (s), gleichzeitig höchstens, Trefferradius (Anteil des Feld-Radius),
## Anteil der Lebensdauer, in dem ein Treffer „Perfekt“ ist.
var g_duration_s: float = 15.0
var g_spawn_s: float = 0.8
var g_spawn_end_s: float = 0.5
var g_life_s: float = 1.3
var g_max_alive: int = 3
var g_radius: float = 0.17
var g_perfect_frac: float = 0.4


static func parse(d: Defs, data: Dictionary) -> GymGameDef:
	var c: GymGameDef = GymGameDef.new()
	if not data.has("gym_game"):
		return c
	var e: Dictionary = d._req_dict(data, "gym_game", "")
	var p: String = "gym_game"
	d._check_keys(e, ["round_xp_s", "factor", "points", "tiers", "timing", "targets"], p)
	c.round_xp_s = d._opt_num(e, "round_xp_s", p, c.round_xp_s)
	if e.has("factor"):
		var f: Dictionary = d._req_dict(e, "factor", p)
		d._check_keys(f, ["min", "mid", "max"], p + ".factor")
		c.factor_min = d._opt_num(f, "min", p + ".factor", c.factor_min)
		c.factor_mid = d._opt_num(f, "mid", p + ".factor", c.factor_mid)
		c.factor_max = d._opt_num(f, "max", p + ".factor", c.factor_max)
	if e.has("points"):
		var q: Dictionary = d._req_dict(e, "points", p)
		d._check_keys(q, ["perfect", "hit", "miss"], p + ".points")
		c.pts_perfect = d._opt_num(q, "perfect", p + ".points", c.pts_perfect)
		c.pts_hit = d._opt_num(q, "hit", p + ".points", c.pts_hit)
		c.pts_miss = d._opt_num(q, "miss", p + ".points", c.pts_miss)
	if e.has("tiers"):
		c.tiers = DefsProgress._numbers(d, e, "tiers", p, TIER_COUNT - 1)
	if e.has("timing"):
		_parse_timing(d, c, d._req_dict(e, "timing", p))
	if e.has("targets"):
		_parse_targets(d, c, d._req_dict(e, "targets", p))
	return c


static func _parse_timing(d: Defs, c: GymGameDef, t: Dictionary) -> void:
	var p: String = "gym_game.timing"
	var keys: PackedStringArray = [
		"duration_s",
		"reps",
		"speed",
		"speed_gain",
		"zone",
		"zone_shrink",
		"zone_min",
		"perfect_frac",
	]
	d._check_keys(t, keys, p)
	c.t_duration_s = d._opt_num(t, "duration_s", p, c.t_duration_s)
	c.t_reps = d._opt_int(t, "reps", p, c.t_reps)
	c.t_speed = d._opt_num(t, "speed", p, c.t_speed)
	c.t_speed_gain = d._opt_num(t, "speed_gain", p, c.t_speed_gain)
	c.t_zone = d._opt_num(t, "zone", p, c.t_zone)
	c.t_zone_shrink = d._opt_num(t, "zone_shrink", p, c.t_zone_shrink)
	c.t_zone_min = d._opt_num(t, "zone_min", p, c.t_zone_min)
	c.t_perfect_frac = d._opt_num(t, "perfect_frac", p, c.t_perfect_frac)


static func _parse_targets(d: Defs, c: GymGameDef, g: Dictionary) -> void:
	var p: String = "gym_game.targets"
	var keys: PackedStringArray = [
		"duration_s",
		"spawn_s",
		"spawn_end_s",
		"life_s",
		"max_alive",
		"radius",
		"perfect_frac",
	]
	d._check_keys(g, keys, p)
	c.g_duration_s = d._opt_num(g, "duration_s", p, c.g_duration_s)
	c.g_spawn_s = d._opt_num(g, "spawn_s", p, c.g_spawn_s)
	c.g_spawn_end_s = d._opt_num(g, "spawn_end_s", p, c.g_spawn_end_s)
	c.g_life_s = d._opt_num(g, "life_s", p, c.g_life_s)
	c.g_max_alive = d._opt_int(g, "max_alive", p, c.g_max_alive)
	c.g_radius = d._opt_num(g, "radius", p, c.g_radius)
	c.g_perfect_frac = d._opt_num(g, "perfect_frac", p, c.g_perfect_frac)


static func validate(d: Defs, pd: DefsProgress.ProgressDef) -> void:
	var c: GymGameDef = pd.gym_game
	var p: String = "gym_game"
	for i: int in pd.gym.size():
		if not GAMES.has(pd.gym[i].game):
			d._err("gym[%d].game" % i, "unbekanntes Spiel '%s'" % pd.gym[i].game)
	d._positive(c.round_xp_s, p + ".round_xp_s")
	# Schlechte Runde gibt wenig, nie null; mittlere zwischen den Enden; perfekt ≈ doppelt mittel.
	d._positive(c.factor_min, p + ".factor.min")
	d._at_least(c.factor_mid, c.factor_min, p + ".factor.mid")
	d._at_least(c.factor_max, c.factor_mid, p + ".factor.max")
	d._positive(c.pts_hit, p + ".points.hit")
	d._at_least(c.pts_perfect, c.pts_hit, p + ".points.perfect")
	d._in_range(c.pts_miss, -1.0, 0.0, p + ".points.miss")
	for i: int in c.tiers.size():
		d._in_range(c.tiers[i], 0.0, 1.0, p + ".tiers")
		if i > 0:
			d._at_least(c.tiers[i], c.tiers[i - 1], p + ".tiers (aufsteigend)")
	d._positive(c.t_duration_s, p + ".timing.duration_s")
	d._at_least(float(c.t_reps), 1.0, p + ".timing.reps")
	d._positive(c.t_speed, p + ".timing.speed")
	d._at_least(c.t_speed_gain, 1.0, p + ".timing.speed_gain")
	d._in_range(c.t_zone, 0.02, 0.8, p + ".timing.zone")
	d._in_range(c.t_zone_shrink, 0.5, 1.0, p + ".timing.zone_shrink")
	d._in_range(c.t_zone_min, 0.01, c.t_zone, p + ".timing.zone_min")
	d._in_range(c.t_perfect_frac, 0.05, 1.0, p + ".timing.perfect_frac")
	d._positive(c.g_duration_s, p + ".targets.duration_s")
	d._positive(c.g_spawn_s, p + ".targets.spawn_s")
	d._in_range(c.g_spawn_end_s, 0.05, c.g_spawn_s, p + ".targets.spawn_end_s")
	d._positive(c.g_life_s, p + ".targets.life_s")
	d._in_range(float(c.g_max_alive), 1.0, 8.0, p + ".targets.max_alive")
	d._in_range(c.g_radius, 0.05, 0.4, p + ".targets.radius")
	d._in_range(c.g_perfect_frac, 0.05, 1.0, p + ".targets.perfect_frac")
