class_name BalanceHand
extends RefCounted
## Eigenleistung und Charakter im Balancing-Simulator (M5.8 Teil B1, `docs/FORTSCHRITT.md` 12.1):
## Treffer/s = Profil-Klicks (höchstens Schlagtakt) × Ausdauer-Duty × Anteil in Reichweite;
## XP aus Arbeit und Gym nach Profil-Plan, Boosts nach Profil-Regel. Rechnet mit demselben Core
## ([Character], [Economy]) wie das Spiel; die Ausdauer wird über die Duty g / (g + d) gemittelt
## (Assert G6), nicht Takt für Takt. Fahrzeug-Werkzeuge (ab Kauf, ohne SP) nimmt der Simulator,
## sobald sie mehr bringen als der Hieb zu Fuß.

## Tempo-XP je Sekunde Handarbeit (Laufwege zwischen Bäumen und zum Händler, Mittel).
const WALK_XP_S: float = 0.15
## Fahrzeug-Werkzeug: höchstens so viele Treffer je Sekunde.
const VEHICLE_HITS_MAX: float = 4.0
## Gym-Geräte in der Reihenfolge, in der ein Profil sie reihum benutzt.
const GYM_ROTATION: PackedStringArray = [
	"bench", "treadmill", "punching_bag", "pullup", "dumbbells", "chop_stump"
]

var defs: Defs
var eco: Economy
var state: GameState
var profile: BalanceRunner.Profile

## Bier und Zigarette wirken bis (Spielzeit s); Ausgaben für Verbrauchsgüter.
var beer_until: float = -1.0
var smoke_until: float = -1.0
var consumable_spend: float = 0.0
## Gym: läuft bis (s), nächste Einheit ab (s), Gerät, gesamte Zeit im Gym.
var gym_until: float = -1.0
var next_gym: float = 0.0
var gym_device: int = 0
var gym_s: float = 0.0
## Ausdauer-Kennzahlen (G6): zeitgewichtete Duty, Zeit mit Hieben zu Fuß, verbrauchte SP
## (für die Zahl der Erschöpfungen) und „erschöpfte“ Zeit.
var duty_weighted: float = 0.0
var hand_time: float = 0.0
var exhaustions_30min: float = 0.0
var exhausted_time: float = 0.0
## Zuletzt gerechnete Duty (CSV).
var last_duty: float = 1.0


## Ergebnis einer Bewertung der Handarbeit (ohne Zustandsänderung).
class Rate:
	extends RefCounted
	## Treffer je Sekunde, h und Hieb-Multiplikator m, zu Fuß (SP-Kosten > 0) oder im Fahrzeug.
	var hits: float = 0.0
	var h: float = 0.0
	var mult: float = 1.0
	var cost: float = 0.0
	var duty: float = 1.0
	var vehicle: String = ""


func _init(
	p_defs: Defs, p_eco: Economy, p_state: GameState, p_profile: BalanceRunner.Profile
) -> void:
	defs = p_defs
	eco = p_eco
	state = p_state
	profile = p_profile


## Charakter-Effekte mit den aktiven Boosts (Simulator-eigene Buff-Uhr statt Takt-Buffs).
func mods() -> Character.Mods:
	var m: Character.Mods = Character.base_mods(defs, state, state.host())
	var t: float = state.play_time_s
	for pair: Array in [["beer", beer_until], ["smoke", smoke_until]]:
		var until: float = pair[1]
		if until > t:
			var b: DefsProgress.BuffDef = defs.progress.buff(pair[0] as String)
			if b != null:
				for fx: Defs.EffectDef in b.effects:
					m.add_effect(fx)
	return m


## Handarbeit bei [param cps] Klicks/s: zu Fuß (Duty aus Ausdauer) oder mit dem besten eigenen
## Fahrzeug-Werkzeug, je nachdem, was mehr Statistik-Bäume je Sekunde bringt.
func rate(cps: float, m: Character.Mods = null) -> Rate:
	var cm: Character.Mods = m if m != null else mods()
	var p: PlayerState = state.host()
	var r: Rate = Rate.new()
	if cps <= 0.0:
		return r
	var tool: Defs.ToolDef = defs.tools[clampi(state.tool_level, 0, defs.tools.size() - 1)]
	var hits: float = minf(cps, Character.cadence(defs, p, cm))
	var cost: float = Character.hit_cost(p, tool, cm)
	var regen: float = Character.regen(defs, p, cm)
	if smoke_until > state.play_time_s:
		regen += defs.progress.consumable("cig").instant_sp / 90.0
	r.duty = Character.duty(regen, hits * cost)
	r.hits = hits * r.duty
	r.h = tool.trees_per_click
	r.mult = Character.hit_mult(defs, p, cm)
	r.cost = cost
	var foot: float = r.hits * r.h * r.mult
	for id: String in state.fleet_owned:
		var v: DefsVehicles.VehicleDef = defs.get_vehicle(id)
		if v == null or v.tool_trees <= 0.0:
			continue
		var vh: float = minf(cps, VEHICLE_HITS_MAX)
		p.vehicle = "sim"
		var vm: float = Character.hit_mult(defs, p, cm)
		p.vehicle = ""
		if vh * v.tool_trees * vm > foot:
			foot = vh * v.tool_trees * vm
			r.hits = vh
			r.h = v.tool_trees
			r.mult = vm
			r.cost = 0.0
			r.duty = 1.0
			r.vehicle = id
	return r


## XP und Kennzahlen für [param dt] Sekunden Handarbeit mit [param r] (nach dem Schritt).
func work(r: Rate, dt: float, m: Character.Mods) -> void:
	if r.hits <= 0.0 or dt <= 0.0:
		return
	var cd: DefsProgress.CharacterDef = defs.progress.character
	var p: PlayerState = state.host()
	var n: float = r.hits * dt
	if r.vehicle == "":
		var tool: Defs.ToolDef = defs.tools[clampi(state.tool_level, 0, defs.tools.size() - 1)]
		Character.add_xp(defs, p, DefsProgress.STAT_STR, n * cd.xp_per_hit * tool.xp, m)
		Character.add_xp(defs, p, DefsProgress.STAT_STA, n * r.cost * cd.xp_per_sp, m)
		Character.add_xp(defs, p, DefsProgress.STAT_SPD, WALK_XP_S * dt, m)
		duty_weighted += r.duty * dt
		hand_time += dt
		last_duty = r.duty
		exhausted_time += (1.0 - r.duty) * cd.exhausted_until * dt
		if state.play_time_s <= 1800.0:
			exhaustions_30min += n * r.cost / maxf(Character.sp_max(defs, p, m), 1.0)


## Mittlere Duty der Handarbeit zu Fuß (G6).
func mean_duty() -> float:
	return duty_weighted / hand_time if hand_time > 0.0 else 1.0


## Gym-Einheit fällig? Startet sie (mit Gym-Abo) und gibt true zurück, solange sie läuft.
func in_gym() -> bool:
	var t: float = state.play_time_s
	if t < gym_until:
		return true
	var every: float = profile.gym_every_early_s
	var length: float = profile.gym_len_early_s
	if t >= profile.gym_early_until_s:
		every = profile.gym_every_late_s
		length = profile.gym_len_late_s
	if every <= 0.0 or length <= 0.0 or t < next_gym:
		return false
	var m: Character.Mods = Character.base_mods(defs, state, state.host())
	if m.f(DefsProgress.FX_GYM_ACCESS) <= 0.0:
		return false
	gym_until = t + length
	next_gym = t + every
	return true


## Gym-XP für [param dt] Sekunden am aktuellen Gerät (reihum). Seit den Minigames (User-Wunsch
## 2026-12-05) kein Warte-Training und keine SP-Kosten mehr: festes Modell „mittlere Runde alle
## [method round_period] s“, XP nach [method GymTraining.round_gain] (Plateau, Fitnessuhr,
## Personal Trainer wie im Core, ohne Ausdauer-XP für die Geräte-Anstrengung), anteilig je
## [param dt].
func train(dt: float) -> void:
	var g: DefsProgress.GymDef = defs.progress.gym_device(
		GYM_ROTATION[gym_device % GYM_ROTATION.size()]
	)
	if g == null:
		return
	var p: PlayerState = state.host()
	var m: Character.Mods = mods()
	var gain: PackedFloat64Array = GymTraining.round_gain(
		defs, g, p, m, GymGameDef.MID_RATING, false
	)
	var share: float = dt / round_period(g, p, m)
	for i: int in DefsProgress.STAT_COUNT:
		p.xp[i] += gain[i] * share
	gym_s += dt
	if state.play_time_s + dt >= gym_until:
		gym_device += 1


## Sekunden je mittlerer Runde im Modell: Ein Satz-Äquivalent XP (`round_xp_s` × Faktor „mittel“)
## je (Satz-Länge ÷ frühere Duty). Das eicht die Rate auf das frühere Warte-Training, damit G1/G13/
## G17 und die Checkpoints gültig bleiben; echtes Spiel liefert mit etwa 25 s je Runde mehr, das
## Feintuning macht der User am Ende (Änderungslog 2026-12-05).
func round_period(g: DefsProgress.GymDef, p: PlayerState, m: Character.Mods) -> float:
	var gg: GymGameDef = defs.progress.gym_game
	var duty: float = Character.duty(Character.regen(defs, p, m), g.sp_s)
	return gg.round_xp_s * gg.factor_mid / maxf(duty, 0.05)


## Boosts nach Profil-Regel kaufen und einnehmen (Bier, wenn die Wirkung abgelaufen ist und es
## höchstens [member BalanceRunner.Profile.beer_share] des Kapitals kostet; Zigarette bei
## „aktiv“). Gibt die Ausgabe zurück.
func boosts() -> float:
	var t: float = state.play_time_s
	var spent: float = 0.0
	if profile.beer and beer_until <= t:
		spent += _take("beer", profile.beer_binge, 180.0)
		if spent > 0.0:
			beer_until = t + 180.0
	if profile.smokes and smoke_until <= t:
		var s: float = _take("cig", 1, 90.0)
		if s > 0.0:
			smoke_until = t + 90.0
			spent += s
	consumable_spend += spent
	return spent


func _take(id: String, count: int, _dur: float) -> float:
	var c: DefsProgress.ConsumableDef = defs.progress.consumable(id)
	if c == null:
		return 0.0
	var price: float = c.cost * Company.price_index(defs, state) * maxi(count, 1)
	if price > state.capital * profile.beer_share:
		return 0.0
	state.capital -= price
	return price
