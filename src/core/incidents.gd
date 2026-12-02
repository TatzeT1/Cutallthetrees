class_name Incidents
extends RefCounted
## Gegenwind (M6 Teil 2, `docs/FORTSCHRITT.md` 18.5, `docs/HOLZWIRTSCHAFT.md` 17.4): Störungen durch
## Natur, Tiere und Proteste im laufenden Werk. Reine Logik; Zustand in [IncidentState].
##
## Takt ([method step], einmal je 10-Hz-Takt aus [SessionFactory.tick], also unabhängig davon, wie
## die Aufrufe zerlegt werden): Verlust verbuchen, Brand ausbreiten, Dauer herunterzählen,
## Gewitter-Würfe je neuem Blitz, alle `draw_s` Sekunden je Art genau ein Wurf. Zufall nur aus
## [member IncidentState.rng]; die Auswahl des Ziels kostet immer denselben Zufall, egal ob Personal
## die Störung verhindert (Personal verändert nur, ob sie beginnt und wie lange sie dauert, nie die
## Würfelfolge). Nur live (nie offline), nur mit laufendem Werk, nie auf der Spiegel-Partie.
##
## Wirkung aufs Werk: Teile stehen still ([method halts] → [method FactorySim.apply_halts]),
## Lieferwagen einer Station warten ([member FactoryWorks.held]), Lager verlieren Teile (Affen),
## die Presse senkt den Preis ([method price_mult]); der Brand verbrennt Polter und Plantagen-Lose.
## Personal ([StaffEffects.incident_pm]) macht den Beginn seltener und verkürzt die Dauer.

const EV_START: String = "start"
const EV_END: String = "end"
const EV_CLEAR: String = "clear"
const EV_BURN: String = "burn"
## Gründe der Ablehnung von `incident_clear`.
const R_OFF: String = "incident_off"
const R_UNKNOWN: String = "incident_unknown"
const R_FAR: String = "incident_far"
const R_WAIT: String = "incident_wait"
const R_FIXED: String = "incident_fixed"
const R_NO_PLAYER: String = "incident_player"
## Teile, die ein umgestürzter Baum auf dem Zubringerband lahmlegen kann.
const BELT_FED: PackedStringArray = [
	DefsFactory3.KIND_MACHINE,
	DefsFactory3.KIND_PLANT,
	DefsFactory3.KIND_STORAGE,
	DefsFactory3.KIND_SPLITTER,
	DefsFactory3.KIND_OVERFLOW,
	DefsFactory3.KIND_SORTER,
	DefsFactory3.KIND_MERGER,
]
const SEC_TICKS: int = 10


## Ein Takt Gegenwind; gibt Ereignisse als [Typ, Nutzlast] zurück ([GameEvent.INCIDENT]).
static func step(defs: Defs, state: GameState) -> Array[Array]:
	var out: Array[Array] = []
	var w: FactoryWorks = state.works
	var cfg: DefsIncidents.IncidentsDef = defs.incidents
	if not cfg.enabled or w == null or w.is_empty():
		return out
	var st: IncidentState = state.incidents
	if st.timer < 0:
		st.timer = cfg.first_ticks()
		st.strike_seen = state.sky.strike_seq
	st.exposed += 1
	for n: IncidentState.Incident in st.list.duplicate():
		_age(defs, state, n, out)
	_strikes(defs, state, out)
	st.timer -= 1
	if st.timer <= 0:
		st.timer = cfg.draw_ticks()
		_draw(defs, state, out)
	_apply(state)
	return out


# --- Verlauf --------------------------------------------------------------------------------


static func _age(
	defs: Defs, state: GameState, n: IncidentState.Incident, out: Array[Array]
) -> void:
	var st: IncidentState = state.incidents
	var kd: DefsIncidents.KindDef = defs.incidents.kind(n.kind)
	if kd == null:
		st.list.erase(n)
		return
	st.lost_pt += (
		kd.share_pm if n.kind != "fire" else FactoryNodes.idiv(kd.share_pm * n.power, 1000)
	)
	if n.gap > 0:
		n.gap -= 1
	n.left -= 1
	if n.kind == "fire":
		_fire_tick(defs, state, n, kd, out)
	if n.left <= 0:
		_end(defs, state, n, "time", out)


## Brand: jede Sekunde Ausbreitung und Verbrennen im Radius; Regen löscht schneller.
static func _fire_tick(
	_defs: Defs,
	state: GameState,
	n: IncidentState.Incident,
	kd: DefsIncidents.KindDef,
	out: Array[Array]
) -> void:
	var sky: SkyState = state.sky
	if sky.kind != SkyState.CLEAR:
		n.left -= FactoryNodes.idiv(sky.strength_pm, 250)
	if n.left % SEC_TICKS != 0:
		return
	var grow: int = roundi((kd.max_r_m - kd.start_r_m) * 100.0 / maxf(kd.max_s, 1.0))
	n.r_cm = mini(n.r_cm + FactoryNodes.idiv(grow * n.power, 1000), roundi(kd.max_r_m * 100.0))
	var burnt: Vector2i = IncidentFire.burn(state, n)
	if burnt != Vector2i.ZERO:
		(
			out
			. append(
				[
					GameEvent.INCIDENT,
					{
						"what": EV_BURN,
						"kind": n.kind,
						"id": n.id,
						"x": n.x_cm,
						"z": n.z_cm,
						"piles": burnt.x,
						"trees": burnt.y,
					}
				]
			)
		)


static func _end(
	defs: Defs, state: GameState, n: IncidentState.Incident, by: String, out: Array[Array]
) -> void:
	var st: IncidentState = state.incidents
	var kd: DefsIncidents.KindDef = defs.incidents.kind(n.kind)
	st.list.erase(n)
	st.bump(st.expired if by == "time" else st.cleared, n.kind)
	var key: String = kd.end_key if kd != null else ""
	(
		out
		. append(
			[
				GameEvent.INCIDENT,
				{
					"what": EV_END if by == "time" else EV_CLEAR,
					"kind": n.kind,
					"id": n.id,
					"x": n.x_cm,
					"z": n.z_cm,
					"by": by,
					"key": key,
				}
			]
		)
	)


# --- Würfeln --------------------------------------------------------------------------------


static func _draw(defs: Defs, state: GameState, out: Array[Array]) -> void:
	var cfg: DefsIncidents.IncidentsDef = defs.incidents
	var st: IncidentState = state.incidents
	var scale_pm: int = cfg.scale_pm(state.works.map.count())
	for kd: DefsIncidents.KindDef in cfg.kinds:
		if DefsIncidents.STRIKE_KINDS.has(kd.id):
			continue
		var roll: float = st.rng.randf()
		var p: float = float(kd.chance_pm) * float(scale_pm) / 1.0e6
		if roll >= p:
			continue
		_try_spawn(defs, state, kd, roll, p, out)


static func _strikes(defs: Defs, state: GameState, out: Array[Array]) -> void:
	var st: IncidentState = state.incidents
	var seq: int = state.sky.strike_seq
	if seq == st.strike_seen:
		return
	st.strike_seen = seq
	for kd: DefsIncidents.KindDef in defs.incidents.kinds:
		if DefsIncidents.STRIKE_KINDS.has(kd.id):
			var roll: float = st.rng.randf()
			var p: float = float(kd.chance_pm) * 0.001
			if roll < p:
				_try_spawn(defs, state, kd, roll, p, out)


## Wählt das Ziel (immer derselbe Zufall) und legt die Störung an, wenn Personal sie nicht
## verhindert und noch Platz ist.
static func _try_spawn(
	defs: Defs,
	state: GameState,
	kd: DefsIncidents.KindDef,
	roll: float,
	p: float,
	out: Array[Array]
) -> void:
	var st: IncidentState = state.incidents
	var target: IncidentTarget = IncidentTarget.pick(defs, state, kd.id, st.rng)
	var qty: int = st.rng.randi_range(kd.qty_min, kd.qty_max)
	var span: int = st.rng.randi_range(kd.min_ticks(), kd.max_ticks())
	if target == null or st.list.size() >= defs.incidents.max_active:
		return
	var pm: int = StaffEffects.incident_pm(defs, state, kd.id, target.at)
	if roll >= p * float(pm) * 0.001:
		st.bump(st.prevented, kd.id)
		return
	var n: IncidentState.Incident = IncidentState.Incident.new()
	n.id = st.next_id
	st.next_id += 1
	n.kind = kd.id
	n.part = target.part
	n.q = target.q
	n.x_cm = roundi(target.at.x * 100.0)
	n.z_cm = roundi(target.at.y * 100.0)
	n.left = span
	n.hits = kd.hits
	if pm < 1000 and kd.staff_clear_s > 0.0:
		n.left = mini(n.left, roundi(kd.staff_clear_s * float(SEC_TICKS)))
		n.staffed = true
	if kd.id == "fire":
		n.power = 1000
		n.r_cm = roundi(kd.start_r_m * 100.0)
	if kd.id == "monkeys":
		n.taken = IncidentTarget.steal(state, n.part, qty)
		st.lost_pt += roundi(kd.instant_s * float(SEC_TICKS) * 1000.0) if n.taken > 0 else 0
	st.list.append(n)
	st.bump(st.started, kd.id)
	var keys: PackedStringArray = kd.ticker_keys
	(
		out
		. append(
			[
				GameEvent.INCIDENT,
				{
					"what": EV_START,
					"kind": n.kind,
					"id": n.id,
					"x": n.x_cm,
					"z": n.z_cm,
					"part": n.part,
					"staffed": n.staffed,
					"key": keys[n.id % keys.size()],
				}
			]
		)
	)


# --- Wirkung aufs Werk ----------------------------------------------------------------------


## Setzt die Halte-Maske der Item-Simulation und die wartenden Lieferwagen aus den offenen
## Störungen (jeden Takt, solange etwas offen ist; einmal nach dem Ende).
static func _apply(state: GameState) -> void:
	var w: FactoryWorks = state.works
	var st: IncidentState = state.incidents
	if st.list.is_empty() and not w.incident_active:
		return
	var ids: PackedInt32Array = []
	var nets: PackedInt32Array = []
	w.held.clear()
	for n: IncidentState.Incident in st.list:
		match n.kind:
			"tree_fall":
				ids.append(n.part)
			"protest":
				ids.append(n.part)
				w.held[n.part] = true
			"animals":
				w.held[n.part] = true
			"storm":
				nets.append(n.part)
	w.sim.apply_halts(ids, nets)
	w.incident_active = not st.list.is_empty()


## Faktor der Presse auf den Preis (1 ohne Presse).
static func price_mult(defs: Defs, state: GameState) -> float:
	var st: IncidentState = state.incidents
	if st.list.is_empty() or not defs.incidents.enabled:
		return 1.0
	var kd: DefsIncidents.KindDef = defs.incidents.kind("press")
	return kd.price_mult if kd != null and st.has_kind("press") else 1.0


# --- Beheben --------------------------------------------------------------------------------


## Befehl `incident_clear {id}`: ein Handgriff des Spielers [param p] an Störung [param id]; die
## Störung endet nach [member DefsIncidents.KindDef.hits] Handgriffen (Brand: jeder Handgriff
## verkleinert Radius und Leistung). Abstand höchstens `reach_m` zur Störung (Brand: zum Rand).
## "" bei Erfolg, sonst der Grund; [param data] bekommt `done` und `hits`.
static func clear(
	defs: Defs, state: GameState, p: PlayerState, id: int, data: Dictionary, out: Array[Array]
) -> String:
	var cfg: DefsIncidents.IncidentsDef = defs.incidents
	if not cfg.enabled:
		return R_OFF
	var n: IncidentState.Incident = state.incidents.get_incident(id)
	if n == null:
		return R_UNKNOWN
	var kd: DefsIncidents.KindDef = cfg.kind(n.kind)
	if kd == null or not kd.is_clearable():
		return R_FIXED
	var reach: float = cfg.reach_m + float(n.r_cm) * 0.01
	if Vector2(p.x, p.z).distance_to(n.at_m()) > reach:
		return R_FAR
	if n.gap > 0:
		return R_WAIT
	n.gap = cfg.gap_ticks()
	n.hits -= 1
	if n.kind == "fire" and n.hits > 0:
		n.r_cm = FactoryNodes.idiv(n.r_cm * n.hits, n.hits + 1)
		n.power = FactoryNodes.idiv(n.power * n.hits, n.hits + 1)
	data["hits"] = n.hits
	data["done"] = n.hits <= 0
	if n.hits <= 0:
		_end(defs, state, n, "player", out)
		_apply(state)
	return ""
