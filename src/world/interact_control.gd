class_name InteractControl
extends Node
## Interaktion per Blick und Taste in der Welt (Playtest-Runde 2, Paket A, Teil 3; Regeln in
## [Interaction]): Was im Fadenkreuz liegt (Baum, Umweltprüfer, Hand-Polter, Händlerstand,
## eigenes Fahrzeug, Werks-Maschine, Gebäude), ergibt einen Tasten-Hinweis neben dem Fadenkreuz
## ([member prompt]); die Taste E führt ihn aus: aus dem Polter nehmen (Halten = mehrere),
## verkaufen mit sichtbarer Übergabe ([SaleHandoverView]), auf die Pritsche umladen, einsteigen.
## Im Fahrzeug bleibt E „Aussteigen“.
##
## Dazu das Handholz der Welt (vorher in [GameWorld], Dateigrenze): Polter, Trage und Pritsche
## aus dem Spielstand, Automatik nach jeder Körpermeldung ([method HandLogCommands.auto_command];
## Aufheben im Vorbeigehen nur mit dem Skill `auto_pickup`) und die
## Taste G. Alle Änderungen laufen als Befehle über [method GameManager.submit].

## Kurze Meldung ohne Taste (Übersetzungs-Key), z. B. „Trage voll“.
signal notice(key: String)
## E am Ladentresen bzw. Mobilen Stand: das Shop-Fenster soll aufgehen (Hauptszene).
signal shop_requested

## Abstand der Blickprüfung (s).
const PROBE_INTERVAL: float = 0.05
## Pritsche des Pick-ups: so weit hinter der Fahrzeugmitte und so hoch (m).
const BED_BACK: float = 1.6
const BED_UP: float = 1.3
## Höhe (m) der Meldung „+n Stämme“ über dem Boden der Annahme.
const INTAKE_FED_LIFT: float = 4.0

var world: GameWorld = null
## Angeschauter Kandidat und Hinweis (Stand der letzten Prüfung).
var target: Interaction.Target = Interaction.Target.new()
var prompt: Interaction.Prompt = Interaction.Prompt.new()
var handover: SaleHandoverView = null
## Mini-Bau-Modus für Annahmestellen (Taste X, Paket B11).
var placer: IntakePlacer = null
## Stämme, die mit E aufgehoben wurden (Statistik, Tests).
var picked: int = 0

var _probe_acc: float = 0.0
var _holding: bool = false
## Störung, die beim Halten von E weiter behoben wird (−1 = Polter aufheben).
var _hold_incident: int = -1
## Teil, in das Halten von E weiter Stämme einlegt (−1 = keins).
var _hold_insert: int = -1
## Lager, aus dem Halten von E weiter Ware nimmt (−1 = keins), und die Ware.
var _hold_take: int = -1
var _hold_good: String = ""
var _hold_acc: float = 0.0
## Ort des letzten Ablegens mit der Taste G (INF = keiner): dort hebt die Automatik nichts auf.
var _drop_hold: Vector2 = Vector2.INF


func setup(p_world: GameWorld) -> void:
	name = "InteractControl"
	world = p_world
	handover = SaleHandoverView.new()
	world.add_child(handover)
	handover.setup(world.logs, world.rig.carry_view, world.rig)
	handover.paid.connect(_on_paid)
	placer = IntakePlacer.new()
	world.add_child(placer)
	placer.setup(world)


func _process(delta: float) -> void:
	_probe_acc += delta
	if _probe_acc >= PROBE_INTERVAL:
		_probe_acc = 0.0
		probe()
	_process_hold(delta)
	if GameManager.is_running() and (handover.active() or handover.incoming() > 0):
		_show_carry(GameManager.session)


# --- Blick ---------------------------------------------------------------------------------


## Kandidat und Hinweis neu bestimmen.
func probe() -> void:
	target = find_target()
	var p: Interaction.Prompt = Interaction.Prompt.new()
	if GameManager.is_running() and world.input_enabled and not GameManager.session.is_finished():
		var s: GameSession = GameManager.session
		var me: PlayerState = s.state.player(GameManager.local_player())
		var near: String = world.fleet.nearby_vehicle()
		p = Interaction.resolve(s.defs, s.eco, s.concession(), s.state, me, target, near)
	if not p.same_as(prompt):
		prompt = p


## Der nächste Kandidat auf dem Blickstrahl (zu Fuß; im Fahrzeug und im Freiflug keiner).
func find_target() -> Interaction.Target:
	var none: Interaction.Target = Interaction.Target.new()
	if (
		not GameManager.is_running()
		or not world.input_enabled
		or world.rig.in_vehicle()
		or world.rig.is_flying()
		or world.rig.motion.parachute
	):
		return none
	var r: Array[Vector3] = world.rig.ray(world.rig.aim_screen_position())
	var from: Vector3 = r[0]
	var dir: Vector3 = r[1].normalized()
	var cands: Array[Interaction.Target] = []
	var pick: ForestRenderer.Pick = world.renderer.pick(from, dir, world.reach())
	if pick.kind == ForestRenderer.PickKind.TREE:
		cands.append(Interaction.Target.of(Interaction.Kind.TREE, pick.distance))
	if world.inspector.visible:
		var t_ins: float = world.inspector.hit_distance(from, dir)
		if t_ins >= 0.0 and t_ins <= GameWorld.INSPECTOR_REACH:
			cands.append(Interaction.Target.of(Interaction.Kind.INSPECTOR, t_ins))
	_log_targets(from, dir, cands)
	_trader_target(from, dir, cands)
	var st: Interaction.Target = world.logs.trade.target_at(from, dir) if world.logs.trade else null
	if st != null and st.distance <= Interaction.REACH_INFO:
		cands.append(st)
	var it: Interaction.Target = world.logs.site.target_at(from, dir) if world.logs.site else null
	if it != null and it.distance <= Interaction.REACH_INFO:
		cands.append(it)
	var gt: Interaction.Target = world.gym.target_at(from, dir) if world.gym != null else null
	if gt != null:
		cands.append(gt)
	var veh: Array = world.fleet_view.pick_vehicle(from, dir, Interaction.REACH_VEHICLE)
	if not veh.is_empty():
		var tv: Interaction.Target = Interaction.Target.of(
			Interaction.Kind.VEHICLE, veh[1] as float
		)
		tv.id = str(veh[0])
		cands.append(tv)
	var bld: Array = world.fleet_view.pick_building(from, dir, Interaction.REACH_INFO)
	if not bld.is_empty():
		var tb: Interaction.Target = Interaction.Target.of(
			Interaction.Kind.BUILDING, bld[1] as float
		)
		tb.id = str(bld[0])
		tb.name_key = Interaction.building_key(tb.id)
		cands.append(tb)
	_works_target(from, dir, cands)
	_incident_target(from, dir, cands)
	return Interaction.nearest(cands)


## Bauteil des Werks (F3) auf dem Blickstrahl: Name, bei Lager/Station E zum Entnehmen.
func _works_target(from: Vector3, dir: Vector3, cands: Array[Interaction.Target]) -> void:
	var w: FactoryWorks = world.works_link.works()
	if w == null:
		return
	var org: Vector3 = Vector3(world.origin.x + from.x, from.y, world.origin.z + from.z)
	var hit: Dictionary = world.works_link.pick(org, dir, Interaction.REACH_INFO)
	var id: int = hit["id"]
	var part: FactoryMap.Part = w.map.part(id) if id >= 0 else null
	if part == null:
		return
	var t: Interaction.Target = Interaction.Target.of(
		Interaction.Kind.WORKS_PART, hit["t"] as float
	)
	t.id = str(id)
	t.name_key = BuildText.part_key(part.type)
	t.good = FactoryCarry.first_good(w, id)
	cands.append(t)


## Störung (Gegenwind) auf dem Blickstrahl: ID als Ziel, Lage für die Reichweite.
func _incident_target(from: Vector3, dir: Vector3, cands: Array[Interaction.Target]) -> void:
	if world.incident_view == null:
		return
	var hit: Array = world.incident_view.pick(from, dir, Interaction.REACH_INFO)
	if hit.is_empty():
		return
	var n: IncidentState.Incident = GameManager.session.state.incidents.get_incident(hit[0] as int)
	if n == null:
		return
	var t: Interaction.Target = Interaction.Target.of(
		Interaction.Kind.INCIDENT, hit[1] as float, n.at_m()
	)
	t.id = str(n.id)
	cands.append(t)


## Hand-Polter in Reichweite des Spielers, die der Strahl trifft (Ziel-ID = Polter-ID).
func _log_targets(from: Vector3, dir: Vector3, cands: Array[Interaction.Target]) -> void:
	var s: GameSession = GameManager.session
	if not s.defs.hand_logs.enabled:
		return
	var pw: PackedFloat64Array = world.player_world()
	var me: Vector2 = Vector2(pw[0], pw[1])
	var reach: float = Interaction.log_reach(s.defs)
	for e: Array in s.state.progress.piles.hand_piles:
		var p: Vector2 = LogCommands.pile_pos_of(e)
		if p.distance_to(me) > reach:
			continue
		var t: float = Interaction.ray_sphere(from, dir, _pile_local(p), Interaction.LOG_RADIUS)
		if t >= 0.0 and t <= Interaction.REACH_LOG:
			var tg: Interaction.Target = Interaction.Target.of(Interaction.Kind.LOG, t, p)
			tg.id = str(e[0])
			cands.append(tg)


## Sichtbare Mitte (lokal) des Polters am Weltort [param at] oder INF (Smoke-Test, Screenshots:
## Blick auf den Polter).
func log_point(at: Vector2) -> Vector3:
	for e: Array in GameManager.session.state.progress.piles.hand_piles:
		if LogCommands.pile_pos_of(e).distance_to(at) < 0.02:
			return _pile_local(at)
	return Vector3.INF


## Sichtbare Mitte des Polters am Weltort [param at] (lokal).
func _pile_local(at: Vector2) -> Vector3:
	var c: Vector3 = world.origin.to_local(at.x, 0.0, at.y)
	c.y = world.renderer.ground_y(c) + Interaction.LOG_LIFT
	return c


## Händlerstand: in der Abgabezone als Händler (E verkauft), weiter weg nur mit Namen.
func _trader_target(from: Vector3, dir: Vector3, cands: Array[Interaction.Target]) -> void:
	var t: float = world.logs.trader_hit(from, dir)
	if t < 0.0 or t > Interaction.REACH_INFO:
		return
	var pw: PackedFloat64Array = world.player_world()
	var h: DefsHandLogs.HandLogsDef = GameManager.session.defs.hand_logs
	if (
		Vector2(pw[0], pw[1]).distance_to(h.trader) <= h.trader_radius
		and t <= Interaction.REACH_TRADER
	):
		cands.append(Interaction.Target.of(Interaction.Kind.TRADER, t, h.trader))
		return
	var info: Interaction.Target = Interaction.Target.of(Interaction.Kind.BUILDING, t, h.trader)
	info.name_key = "TRADER_NAME"
	cands.append(info)


# --- Taste E ---------------------------------------------------------------------------------


## E gedrückt: im Fahrzeug aussteigen; zu Fuß die Aktion des Hinweises (Halten von E beim
## Aufheben nimmt weitere), ohne Hinweis das nächste Fahrzeug in Reichweite. true, wenn etwas
## passiert ist.
func press() -> bool:
	# Am Gym-Gerät beendet E die Einheit (M5.10 Teil B4).
	if world.gym != null and world.gym.using():
		world.gym.stop(true)
		return true
	var on_foot: bool = not world.rig.in_vehicle() and not world.rig.motion.parachute
	if not on_foot or not GameManager.is_running() or GameManager.session.is_finished():
		return world.fleet.interact()
	probe()
	var ok: bool = false
	match prompt.action:
		Interaction.Action.BOARD:
			var id: String = (
				target.id
				if target.kind == Interaction.Kind.VEHICLE
				else world.fleet.nearby_vehicle()
			)
			ok = world.fleet.board(id)
		Interaction.Action.PICKUP:
			_hold_incident = -1
			_hold_insert = -1
			_hold_take = -1
			ok = _pickup(Interaction.command(prompt, target))
			_holding = ok
			# Erster Wiederholschritt nach genau HOLD_DELAY_S, danach alle HOLD_PERIOD_S.
			_hold_acc = Interaction.HOLD_PERIOD_S - Interaction.HOLD_DELAY_S
		Interaction.Action.SELL, Interaction.Action.LOAD_TRUCK:
			world.report_body()
			ok = GameManager.submit(Interaction.command(prompt, target)).ok
			probe()
		Interaction.Action.WORKS_TAKE:
			ok = GameManager.submit(Interaction.command(prompt, target)).ok
			_hold_incident = -1
			_hold_insert = -1
			_hold_take = int(target.id)
			_hold_good = target.good
			_holding = ok
			_hold_acc = Interaction.HOLD_PERIOD_S - Interaction.HOLD_DELAY_S
			_show_carry(GameManager.session)
			probe()
		Interaction.Action.WORKS_INSERT:
			world.report_body()
			ok = GameManager.submit(Interaction.command(prompt, target)).ok
			_hold_incident = -1
			_hold_take = -1
			_hold_insert = int(target.id)
			_holding = ok and prompt.more > 0
			_hold_acc = Interaction.HOLD_PERIOD_S - Interaction.HOLD_DELAY_S
			probe()
		Interaction.Action.CLEAR:
			world.report_body()
			ok = GameManager.submit(Interaction.command(prompt, target)).ok
			_holding = ok and prompt.count > 1
			_hold_insert = -1
			_hold_take = -1
			_hold_incident = int(target.id)
			_hold_acc = Interaction.HOLD_PERIOD_S - Interaction.HOLD_DELAY_S
			probe()
		Interaction.Action.INTAKE_HAND_IN:
			world.report_body()
			ok = GameManager.submit(Interaction.command(prompt, target)).ok
			probe()
		Interaction.Action.GYM_USE:
			ok = world.gym.start(target.id)
			probe()
		Interaction.Action.SHOP_OPEN:
			shop_requested.emit()
			ok = true
		Interaction.Action.CARRY_FULL:
			notice.emit("INTERACT_HINT_FULL")
		_:
			ok = world.fleet.interact()
	return ok


## F gedrückt: die zweite Aktion des Hinweises (Lager: Waren der Trage einlegen bzw. an der
## Verkaufsstelle verkaufen). true, wenn etwas geschah.
func press_alt() -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished() or world.rig.in_vehicle():
		return false
	probe()
	var cmd: Dictionary = Interaction.alt_command(prompt, target)
	if cmd.is_empty():
		return false
	world.report_body()
	var ok: bool = GameManager.submit(cmd).ok
	_show_carry(GameManager.session)
	probe()
	return ok


## E losgelassen: Halten endet.
func release() -> void:
	_holding = false
	_hold_incident = -1
	_hold_insert = -1
	_hold_take = -1


## true, solange E gehalten wird und weiter aufhebt.
func is_holding() -> bool:
	return _holding


func _process_hold(delta: float) -> void:
	if not _holding:
		return
	if not world.input_enabled or not GameManager.is_running() or world.rig.in_vehicle():
		_holding = false
		return
	# Den Tastenzustand selbst abfragen: Das Loslassen-Ereignis kann ausbleiben (Fokus auf
	# einem Control, Fenster verliert den Fokus, ein anderer Knoten verbraucht es).
	if not InputMap.has_action("interact") or not Input.is_action_pressed("interact"):
		_holding = false
		return
	_hold_acc += delta
	while _hold_acc >= Interaction.HOLD_PERIOD_S and _holding:
		_hold_acc -= Interaction.HOLD_PERIOD_S
		_holding = hold_step()


## Ein Schritt beim Halten von E: den nächsten Stamm aus dem Polter am Spieler nehmen. false, wenn
## nichts mehr geht (Trage voll, nichts in Reichweite).
func hold_step() -> bool:
	var s: GameSession = GameManager.session
	world.report_body()
	if _hold_take >= 0:
		var took: bool = (
			GameManager
			. submit(GameCommand.factory_take(_hold_take, _hold_good, Interaction.WORKS_TAKE_QTY))
			. ok
		)
		_show_carry(s)
		return took
	if _hold_insert >= 0:
		return GameManager.submit(GameCommand.factory_insert(_hold_insert, 1)).ok
	if _hold_incident >= 0:
		var r: CommandResult = GameManager.submit(GameCommand.incident_clear(_hold_incident))
		return r.ok or r.reason == Incidents.R_WAIT
	var me: PlayerState = s.state.player(GameManager.local_player())
	return _pickup(Interaction.hold_command(s.defs, s.eco, s.state, me))


## Schickt einen Aufnahme-Befehl; der Stamm fliegt sichtbar vom Polter auf die Trage.
func _pickup(cmd: Dictionary) -> bool:
	if cmd.is_empty():
		return false
	world.report_body()
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.player(GameManager.local_player())
	var piles: LogPiles = s.state.progress.piles
	var id: int = GameCommand.arg_int(cmd, "pile", -1)
	var from: Vector2 = LogCommands.pile_pos(piles, id) if id >= 0 else Vector2.INF
	if not from.is_finite():
		var near: int = LogCommands.nearest_pile(
			piles, Vector2(me.x, me.z), Interaction.log_reach(s.defs)
		)
		from = LogCommands.pile_pos(piles, near)
	var at: Vector3 = _pile_local(from) if from.is_finite() else Vector3.INF
	var slot: int = me.logs.size()
	if not GameManager.submit(cmd).ok:
		return false
	picked += 1
	if at.is_finite():
		handover.fly_in(at, slot)
	_show_carry(s)
	probe()
	return true


# --- Handholz --------------------------------------------------------------------------------


## Stämme, Trage und Pritsche aus dem Spielstand; danach die Automatik (Aufladen im Pick-up,
## Aufheben im Vorbeigehen nur mit der Einstellung).
func sync_logs(session: GameSession) -> void:
	show_logs(session)
	var me: PlayerState = session.state.player(GameManager.local_player())
	if me == null:
		return
	var at: Vector2 = Vector2(me.x, me.z)
	if not HandLogCommands.drop_hold(session.defs, at, _drop_hold):
		_drop_hold = Vector2.INF
	if (
		world.auto_logs
		and world.input_enabled
		and not world.rig.is_flying()
		and not session.is_finished()
	):
		var skill: bool = (
			Character.base_mods(session.defs, session.state, me).f(DefsProgress.FX_AUTO_PICKUP)
			> 0.0
		)
		var cmd: Dictionary = HandLogCommands.auto_command(
			session.defs, session.eco, session.state, me, _drop_hold, skill
		)
		if not cmd.is_empty():
			GameManager.submit(cmd)


## Liegende Stämme und eigene Trage zeigen.
func show_logs(session: GameSession) -> void:
	var pw: PackedFloat64Array = world.player_world()
	world.logs.sync(session.state, world.renderer.conc, Vector2(pw[0], pw[1]))
	_show_carry(session)


## Trage bzw. Karren: Stämme im Spielstand, solange die Übergabe läuft plus die noch nicht
## abgehobenen, minus die noch fliegenden Aufnahmen.
func _show_carry(session: GameSession) -> void:
	var me: PlayerState = session.state.player(GameManager.local_player())
	if me == null:
		return
	var stage: int = session.eco.modifiers(session.state).carry_stage
	var n: int = maxi(me.logs.size() - handover.incoming(), 0) + handover.carry_left()
	handover.stage = stage
	var good: String = ""
	var keys: Array = me.goods.keys()
	keys.sort()
	if not keys.is_empty():
		good = keys[0] as String
	world.rig.carry_view.set_load(
		n, stage, not world.rig.in_vehicle(), FactoryCarry.count(me), good
	)


## Taste „Stämme“ (G): in einen Polter ablegen bzw. aus ihm nehmen. true, wenn etwas passiert ist.
func logs_key() -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished():
		return false
	world.report_body()
	var session: GameSession = GameManager.session
	var me: PlayerState = session.state.player(GameManager.local_player())
	var cmd: Dictionary = HandLogCommands.key_command(session.defs, session.eco, session.state, me)
	if cmd.is_empty() or not GameManager.submit(cmd).ok:
		return false
	if str(cmd.get("type", "")) == GameCommand.PILE_PUT:
		# Abgelegt: hier nicht gleich wieder automatisch aufheben (erst nach ein paar Schritten).
		_drop_hold = Vector2(me.x, me.z)
	return true


## Ereignis `hand_logs`: schwebende Anzeige, beim Verkauf die Übergabe (der Erlös erscheint, wenn
## die Münzen fliegen).
func on_hand_logs(e: Dictionary) -> void:
	if not GameManager.is_running():
		return
	var what: String = GameEvent.text(e, "what")
	if what == SessionFactory.INTAKE_FED:
		_intake_fed(e)
		return
	if what == SessionFactory.SALE_POINT:
		_sale_point(e)
		return
	if GameEvent.text(e, "player") != GameManager.local_player() and what != "service":
		return
	var rig: PlayerRig = world.rig
	var at: Vector3 = rig.motion.pos + Vector3.UP * 1.2 + rig.forward() * 1.5
	if what == "sell":
		var s: GameSession = GameManager.session
		var stage: int = s.eco.modifiers(s.state).carry_stage
		if int(GameEvent.number(e, "from_carry")) + int(GameEvent.number(e, "from_truck")) <= 0:
			# Nur Waren (Bretter) verkauft: keine Stämme zu übergeben, der Erlös erscheint gleich.
			world.emit_logs_feedback(
				"sell", int(GameEvent.number(e, "count")), GameEvent.number(e, "earned"), at
			)
			show_logs(s)
			return
		var h: SaleHandover = SaleHandover.of(
			int(GameEvent.number(e, "from_carry")),
			int(GameEvent.number(e, "from_truck")),
			GameEvent.number(e, "earned")
		)
		handover.start(h, stage, _bed_global())
		show_logs(s)
		# Trage-Anzeige im HUD gleich nachziehen (der Erlös erscheint erst mit den Münzen).
		world.emit_logs_feedback("handover", h.count(), 0.0, at)
		return
	world.emit_logs_feedback(
		what, int(GameEvent.number(e, "count")), GameEvent.number(e, "earned"), at
	)
	show_logs(GameManager.session)


## Meldung „+n Stämme“ über der Annahme, an die die Abholer geliefert haben.
func _intake_fed(e: Dictionary) -> void:
	var local: Variant = _part_label_pos(e)
	if local != null:
		var n: int = int(GameEvent.number(e, "count"))
		world.emit_logs_feedback(SessionFactory.INTAKE_FED, n, 0.0, local as Vector3)


## Meldung „+X für N Teile“ über der Verkaufsstelle (Playtest B5).
func _sale_point(e: Dictionary) -> void:
	var local: Variant = _part_label_pos(e)
	if local != null:
		world.emit_logs_feedback(
			SessionFactory.SALE_POINT,
			int(GameEvent.number(e, "count")),
			GameEvent.number(e, "earned"),
			local as Vector3
		)


## Lage (lokal) über dem Teil des Ereignisses [param e]; null ohne Teil.
func _part_label_pos(e: Dictionary) -> Variant:
	var w: FactoryWorks = GameManager.session.state.works
	var part: FactoryMap.Part = w.map.part(int(GameEvent.number(e, "part"))) if w != null else null
	var fd: DefsFactory3.Factory3Def = GameManager.session.defs.factory3
	var def: DefsFactory3.PartDef = fd.part(part.type) if part != null else null
	if def == null:
		return null
	var c: Vector2i = FactoryMap.center_m(def, part)
	var at: Vector2 = FactoryWorks.to_world(Vector2(float(c.x), float(c.y)))
	var local: Vector3 = world.origin.to_local(at.x, 0.0, at.y)
	# Plattform: die Meldung steht über der Ebene des Teils, nicht am Boden darunter.
	var storey_m: float = float(fd.level_height_cm(part.lvl)) / 100.0
	local.y = world.renderer.ground_y(local) + storey_m + INTAKE_FED_LIFT
	return local


func _on_paid(money: float, count: int, at: Vector3) -> void:
	world.emit_logs_feedback("sell", count, money, at)
	if GameManager.is_running():
		show_logs(GameManager.session)


## Globaler Punkt über der Pritsche des eigenen Pick-ups (ohne Pick-up: vor dem Spieler).
func _bed_global() -> Vector3:
	var h: DefsHandLogs.HandLogsDef = GameManager.session.defs.hand_logs
	var n: Node3D = world.fleet_view.node_of(h.truck_model) if h.truck_model != "" else null
	if n == null:
		return world.rig.motion.pos + Vector3.UP * BED_UP
	return (
		n.global_position + n.global_transform.basis.z.normalized() * BED_BACK + Vector3.UP * BED_UP
	)
