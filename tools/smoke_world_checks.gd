class_name SmokeWorldChecks
extends RefCounted
## Teil des Smoke-Tests (tools/smoke_test.gd), ausgelagert in der M5.5-Fix-Runde: Gelände und
## Widerstände in der laufenden Hauptszene. Meldet über die Prüf-Funktionen des Smoke-Tests.

var _node: Node
var _check: Callable
var _ok: Callable


func _init(node: Node, check: Callable, ok: Callable) -> void:
	_node = node
	_check = check
	_ok = ok


## Gelände (M5.5 Teil 2): am Hang stehen die Füße auf dem Boden, im Flussarm nahe dem Start
## schwimmt man (Augen knapp über dem Wasser), Laufen folgt dem Gelände.
func check_terrain(world: GameWorld) -> void:
	var t: Terrain = world.renderer.terrain
	var rig: PlayerRig = world.rig
	var wet: Vector2 = Vector2.INF
	var hill: Vector2 = Vector2.INF
	for i: int in 720:
		var a: float = TAU * i / 720.0
		var p: Vector2 = Vector2(cos(a), sin(a)) * 600.0
		if wet == Vector2.INF and t.water_depth(p.x, p.y) > PlayerMotion.SWIM_DEPTH + 0.3:
			wet = p
		if hill == Vector2.INF and t.slope_deg(p.x, p.y) > 4.0 and t.water_depth(p.x, p.y) == 0.0:
			hill = p
	if _check.call(hill != Vector2.INF, "Hang nahe dem Start gefunden") as bool:
		world.teleport(hill.x, hill.y, 0.3)
		await _node.get_tree().process_frame
		var h: float = t.height(hill.x, hill.y)
		_check.call(absf(rig.motion.pos.y - h) < 0.05, "Füße auf dem Hang (%.1f m)" % h)
		_check.call(
			absf(rig.current_eye_height() - ViewEnvelope.EYE_HEIGHT) < 0.05, "Augenhöhe am Hang"
		)
		Input.action_press("move_forward")
		for _i: int in 20:
			await _node.get_tree().process_frame
		Input.action_release("move_forward")
		var fx: float = world.origin.world_x(rig.motion.pos)
		var fz: float = world.origin.world_z(rig.motion.pos)
		_check.call(
			(
				(
					absf(rig.motion.pos.y - rig.motion.floor_at(rig.motion.pos.x, rig.motion.pos.z))
					< 0.1
				)
				or not rig.motion.on_ground
			),
			"Laufen folgt dem Gelände"
		)
		_check.call(Vector2(fx - hill.x, fz - hill.y).length() > 0.3, "am Hang gelaufen")
	if _check.call(wet != Vector2.INF, "Flussarm nahe dem Start gefunden") as bool:
		world.teleport(wet.x, wet.y, 0.0)
		rig.move(PlayerMotion.Intent.new(), 1.0 / 60.0)
		await _node.get_tree().process_frame
		_check.call(rig.motion.swimming, "im Flussarm: schwimmen")
		var eye_y: float = rig.motion.pos.y + ViewEnvelope.EYE_HEIGHT
		_check.call(absf(eye_y - Terrain.WATER_LEVEL) < 0.5, "Augen knapp über dem Wasser")
	_ok.call("Gelände: Hang, Flussarm, Schwimmen")


## Widerstände in der laufenden Hauptszene: Beginn über den Zufalls-Timer (Karte und
## Ticker-Meldung), Beilegen per Button (Ticker-Meldung zum Ende), Art mit Ablaufzeit.
func resistance(main: Node) -> void:
	GameManager.start_new(false)
	# Startmeldung des Zahnstochers (M5.6b) abräumen, damit der Widerstand vorne steht.
	while GameManager.session.ticker.pending() > 0:
		GameManager.session.ticker.next_key(0)
	var st: GameState = GameManager.session.state
	var panel: EventPanel = main.find_child("EventPanel", true, false) as EventPanel
	var bar: TickerBubble = main.find_child("NewsTicker", true, false) as TickerBubble
	var started: Array[String] = []
	var ended: Array[String] = []
	var on_change: Callable = func(s_id: String, e_id: String) -> void:
		if s_id != "":
			started.append(s_id)
		if e_id != "":
			ended.append(e_id)
	GameManager.resistance_changed.connect(on_change)
	st.bought["p3"] = 1
	st.resistance_next_s = 0.3
	var waited: int = 0
	while st.resistance_kind == "" and waited < 300:
		await _node.get_tree().process_frame
		waited += 1
	await _node.get_tree().process_frame
	var kind: Defs.ResistanceKindDef = GameManager.defs.get_resistance_kind(st.resistance_kind)
	_check.call(kind != null and started.size() == 1, "Widerstand beginnt über den Timer")
	_check.call(panel.is_resistance_shown(), "Widerstandskarte sichtbar")
	bar.clear()
	bar.advance(0.0)
	var first_key: String = bar.visible_keys()[0] if not bar.visible_keys().is_empty() else ""
	_check.call(
		kind != null and first_key == kind.ticker_key, "Ticker meldet den Widerstand zuerst"
	)
	st.capital = 1e9
	panel.refresh()
	panel.pay_button().pressed.emit()
	_check.call(st.resistance_kind == "" and not panel.is_resistance_shown(), "Beilegen per Button")
	_check.call(ended.size() == 1, "Ende des Widerstands gemeldet")
	bar.clear()
	bar.advance(0.0)
	var settled: String = bar.visible_keys()[0] if not bar.visible_keys().is_empty() else ""
	_check.call(kind != null and settled == kind.settled_ticker_key, "Ticker meldet das Beilegen")
	var paid_text: String = tr(kind.name_key) if kind != null else "-"
	# Eine Art mit Ablaufzeit erledigt sich von selbst.
	var timed: Defs.ResistanceKindDef = null
	for k: Defs.ResistanceKindDef in GameManager.defs.resistance.kinds:
		if k.duration_s > 0.0 and timed == null:
			timed = k
	if _check.call(timed != null, "Widerstandsart mit Ablaufzeit vorhanden") as bool:
		GameManager.session.sim.start_resistance(st, timed.id)
		st.resistance_left_s = 0.5
		waited = 0
		while st.resistance_kind != "" and waited < 300:
			await _node.get_tree().process_frame
			waited += 1
		_check.call(st.resistance_kind == "", "%s erledigt sich von selbst" % timed.id)
		_check.call(ended.has(timed.id), "Ablauf gemeldet")
	GameManager.resistance_changed.disconnect(on_change)
	_ok.call(
		(
			"Widerstände: „%s“ begonnen, Ticker, per Button beigelegt; %s nach Ablaufzeit beendet"
			% [paid_text, timed.id if timed != null else "-"]
		)
	)
