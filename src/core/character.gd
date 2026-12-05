class_name Character
extends RefCounted
## Charakter eines Spielers (M5.8 Teil B1, `docs/FORTSCHRITT.md` 3): Kraft, Ausdauer, Tempo mit
## XP-Kurve, Ausdauerpunkte (SP) je Takt, Erschöpfung (verlangsamt, sperrt nie), Buffs der
## Verbrauchsgüter, Gym und der Hieb-Multiplikator m der Eigenleistung. Reine Logik ohne Nodes,
## ganzzahlig im Takt (Milli-SP, Takte), damit Host und Spiegel denselben Digest rechnen.
##
## Formeln (Konstanten in balance.json `character`):
## - Stufe L aus XP: XP(L → L+1) = xp_base · xp_growth^L, Obergrenze level_cap + Leistungsgrenze.
## - SP-Max = (sp_base + sp_per_level · L_Ausdauer) · sp_max_mult; Regeneration = (regen_base +
##   regen_per_level · L_Ausdauer) · regen_mult, erst nach regen_delay_s ohne Anstrengung, im
##   Gehen walk_regen davon.
## - Schlagtakt = cadence_base · (1 + cadence_per_level · L_Tempo) · cadence_mult; erschöpft
##   (bei 0 SP bis exhausted.until · SP-Max) × exhausted.cadence, Gehen × exhausted.walk, kein
##   Sprint.
## - Hieb zu Fuß m = (1 + hit_per_level · L_Kraft) · hit_mult_foot · hit_mult; im Fahrzeug
##   m = vehicle_hit_mult · hit_mult (Kraft wirkt dort nicht, Hiebe kosten keine SP).

const MILLI: float = 1000.0
const TICKS_PER_S: int = 10
## Bewegung gilt so viele Takte nach der letzten gemeldeten Ortsänderung als „in Bewegung“.
const MOVE_TICKS: int = 3
## Kleinste Ortsänderung (m) einer Körpermeldung, die als Bewegung zählt; größte, die XP bringt.
const MOVE_MIN_M: float = 0.05
const MOVE_XP_MAX_M: float = 30.0
## Merkliste der Einnahmen (Nebenwirkungs-Fenster) höchstens so lang.
const MAX_CONSUMED: int = 32
const MAX_BUFFS: int = 16
## Ergebnis-Bits von [method tick] (für Ereignisse der Partie).
const EXHAUSTED_NOW: int = 1
const GYM_STOPPED: int = 2
## Gründe für Ablehnungen (Befehle `consume`, `gym`).
const NO_ITEM: String = "no_item"
const NOT_STANDING: String = "not_standing"
const NO_PASS: String = "no_gym_pass"
const DEVICE_BUSY: String = "device_busy"


## Aggregierte Charakter-Effekte (siehe [constant DefsProgress.ADDITIVE]).
class Mods:
	extends RefCounted
	var values: Dictionary[String, float] = {}
	## Handkarren im Konzernbesitz (Tragekosten des Karrens statt der Trage).
	var cart: bool = false

	## Faktor bzw. Summe des Effekt-Typs [param type].
	func f(type: String) -> float:
		return values.get(type, 0.0 if type in DefsProgress.ADDITIVE else 1.0)

	func add_effect(fx: Defs.EffectDef, stacks: int = 1) -> void:
		if not (fx.type in DefsProgress.CHAR_EFFECTS):
			return
		if fx.type in DefsProgress.ADDITIVE:
			values[fx.type] = f(fx.type) + fx.value * stacks
		else:
			values[fx.type] = f(fx.type) + (fx.value - 1.0) * stacks

	func copy() -> Mods:
		var m: Mods = Mods.new()
		m.values = values.duplicate()
		m.cart = cart
		return m


# --- Effekte ------------------------------------------------------------------------------


## Effekte ohne Buffs: Charakter-Effekte gekaufter Upgrades (Fertigkeiten, Fast-Track),
## Ausrüstung des Konzerns und die persönliche Ausrüstung von [param p] (null = keine).
static func base_mods(defs: Defs, state: GameState, p: PlayerState) -> Mods:
	var m: Mods = Mods.new()
	for u: Defs.UpgradeDef in defs.upgrades:
		if state.has_upgrade(u.id):
			for fx: Defs.EffectDef in u.effects:
				m.add_effect(fx)
	for id: String in state.progress.owned:
		_add_item(defs, m, id)
	if p != null:
		for id: String in p.gear:
			_add_item(defs, m, id)
	return m


static func _add_item(defs: Defs, m: Mods, id: String) -> void:
	var s: DefsProgress.ShopItemDef = defs.progress.shop_item(id)
	if s == null:
		return
	for fx: Defs.EffectDef in s.effects:
		m.add_effect(fx)
		if fx.type == Defs.EFFECT_CARRY_STAGE and fx.value >= 2.0:
			m.cart = true


## Alle Effekte für [param p] im Takt [param tick] (mit aktiven Buffs).
static func mods(defs: Defs, state: GameState, p: PlayerState, at: int = -1) -> Mods:
	var m: Mods = base_mods(defs, state, p)
	_add_buffs(defs, m, p, at if at >= 0 else state.sim_tick)
	return m


static func _add_buffs(defs: Defs, m: Mods, p: PlayerState, at: int) -> void:
	for b: Array in p.buffs:
		if _ti(b[1]) <= at and at < _ti(b[2]):
			var bd: DefsProgress.BuffDef = defs.progress.buff(b[0] as String)
			if bd != null:
				for fx: Defs.EffectDef in bd.effects:
					m.add_effect(fx, _ti(b[3]))


## Ganzzahl aus einem Listen-Eintrag (Buffs und Einnahmen speichern ganze Takte).
static func _ti(v: Variant) -> int:
	var i: int = v
	return i


## true, wenn Buff [param id] im Takt [param tick] wirkt.
static func has_buff(p: PlayerState, id: String, at: int) -> bool:
	for b: Array in p.buffs:
		if b[0] == id and _ti(b[1]) <= at and at < _ti(b[2]):
			return true
	return false


# --- Stufen -------------------------------------------------------------------------------


## XP, die bis zur Stufe [param level] insgesamt nötig sind.
static func xp_for_level(cd: DefsProgress.CharacterDef, lv: int) -> float:
	if lv <= 0:
		return 0.0
	if cd.xp_growth == 1.0:
		return cd.xp_base * lv
	return cd.xp_base * (pow(cd.xp_growth, lv) - 1.0) / (cd.xp_growth - 1.0)


## Stufe zu [param xp] (ohne Obergrenze).
static func level_of(cd: DefsProgress.CharacterDef, xp: float) -> int:
	if xp <= 0.0 or not is_finite(xp):
		return 0
	var est: int = 0
	if cd.xp_growth == 1.0:
		est = floori(xp / cd.xp_base)
	else:
		est = floori(log(xp * (cd.xp_growth - 1.0) / cd.xp_base + 1.0) / log(cd.xp_growth))
	est = clampi(est, 0, 1000)
	while est > 0 and xp_for_level(cd, est) > xp:
		est -= 1
	while est < 1000 and xp_for_level(cd, est + 1) <= xp:
		est += 1
	return est


## Stufen-Obergrenze (level_cap + Leistungsgrenze, höchstens cap_max).
static func cap(defs: Defs, m: Mods) -> int:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	return mini(cd.level_cap + int(m.f(DefsProgress.FX_LEVEL_CAP_ADD)), cd.cap_max)


## Stufe des Werts [param stat] ([constant DefsProgress.STAT_STR] …).
static func level(defs: Defs, p: PlayerState, stat: int, m: Mods) -> int:
	return mini(level_of(defs.progress.character, p.xp[stat]), cap(defs, m))


## Charakter-Stufe im HUD: ⌊(Kraft + Ausdauer + Tempo) / 3⌋.
static func overall(defs: Defs, p: PlayerState, m: Mods) -> int:
	var s: int = 0
	for i: int in DefsProgress.STAT_COUNT:
		s += level(defs, p, i, m)
	return floori(s / 3.0)


# --- Werte --------------------------------------------------------------------------------


static func sp_max(defs: Defs, p: PlayerState, m: Mods) -> float:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var l: int = level(defs, p, DefsProgress.STAT_STA, m)
	return maxf((cd.sp_base + cd.sp_per_level * l) * m.f(DefsProgress.FX_SP_MAX_MULT), 1.0)


static func sp_max_milli(defs: Defs, p: PlayerState, m: Mods) -> int:
	return int(roundf(sp_max(defs, p, m) * MILLI))


## Aktuelle SP in Milli-SP (gespeichertes −1 = voll; über dem Maximum gekappt).
static func sp_milli(defs: Defs, p: PlayerState, m: Mods) -> int:
	var top: int = sp_max_milli(defs, p, m)
	return top if p.sp < 0 else mini(p.sp, top)


## Aktuelle SP (Anzeige).
static func sp(defs: Defs, p: PlayerState, m: Mods) -> float:
	return sp_milli(defs, p, m) / MILLI


static func regen(defs: Defs, p: PlayerState, m: Mods) -> float:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var l: int = level(defs, p, DefsProgress.STAT_STA, m)
	return maxf((cd.regen_base + cd.regen_per_level * l) * m.f(DefsProgress.FX_REGEN_MULT), 0.0)


## Schlagtakt (Hiebe/s) zu Fuß; erschöpft langsamer.
static func cadence(defs: Defs, p: PlayerState, m: Mods) -> float:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var l: int = level(defs, p, DefsProgress.STAT_SPD, m)
	var c: float = cd.cadence_base * (1.0 + cd.cadence_per_level * l)
	c *= maxf(m.f(DefsProgress.FX_CADENCE_MULT), 0.1)
	return c * (cd.exhausted_cadence if p.exhausted else 1.0)


## Faktor auf Gehen und Sprint; erschöpft langsamer.
static func move_mult(defs: Defs, p: PlayerState, m: Mods) -> float:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var l: int = level(defs, p, DefsProgress.STAT_SPD, m)
	var v: float = (1.0 + cd.move_per_level * l) * maxf(m.f(DefsProgress.FX_MOVE_MULT), 0.1)
	return v * (cd.exhausted_walk if p.exhausted else 1.0)


## Sprintkosten in SP/s.
static func sprint_cost(defs: Defs, p: PlayerState, m: Mods) -> float:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var l: int = level(defs, p, DefsProgress.STAT_SPD, m)
	var f: float = maxf(1.0 - cd.sprint_cost_per_level * l, 0.1)
	return cd.sprint_sp_s * f * maxf(m.f(DefsProgress.FX_SPRINT_COST_MULT), 0.1)


## Sprinten erlaubt (nicht erschöpft, zu Fuß).
static func can_sprint(p: PlayerState) -> bool:
	return not p.exhausted and p.vehicle == ""


## Hieb-Multiplikator m (siehe Klassenbeschreibung).
static func hit_mult(defs: Defs, p: PlayerState, m: Mods) -> float:
	var all: float = maxf(m.f(DefsProgress.FX_HIT_MULT), 0.0)
	if p.vehicle != "":
		return maxf(m.f(DefsProgress.FX_VEHICLE_HIT_MULT), 0.0) * all
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var l: int = level(defs, p, DefsProgress.STAT_STR, m)
	return (1.0 + cd.hit_per_level * l) * maxf(m.f(DefsProgress.FX_HIT_MULT_FOOT), 0.0) * all


## Zusätzliche Stämme auf der Trage (Kraft je carry_bonus_per_str_levels Stufen, Tragetechnik).
static func carry_bonus(defs: Defs, p: PlayerState, m: Mods) -> int:
	var per: int = defs.progress.carry_bonus_per_str
	var b: int = floori(level(defs, p, DefsProgress.STAT_STR, m) / float(per)) if per > 0 else 0
	return b + int(m.f(DefsProgress.FX_CARRY_ADD))


## SP je Hieb zu Fuß mit Werkzeug [param tool] (im Fahrzeug 0).
static func hit_cost(p: PlayerState, tool: Defs.ToolDef, m: Mods) -> float:
	if p.vehicle != "" or tool == null:
		return 0.0
	return tool.sp_cost * maxf(m.f(DefsProgress.FX_SP_COST_MULT), 0.0)


## Fahrzeuge erlaubt (Flachmann-Nachwirkung sperrt) und ihr Tempo-Faktor (Restalkohol).
static func may_drive(m: Mods) -> bool:
	return m.f(DefsProgress.FX_NO_VEHICLE) <= 0.0


static func vehicle_speed_mult(m: Mods) -> float:
	return clampf(m.f(DefsProgress.FX_VEHICLE_SPEED_MULT), 0.05, 1.0)


## Schlag-Auslastung beim Dauerhalten (Simulator, Assert G6): g / (g + d), d = SP/s der Hiebe.
static func duty(regen_per_s: float, drain_per_s: float) -> float:
	if drain_per_s <= 0.0:
		return 1.0
	return regen_per_s / maxf(regen_per_s + drain_per_s, 1e-9)


# --- Anstrengung, XP ----------------------------------------------------------------------


## Zieht [param amount] SP ab (Anstrengung im Takt [param tick]); bei 0 erschöpft. Ausdauer-XP
## für die verbrauchten SP. Gibt die Ergebnis-Bits zurück ([constant EXHAUSTED_NOW]).
static func spend(defs: Defs, p: PlayerState, m: Mods, amount: float, at: int) -> int:
	if amount <= 0.0:
		return 0
	var cur: int = sp_milli(defs, p, m)
	var cost: int = maxi(int(roundf(amount * MILLI)), 1)
	var used: int = mini(cost, cur)
	p.sp = cur - used
	p.exert_tick = at
	var cd: DefsProgress.CharacterDef = defs.progress.character
	add_xp(defs, p, DefsProgress.STAT_STA, cd.xp_per_sp * used / MILLI, m)
	if p.sp <= 0 and not p.exhausted:
		p.exhausted = true
		return EXHAUSTED_NOW
	return 0


## SP gutschreiben (Zigarette, Flachmann, Bestechung), keine Anstrengung.
static func add_sp(defs: Defs, p: PlayerState, m: Mods, amount: float) -> void:
	var top: int = sp_max_milli(defs, p, m)
	p.sp = mini(sp_milli(defs, p, m) + int(roundf(amount * MILLI)), top)
	_release(defs, p, top)


## XP für [param stat] (mit Fitnessuhr; Gym zusätzlich Personal Trainer und Plateau).
static func add_xp(
	defs: Defs, p: PlayerState, stat: int, amount: float, m: Mods, gym: bool = false
) -> void:
	if amount <= 0.0 or stat < 0 or stat >= DefsProgress.STAT_COUNT:
		return
	var a: float = amount * maxf(m.f(DefsProgress.FX_XP_MULT), 0.0)
	if gym:
		var cd: DefsProgress.CharacterDef = defs.progress.character
		a *= maxf(m.f(DefsProgress.FX_GYM_XP_MULT), 0.0)
		if level_of(cd, p.xp[stat]) >= cd.gym_plateau_level:
			a *= cd.gym_plateau_mult
	p.xp[stat] += a


## Ein Hieb mit dem aktuellen Werkzeug: SP-Kosten zu Fuß und Kraft-XP. Gibt die Ergebnis-Bits
## zurück.
static func on_strike(defs: Defs, state: GameState, p: PlayerState, m: Mods) -> int:
	if p.vehicle != "" or defs.tools.is_empty():
		return 0
	var t: Defs.ToolDef = defs.tools[clampi(state.tool_level, 0, defs.tools.size() - 1)]
	var cd: DefsProgress.CharacterDef = defs.progress.character
	add_xp(defs, p, DefsProgress.STAT_STR, cd.xp_per_hit * t.xp, m)
	return spend(defs, p, m, hit_cost(p, t, m), state.sim_tick)


## Körpermeldung: Ortsänderung [param dist] (m) mit Sprint-Bit [param run]. Setzt die Bewegung
## und gibt Tempo-XP für gesprintete bzw. mit Last gegangene Meter.
static func on_move(defs: Defs, p: PlayerState, m: Mods, dist: float, run: bool, at: int) -> void:
	p.run = run and can_sprint(p)
	if dist < MOVE_MIN_M or p.vehicle != "":
		return
	p.move_tick = at
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var d: float = minf(dist, MOVE_XP_MAX_M)
	if p.run:
		add_xp(defs, p, DefsProgress.STAT_SPD, cd.xp_per_sprint_m * d, m)
	elif not p.logs.is_empty():
		add_xp(defs, p, DefsProgress.STAT_SPD, cd.xp_per_carry_m * d, m)


# --- Takt ---------------------------------------------------------------------------------


## Rückt den Charakter von Takt [param from_tick] um [param ticks] Takte vor: Gym, Sprint und
## Tragen kosten SP, sonst regeneriert er (nach der Verzögerung). Exakt für jede Teilung (n Takte
## auf einmal = n × 1 Takt). Gibt die Ergebnis-Bits zurück.
static func tick(
	defs: Defs, state: GameState, p: PlayerState, from_tick: int, ticks: int, base: Mods = null
) -> int:
	if not defs.progress.enabled or ticks <= 0:
		return 0
	var bm: Mods = base if base != null else base_mods(defs, state, p)
	var out: int = 0
	var t: int = from_tick
	var end: int = from_tick + ticks
	while t < end:
		var seg: int = end
		for b: Array in p.buffs:
			for edge: int in [_ti(b[1]), _ti(b[2])]:
				if edge > t and edge < seg:
					seg = edge
		var active: bool = t + 1 <= p.move_tick + MOVE_TICKS
		if active:
			seg = t + 1
		var m: Mods = bm.copy()
		_add_buffs(defs, m, p, t)
		if active:
			out |= _active_tick(defs, p, m, t + 1)
		else:
			_idle(defs, p, m, t, seg)
		t = seg
	_expire(p, end)
	return out


## Ein Takt mit Gym oder Bewegung (Takt [param t] ist der neue).
static func _active_tick(defs: Defs, p: PlayerState, m: Mods, t: int) -> int:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var dt: float = 1.0 / TICKS_PER_S
	var cost: float = 0.0
	var out: int = 0
	if p.vehicle == "":
		if p.run and can_sprint(p):
			cost += sprint_cost(defs, p, m) * dt
		if not p.logs.is_empty():
			var per: float = cd.cart_sp_s if m.cart else cd.carry_sp_s
			cost += per * p.logs.size() * maxf(m.f(DefsProgress.FX_CARRY_COST_MULT), 0.0) * dt
	if cost > 0.0:
		return out | spend(defs, p, m, cost, t)
	var walking: bool = t <= p.move_tick + MOVE_TICKS and p.vehicle == ""
	_regen(defs, p, m, t - 1, t, cd.walk_regen if walking else 1.0)
	return out


## Ruhige Takte (t0, t1]: nur Regeneration, geschlossen (gleiche ganzzahlige Schritte je Takt).
static func _idle(defs: Defs, p: PlayerState, m: Mods, t0: int, t1: int) -> void:
	_regen(defs, p, m, t0, t1, 1.0)


static func _regen(defs: Defs, p: PlayerState, m: Mods, t0: int, t1: int, factor: float) -> void:
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var delay: int = int(roundf(cd.regen_delay_s * TICKS_PER_S))
	var first: int = maxi(t0 + 1, p.exert_tick + delay + 1)
	var top: int = sp_max_milli(defs, p, m)
	var cur: int = sp_milli(defs, p, m)
	if first <= t1 and cur < top:
		var step: int = int(roundf(regen(defs, p, m) * factor * MILLI / TICKS_PER_S))
		cur = mini(cur + step * (t1 - first + 1), top)
	p.sp = -1 if cur >= top and p.sp < 0 else cur
	_release(defs, p, top)


## Erschöpfung endet, sobald exhausted.until · SP-Max erreicht ist.
static func _release(defs: Defs, p: PlayerState, top: int) -> void:
	if p.exhausted and p.sp >= int(roundf(top * defs.progress.character.exhausted_until)):
		p.exhausted = false


static func _expire(p: PlayerState, at: int) -> void:
	var keep: Array = []
	for b: Array in p.buffs:
		if _ti(b[2]) > at:
			keep.append(b)
	p.buffs = keep


# --- Verbrauchsgüter und Gym --------------------------------------------------------------


## Nimmt Verbrauchsgut [param id] aus dem Inventar ein (Befehl `consume`, Regeln 3.6). "" = ok.
static func consume(
	defs: Defs, state: GameState, p: PlayerState, id: String, standing: bool
) -> String:
	var c: DefsProgress.ConsumableDef = defs.progress.consumable(id)
	if c == null or not c.usable() or p.inv.get(id, 0) < 1:
		return NO_ITEM
	if c.stand_only and (not standing or p.vehicle != "" or p.gym != ""):
		return NOT_STANDING
	var now: int = state.sim_tick
	p.inv[id] = p.inv[id] - 1
	if p.inv[id] <= 0:
		p.inv.erase(id)
	for r: DefsProgress.BuffRef in c.buffs:
		var from: int = now + int(roundf(r.delay_s * TICKS_PER_S))
		add_buff(defs, p, r.buff, from, from + int(roundf(r.duration_s * TICKS_PER_S)))
	var keep: Array = []
	var window: int = 0
	for s: DefsProgress.StackRule in c.stack_rules:
		window = maxi(window, int(roundf(s.window_s * TICKS_PER_S)))
	for e: Array in p.consumed:
		if now - _ti(e[1]) < maxi(window, 1) * 2:
			keep.append(e)
	keep.append([id, now])
	while keep.size() > MAX_CONSUMED:
		keep.pop_front()
	p.consumed = keep
	for s: DefsProgress.StackRule in c.stack_rules:
		var n: int = 0
		for e: Array in p.consumed:
			if e[0] == id and now - _ti(e[1]) < int(roundf(s.window_s * TICKS_PER_S)):
				n += 1
		if n >= s.count:
			add_buff(defs, p, s.buff, now, now + int(roundf(s.duration_s * TICKS_PER_S)))
	if c.instant_sp > 0.0:
		add_sp(defs, p, mods(defs, state, p, now), c.instant_sp)
	return ""


## Buff [param id] von [param from] bis [param until] (Takte): ein laufender gleicher Buff wird
## verlängert und um einen Stapel erhöht (bis max_stacks).
static func add_buff(defs: Defs, p: PlayerState, id: String, from: int, until: int) -> void:
	var bd: DefsProgress.BuffDef = defs.progress.buff(id)
	if bd == null:
		return
	for b: Array in p.buffs:
		if b[0] == id and _ti(b[2]) > from:
			b[1] = mini(_ti(b[1]), from)
			b[2] = maxi(_ti(b[2]), until)
			b[3] = mini(_ti(b[3]) + 1, bd.max_stacks)
			return
	if p.buffs.size() >= MAX_BUFFS:
		p.buffs.pop_front()
	p.buffs.append([id, from, until, 1])


## Gerät [param device] benutzen bzw. verlassen (Befehl `gym`). "" = ok.
static func set_gym(
	defs: Defs, state: GameState, p: PlayerState, device: String, on: bool
) -> String:
	if not on:
		if p.gym == "":
			return CommandResult.NOT_POSSIBLE
		p.gym = ""
		return ""
	if defs.progress.gym_device(device) == null:
		return CommandResult.BAD_COMMAND
	if base_mods(defs, state, p).f(DefsProgress.FX_GYM_ACCESS) <= 0.0:
		return NO_PASS
	if p.vehicle != "":
		return CommandResult.NOT_POSSIBLE
	for other: PlayerState in state.players.values():
		if other != p and other.gym == device:
			return DEVICE_BUSY
	p.gym = device
	return ""


## Ergebnis einer Minigame-Runde am Gerät [param device] gutschreiben (Befehl `gym_result`): Wertung
## aus der Treffer-Liste [param grades], XP nach [method GymTraining.round_gain]. Nur am eigenen
## Gerät. Keine SP-Kosten, keine Abklingzeit. "" = ok; [param out] bekommt die Wertung.
static func gym_result(
	defs: Defs,
	state: GameState,
	p: PlayerState,
	device: String,
	grades: PackedInt32Array,
	out: Dictionary
) -> String:
	var g: DefsProgress.GymDef = defs.progress.gym_device(device)
	if g == null:
		return CommandResult.BAD_COMMAND
	if p.gym != device:
		return CommandResult.NOT_POSSIBLE
	var rate: float = GymTraining.rating_for(defs.progress.gym_game, g, grades)
	var gain: PackedFloat64Array = GymTraining.round_gain(defs, g, p, mods(defs, state, p), rate)
	for i: int in DefsProgress.STAT_COUNT:
		p.xp[i] += gain[i]
	out["rating"] = rate
	return ""
