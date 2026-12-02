class_name SmokeGym
extends RefCounted
## Smoke-Test-Schritt „Gym“ (M5.10 Teil B4), ausgelagert aus tools/smoke_test.gd (gdlint:
## höchstens 1.000 Zeilen je Datei). Der Bot kauft das Gym-Abo, trainiert an allen sechs Geräten
## und prüft XP und Stufen gegen die Formel ([GymTraining.xp_gain]); an der Hantelbank läuft der
## ganze Weg über Blick, Hinweis und Taste E.

## Dauer der Übung je Gerät (s Spielzeit) und Zeit der Kontrolle der Anzeige.
const TRAIN_S: float = 5.0
## Größter Abstand Handfläche–Griff, den das IK der Figur zulässt (m; Reichweite am Limit).
const GRIP_TOLERANCE: float = 0.08

var smoke: Node
var main: Node
var world: GameWorld


func _init(p_smoke: Node) -> void:
	smoke = p_smoke
	main = smoke.get("_main") as Node
	world = smoke.get("_world") as GameWorld


func _c(cond: bool, what: String) -> bool:
	return smoke.call("_check", cond, what) as bool


func _done(text: String) -> void:
	smoke.call("_ok", text)


func run() -> void:
	GameManager.start_new(false)
	await smoke.get_tree().process_frame
	var s: GameSession = GameManager.session
	var st: GameState = s.state
	st.capital = 500.0
	world.sync(true)
	var hall: GymHall = world.fleet_view.settlement.gym
	if not _c(
		hall != null and hall.devices.size() == 6, "Gym: Halle mit sechs Geräten in der Siedlung"
	):
		return
	# Ohne Abo: Befehl abgelehnt, am Gerät steht „Abo erforderlich“.
	_c(not GameManager.submit(GameCommand.gym("bench", true)).ok, "Gym: ohne Abo abgelehnt")
	ShopAccess.to_counter(s.defs, st.host())
	_c(GameManager.submit(GameCommand.shop_buy("gym_pass")).ok, "Gym: Abo beim Händler gekauft")
	var me: PlayerState = st.host()
	me.xp = PackedFloat64Array([250.0, 120.0, 90.0])
	var trained: int = 0
	for g: DefsProgress.GymDef in s.defs.progress.gym:
		if g.id == "bench":
			await _bench_by_key(g, hall)
		elif await _train(g, hall):
			trained += 1
	_c(trained == 5, "Gym: fünf weitere Geräte trainiert (%d)" % trained)
	await smoke.get_tree().process_frame
	_c(me.gym == "" and not world.gym.using(), "Gym: am Ende niemand am Gerät")
	_done("Gym: Bot trainiert an allen sechs Geräten, XP und Stufen wie die Formel")


## Hantelbank über den ganzen Weg: Blick, Hinweis, E, Anzeige, E.
func _bench_by_key(g: DefsProgress.GymDef, hall: GymHall) -> void:
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.host()
	var key: String = g.model.get_file().get_basename()
	var pose: Dictionary = hall.use_pose(key)
	var stand: Vector3 = pose["stand"]
	var dev: Node3D = hall.devices[key]
	world.teleport(world.origin.world_x(stand), world.origin.world_z(stand), 0.0)
	await smoke.get_tree().process_frame
	pose = hall.use_pose(key)
	stand = pose["stand"]
	dev = hall.devices[key]
	var d: Vector3 = (
		(dev.global_position + Vector3(0.0, 0.5, 0.0)) - world.rig.camera().global_position
	)
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	world.interact.probe()
	var pr: Interaction.Prompt = world.interact.prompt
	_c(
		pr.action == Interaction.Action.GYM_USE,
		"Gym: Blick auf die Hantelbank, Hinweis „E – Trainieren“"
	)
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	await smoke.get_tree().process_frame
	_c(
		hud.interaction_text().contains(smoke.tr("GYM_BENCH_NAME")),
		"Gym: Hinweis nennt das Gerät (%s)" % hud.interaction_text()
	)
	me.sp = -1
	me.exhausted = false
	var before: PackedFloat64Array = me.xp.duplicate()
	var want: PackedFloat64Array = GymTraining.xp_gain(
		s.defs, g, me, Character.mods(s.defs, s.state, me), TRAIN_S
	)
	smoke.call("_press_action", "interact")
	_c(me.gym == "bench" and world.gym.using(), "Gym: E startet die Einheit (Befehl gym)")
	_c(world.rig.station_lock, "Gym: Spieler am Gerät gesperrt")
	_c(world.gym.camera() != null and world.gym.camera().current, "Gym: Kamera camera_use aktiv")
	_c(world.gym.figure != null, "Gym: Figur beim Training")
	_c(
		world.gym.figure != null and world.gym.figure.animated(),
		"Gym: Figur spielt die Gym-Action (character/player_gym.glb)"
	)
	_c(hall.is_running(key), "Gym: Gerät läuft")
	for _i: int in roundi(TRAIN_S * Character.TICKS_PER_S):
		s.advance(Simulation.TICK_DT)
	_check_xp(g, me, before, want)
	for _f: int in 6:
		await smoke.get_tree().process_frame
	var panel: GymPanel = hud.gym_panel()
	_c(panel.visible, "Gym: Satz-Anzeige und XP-Leisten im HUD")
	_c(
		panel.set_text().contains(smoke.tr("GYM_PANEL_SET") % 1),
		"Gym: Satz 1 (%s)" % panel.set_text()
	)
	smoke.call("_press_action", "interact")
	_c(me.gym == "" and not world.gym.using(), "Gym: E beendet die Einheit")
	_c(not world.rig.station_lock, "Gym: Spieler wieder frei")
	_c(world.rig.camera().current, "Gym: Ego-Kamera zurück")
	await smoke.get_tree().process_frame
	_c(not panel.visible, "Gym: Anzeige weg nach dem Training")


## Gerät [param g] per Befehl und Steuerung trainieren; true, wenn die XP stimmen.
func _train(g: DefsProgress.GymDef, hall: GymHall) -> bool:
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.host()
	var key: String = g.model.get_file().get_basename()
	var pose: Dictionary = hall.use_pose(key)
	var stand: Vector3 = pose["stand"]
	world.teleport(world.origin.world_x(stand), world.origin.world_z(stand), 0.0)
	await smoke.get_tree().process_frame
	me.sp = -1
	me.exhausted = false
	var before: PackedFloat64Array = me.xp.duplicate()
	var want: PackedFloat64Array = GymTraining.xp_gain(
		s.defs, g, me, Character.mods(s.defs, s.state, me), TRAIN_S
	)
	if not _c(world.gym.start(g.id), "Gym: %s starten" % g.id):
		return false
	for _i: int in roundi(TRAIN_S * Character.TICKS_PER_S):
		s.advance(Simulation.TICK_DT)
	var ok: bool = _check_xp(g, me, before, want)
	await smoke.get_tree().process_frame
	# Erst nach der XP-Prüfung: Frames lassen die Partie weiterlaufen.
	var fig: GymFigure = world.gym.figure
	_c(fig != null and fig.animated(), "Gym: %s Figur animiert" % g.id)
	if fig != null:
		var err: float = fig.grip_error()
		_c(err < GRIP_TOLERANCE, "Gym: %s Hände an den Griffen (%.3f m)" % [g.id, err])
	world.gym.stop()
	_c(me.gym == "", "Gym: %s verlassen" % g.id)
	return ok


## XP seit [param before] gleich der Formel [param want]; Stufen folgen.
func _check_xp(
	g: DefsProgress.GymDef, me: PlayerState, before: PackedFloat64Array, want: PackedFloat64Array
) -> bool:
	var cd: DefsProgress.CharacterDef = GameManager.session.defs.progress.character
	var ok: bool = true
	for i: int in DefsProgress.STAT_COUNT:
		var got: float = me.xp[i] - before[i]
		if absf(got - want[i]) > 1e-6:
			ok = false
		var lv: int = Character.level_of(cd, me.xp[i])
		if lv != Character.level_of(cd, before[i] + want[i]):
			ok = false
	var main_stat: int = GymTraining.main_stat(g)
	if me.xp[main_stat] <= before[main_stat]:
		ok = false
	_c(ok, "Gym: %s XP und Stufen wie die Formel (%s)" % [g.id, str(me.xp)])
	return ok
