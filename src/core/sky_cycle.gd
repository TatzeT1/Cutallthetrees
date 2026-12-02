class_name SkyCycle
extends RefCounted
## Tageszeit und Wetter (M5.13 Punkt 4, `docs/HOLZWIRTSCHAFT.md` 17.5): reine Logik, im 10-Hz-Takt
## aus [SkyState] fortgeschrieben ([method tick], von [GameSession.advance] je Takt) und daraus
## zur Darstellung abgeleitet ([method look] → [SkyLook]). Keine Spielwirkung: das Werk arbeitet
## wetterunabhängig; Gewitter-Stromausfall und Waldbrand hängen sich in M6 nur an
## [member SkyState.strike_seq] und [method is_stormy].
##
## Tageszeit: `phase` 0..1 (0 = Mitternacht). Sonnenauf- und -untergang liegen bei
## [member DefsSky.SkyDef.sunrise] und [member DefsSky.SkyDef.sunset]; dazwischen läuft die Sonne
## auf einem Bogen (Mittagshöhe [member DefsSky.SkyDef.noon_elevation_deg], Richtung wie die
## Szenen-Sonne), nachts steht der Mond.
##
## Wetter: Episoden klar → Tropenregen → Gewitter aus einer Übergangstabelle (balance.json), mit
## weichen Übergängen; Morgennebel würfelt der Tageswechsel. Zufall nur aus [member SkyState.rng].

## Mittagsrichtung der Sonne zum Betrachter, waagerecht (wie die Szenen-Sonne in main.tscn).
const NOON_HORIZONTAL: Vector2 = Vector2(0.5047, 0.8733)
## Mondbahn: Höhe (Grad) am Rand und im Scheitel der Nacht.
const MOON_ELEV_MIN: float = 24.0
const MOON_ELEV_MAX: float = 52.0
## Nässe: Sekunden bis zur vollen Nässe bei stärkstem Regen.
const WET_RISE_S: float = 12.0
## Regen unter dieser Stärke macht nicht nass.
const WET_MIN_RAIN: float = 0.02
## Ein Blitz fällt erst, wenn das Gewitter so weit aufgezogen ist.
const STRIKE_MIN_STORM: float = 0.5

# --- Fortschreiben --------------------------------------------------------------------------


## Rückt den Zustand um [param ticks] Takte vor. Ein Aufruf mit n Takten ist gleich n Aufrufen mit
## einem Takt (Tests prüfen es).
static func tick(d: DefsSky.SkyDef, s: SkyState, ticks: int) -> void:
	for _i: int in maxi(ticks, 0):
		_tick_one(d, s)


static func _tick_one(d: DefsSky.SkyDef, s: SkyState) -> void:
	s.time_tick += 1
	if s.time_tick >= d.day_ticks():
		s.time_tick = 0
		s.day = mini(s.day + 1, SkyState.MAX_DAY)
		s.mist_today = s.rng.randf() < d.mist_chance
	if s.left_ticks < 0:
		_begin(d, s, SkyState.CLEAR, true)
	else:
		s.left_ticks -= 1
		if s.left_ticks <= 0:
			_begin(d, s, s.next_kind, false)
	s.strike_age = mini(s.strike_age + 1, SkyState.AGE_CAP)
	if s.kind == SkyState.STORM and s.strike_left > 0:
		s.strike_left -= 1
		if s.strike_left == 0:
			if _storm_level(d, s) >= STRIKE_MIN_STORM:
				_strike(d, s)
			else:
				s.strike_left = 1
	var lvl: float = rain_level(d, s)
	if lvl > WET_MIN_RAIN:
		s.wet = minf(s.wet + lvl * Simulation.TICK_DT / WET_RISE_S, 1.0)
	else:
		s.wet = maxf(s.wet - Simulation.TICK_DT / d.wet_dry_s, 0.0)


## Beginnt eine Episode der Art [param kind]; die Würfe folgen in fester Reihenfolge (Dauer,
## Stärke, nächste Art, Blitzabstand).
static func _begin(d: DefsSky.SkyDef, s: SkyState, kind: int, first: bool) -> void:
	if first:
		s.prev_kind = SkyState.CLEAR
		s.prev_pm = 0
	else:
		s.prev_kind = s.kind
		s.prev_pm = s.strength_pm if s.kind != SkyState.CLEAR else 0
	s.kind = kind
	var k: DefsSky.KindDef = d.kinds[DefsSky.KIND_IDS[kind]]
	s.total_ticks = maxi(roundi(s.rng.randf_range(k.min_s, k.max_s) * Simulation.TICK_HZ), 2)
	s.left_ticks = s.total_ticks
	s.strength_pm = roundi(s.rng.randf_range(k.strength_min, k.strength_max) * 1000.0)
	s.next_kind = _pick_next(d, s, kind)
	s.strike_left = _strike_gap(d, s) if kind == SkyState.STORM else -1


static func _pick_next(d: DefsSky.SkyDef, s: SkyState, from: int) -> int:
	var row: Dictionary = d.transitions.get(DefsSky.KIND_IDS[from], {})
	var total: float = 0.0
	for id: String in DefsSky.KIND_IDS:
		var wt: float = row.get(id, 0.0)
		total += maxf(wt, 0.0)
	var r: float = s.rng.randf() * total
	var best: int = from
	for i: int in DefsSky.KIND_IDS.size():
		var wi: float = row.get(DefsSky.KIND_IDS[i], 0.0)
		var w: float = maxf(wi, 0.0)
		if w <= 0.0:
			continue
		best = i
		if r < w:
			return i
		r -= w
	return best


static func _strike_gap(d: DefsSky.SkyDef, s: SkyState) -> int:
	return maxi(roundi(s.rng.randf_range(d.strike_min_s, d.strike_max_s) * Simulation.TICK_HZ), 1)


static func _strike(d: DefsSky.SkyDef, s: SkyState) -> void:
	s.strike_seq = mini(s.strike_seq + 1, SkyState.MAX_DAY)
	s.strike_age = 0
	s.strike_az = s.rng.randi_range(0, 359)
	s.strike_dist = roundi(s.rng.randf_range(d.dist_min_m, d.dist_max_m))
	s.strike_left = _strike_gap(d, s)


# --- Setzen (Debug-Menü, Screenshots, Tests) -------------------------------------------------


## Setzt die Tageszeit auf [param phase] (0..1; 0 = Mitternacht).
static func set_phase(d: DefsSky.SkyDef, s: SkyState, phase: float) -> void:
	var t: int = roundi(wrapf(phase, 0.0, 1.0) * float(d.day_ticks()))
	s.time_tick = clampi(t, 0, d.day_ticks() - 1)


## Erzwingt die Wetterart [param kind] (0..2) in voller Stärke; [param strength] 0..1 oder negativ
## für die Mitte des Bereichs der Art. Das Wetter ist sofort da (keine Überblendung) und dauert
## so lange wie eine lange Episode; danach geht es mit der Tabelle weiter.
static func force_weather(
	d: DefsSky.SkyDef, s: SkyState, kind: int, strength: float = -1.0
) -> void:
	var k: DefsSky.KindDef = d.kinds[DefsSky.KIND_IDS[clampi(kind, 0, 2)]]
	var fade: int = maxi(roundi(d.fade_s * Simulation.TICK_HZ), 1)
	s.kind = clampi(kind, 0, 2)
	var st: float = strength if strength >= 0.0 else (k.strength_min + k.strength_max) * 0.5
	s.strength_pm = 0 if s.kind == SkyState.CLEAR else clampi(roundi(st * 1000.0), 0, 1000)
	s.total_ticks = roundi(k.max_s * Simulation.TICK_HZ) + 4 * fade
	s.left_ticks = s.total_ticks - 2 * fade
	s.prev_kind = s.kind
	s.prev_pm = s.strength_pm
	s.next_kind = _pick_next(d, s, s.kind)
	s.strike_left = _strike_gap(d, s) if s.kind == SkyState.STORM else -1
	if s.kind != SkyState.CLEAR:
		s.wet = 1.0


## Morgennebel für den heutigen Tag an oder aus.
static func force_mist(s: SkyState, on: bool) -> void:
	s.mist_today = on


# --- Ableitung -----------------------------------------------------------------------------


static func _ease(x: float) -> float:
	var t: float = clampf(x, 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _fade_ticks(d: DefsSky.SkyDef, s: SkyState) -> float:
	return maxf(minf(d.fade_s * Simulation.TICK_HZ, float(s.total_ticks) * 0.5), 1.0)


## Niederschlagsstärke 0..1 mit Überblendung an Anfang und Ende der Episode.
static func rain_level(d: DefsSky.SkyDef, s: SkyState) -> float:
	if s.left_ticks < 0 or s.kind == SkyState.CLEAR:
		return 0.0
	var fade: float = _fade_ticks(d, s)
	var elapsed: float = float(s.total_ticks - s.left_ticks)
	var cur: float = float(s.strength_pm) * 0.001
	var lvl: float = lerpf(float(s.prev_pm) * 0.001, cur, _ease(elapsed / fade))
	if s.next_kind == SkyState.CLEAR:
		lvl *= _ease(float(s.left_ticks) / fade)
	return lvl


## Gewitter-Anteil 0..1 (nur während der Gewitter-Episode, an beiden Enden überblendet).
static func _storm_level(d: DefsSky.SkyDef, s: SkyState) -> float:
	if s.left_ticks < 0 or s.kind != SkyState.STORM:
		return 0.0
	var fade: float = _fade_ticks(d, s)
	return _ease(float(s.total_ticks - s.left_ticks) / fade) * _ease(float(s.left_ticks) / fade)


## true, solange ein Gewitter läuft (M6: Gewitter-Stromausfall fragt hier).
static func is_stormy(d: DefsSky.SkyDef, s: SkyState) -> bool:
	return _storm_level(d, s) >= STRIKE_MIN_STORM


## Morgennebel 0..1 um den Sonnenaufgang (nur an Tagen mit Nebel).
static func mist_level(d: DefsSky.SkyDef, s: SkyState, phase: float) -> float:
	if not s.mist_today:
		return 0.0
	var up: float = smoothstep(d.sunrise - 0.07, d.sunrise, phase)
	var down: float = smoothstep(d.sunrise + 0.06, d.sunrise + 0.19, phase)
	return up * (1.0 - down)


## Sonnenphase 0..1 (0,25 Aufgang, 0,5 Mittag, 0,75 Untergang, 0 Mitternacht) zur Tageszeit.
static func solar_phase(d: DefsSky.SkyDef, phase: float) -> float:
	if phase >= d.sunrise and phase <= d.sunset:
		return 0.25 + (phase - d.sunrise) / (d.sunset - d.sunrise) * 0.5
	var night: float = d.sunrise + 1.0 - d.sunset
	var into: float = phase - d.sunset if phase > d.sunset else phase + 1.0 - d.sunset
	return fposmod(0.75 + into / night * 0.5, 1.0)


## Tageszeit (0..1) zur Sonnenphase [param solar] (Gegenstück zu [method solar_phase]).
static func phase_at_solar(d: DefsSky.SkyDef, solar: float) -> float:
	var sp: float = fposmod(solar, 1.0)
	if sp >= 0.25 and sp <= 0.75:
		return d.sunrise + (sp - 0.25) / 0.5 * (d.sunset - d.sunrise)
	var night: float = d.sunrise + 1.0 - d.sunset
	var into: float = (sp - 0.75 if sp > 0.75 else sp + 0.25) / 0.5 * night
	return fposmod(d.sunset + into, 1.0)


## Darstellungswerte zum Zustand [param s]. [param always_day]: Tageszeit-Zyklus ausgeschaltet
## (Einstellung) – die Sonne steht dann mittags, Wetter bleibt.
static func look(d: DefsSky.SkyDef, s: SkyState, always_day: bool = false) -> SkyLook:
	var l: SkyLook = SkyLook.new()
	var day_ticks: float = float(d.day_ticks())
	l.phase = float(s.time_tick) / day_ticks
	var phase: float = 0.5 * (d.sunrise + d.sunset) if always_day else l.phase
	l.solar = solar_phase(d, phase)
	var arc: float = sin((l.solar - 0.25) * TAU)
	var elev: float = deg_to_rad(d.noon_elevation_deg) * arc
	var swing: float = (l.solar - 0.5) * TAU
	var h: Vector2 = NOON_HORIZONTAL.rotated(swing)
	l.sun_elev = elev
	l.sun_dir = Vector3(h.x * cos(elev), sin(elev), h.y * cos(elev)).normalized()
	var tw: float = sin(d.twilight * TAU)
	l.day = _ease((arc + tw * 0.6) / (tw * 1.6))
	l.twilight = clampf(1.0 - absf(arc - 0.02) / (tw * 1.1), 0.0, 1.0)
	l.twilight = l.twilight * l.twilight * (3.0 - 2.0 * l.twilight)
	var night_p: float = clampf(
		(l.solar - 0.75) / 0.5 if l.solar >= 0.75 else (l.solar + 0.25) / 0.5, 0.0, 1.0
	)
	var me: float = deg_to_rad(lerpf(MOON_ELEV_MIN, MOON_ELEV_MAX, sin(night_p * PI)))
	var mh: Vector2 = (-NOON_HORIZONTAL).rotated((night_p - 0.5) * PI)
	l.moon_dir = Vector3(mh.x * cos(me), sin(me), mh.y * cos(me)).normalized()
	l.rain = rain_level(d, s)
	l.storm = _storm_level(d, s)
	l.cloud = clampf(maxf(l.rain * 0.85, l.storm), 0.0, 1.0)
	l.mist = 0.0 if always_day else mist_level(d, s, l.phase)
	l.wet = s.wet
	l.strike_seq = s.strike_seq
	l.strike_age_s = float(s.strike_age) * Simulation.TICK_DT
	l.strike_az = deg_to_rad(float(s.strike_az))
	l.strike_dist = float(s.strike_dist)
	l.thunder_delay_s = l.strike_dist / d.speed_mps
	return l
