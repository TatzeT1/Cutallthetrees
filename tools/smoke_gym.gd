class_name SmokeGym
extends RefCounted
## Smoke-Test-Schritt „Gym“ (M5.10 Teil B4; Minigames 2026-12-05; seit Paket B9 in der Basis),
## ausgelagert aus tools/smoke_test.gd (gdlint: höchstens 1.000 Zeilen je Datei).
## Der Bot kauft das Gym-Abo, spielt an allen sechs Geräten eine volle Minigame-Runde
## (fehlerfrei) und prüft XP und Stufen gegen die Formel ([GymTraining.round_gain]); an der
## Hantelbank läuft der ganze Weg über Blick, Hinweis und Taste E.

## Größter Abstand Handfläche–Griff, den das IK der Figur zulässt (m; Reichweite am Limit).
const GRIP_TOLERANCE: float = 0.08

var smoke: Node
var main: Node
var world: GameWorld
var host: SceneHost
var base: BaseWorld
var rig: PlayerRig
var gym: GymControl


func _init(p_smoke: Node) -> void:
	smoke = p_smoke
	main = smoke.get("_main") as Node
	world = smoke.get("_world") as GameWorld


## Spieler an [param at] setzen und dem Kern melden.
func _place(at: Vector3) -> void:
	rig.place(Vector3(at.x, 0.0, at.z), 0.0)
	base.report_body()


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
	host = main.get("scene_host") as SceneHost
	host.enable()
	await smoke.get_tree().process_frame
	await smoke.get_tree().process_frame
	base = host.base
	if not _c(
		base != null and base.stations != null and base.stations.gym != null,
		"Gym: Gym-Ecke in der Basis"
	):
		host.disable()
		return
	rig = base.rig
	gym = base.stations.gym.control
	var hall: GymHall = gym.hall()
	if not _c(hall.devices.size() == 6, "Gym: Halle mit sechs Geräten in der Basis"):
		host.disable()
		return
	# Ohne Abo: Befehl abgelehnt, am Gerät steht „Abo erforderlich“.
	_c(not GameManager.submit(GameCommand.gym("bench", true)).ok, "Gym: ohne Abo abgelehnt")
	ShopAccess.to_tool_stand(s.defs, st.host())
	_c(GameManager.submit(GameCommand.shop_buy("gym_pass")).ok, "Gym: Abo am Werkzeugstand gekauft")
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
	_c(me.gym == "" and not gym.using(), "Gym: am Ende niemand am Gerät")
	host.disable()
	_done("Gym: Bot trainiert an allen sechs Geräten, XP und Stufen wie die Formel")


## Hantelbank über den ganzen Weg: Blick, Hinweis, E, Anzeige, E.
func _bench_by_key(g: DefsProgress.GymDef, hall: GymHall) -> void:
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.host()
	var key: String = g.model.get_file().get_basename()
	var pose: Dictionary = hall.use_pose(key)
	var stand: Vector3 = pose["stand"]
	var dev: Node3D = hall.devices[key]
	_place(stand)
	await smoke.get_tree().process_frame
	pose = hall.use_pose(key)
	stand = pose["stand"]
	dev = hall.devices[key]
	var d: Vector3 = (dev.global_position + Vector3(0.0, 0.5, 0.0)) - rig.camera().global_position
	rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
	base.stations.probe()
	var pr: Interaction.Prompt = base.stations.prompt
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
	smoke.call("_press_action", "interact")
	_c(me.gym == "bench" and gym.using(), "Gym: E startet die Einheit (Befehl gym)")
	_c(rig.station_lock, "Gym: Spieler am Gerät gesperrt")
	_c(gym.camera() != null and gym.camera().current, "Gym: Kamera camera_use aktiv")
	_c(gym.figure != null, "Gym: Figur beim Training")
	_c(
		gym.figure != null and gym.figure.animated(),
		"Gym: Figur spielt die Gym-Action (character/player_gym.glb)"
	)
	_c(hall.is_running(key), "Gym: Gerät läuft")
	_c(gym.view() != null, "Gym: Minigame-Anzeige steht")
	_c(gym.game is GymTimingGame, "Gym: Hantelbank spielt den Timing-Klick")
	var want: PackedFloat64Array = _play_round(g, me, before)
	_check_xp(g, me, before, want)
	_c(gym.phase == GymControl.PHASE_RESULT, "Gym: Ergebnis-Stempel nach der Runde")
	for _f: int in 6:
		await smoke.get_tree().process_frame
	var panel: GymPanel = hud.gym_panel()
	_c(panel.visible, "Gym: Runden-Anzeige und XP-Leisten im HUD")
	_c(
		panel.set_text().contains(smoke.tr("GYM_PANEL_ROUND") % 1),
		"Gym: Runde 1 (%s)" % panel.set_text()
	)
	smoke.call("_press_action", "interact")
	_c(me.gym == "" and not gym.using(), "Gym: E beendet die Einheit")
	_c(not rig.station_lock, "Gym: Spieler wieder frei")
	_c(rig.camera().current, "Gym: Ego-Kamera zurück")
	await smoke.get_tree().process_frame
	_c(not panel.visible, "Gym: Anzeige weg nach dem Training")


## Gerät [param g] per Befehl und Steuerung trainieren; true, wenn die XP stimmen.
func _train(g: DefsProgress.GymDef, hall: GymHall) -> bool:
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.host()
	var key: String = g.model.get_file().get_basename()
	var pose: Dictionary = hall.use_pose(key)
	var stand: Vector3 = pose["stand"]
	_place(stand)
	await smoke.get_tree().process_frame
	me.sp = -1
	me.exhausted = false
	var before: PackedFloat64Array = me.xp.duplicate()
	if not _c(gym.start(g.id), "Gym: %s starten" % g.id):
		return false
	var want: PackedFloat64Array = _play_round(g, me, before)
	var ok: bool = _check_xp(g, me, before, want)
	await smoke.get_tree().process_frame
	# Erst nach der XP-Prüfung: Frames lassen die Partie weiterlaufen.
	var fig: GymFigure = gym.figure
	_c(fig != null and fig.animated(), "Gym: %s Figur animiert" % g.id)
	if fig != null:
		var err: float = fig.grip_error()
		_c(err < GRIP_TOLERANCE, "Gym: %s Hände an den Griffen (%.3f m)" % [g.id, err])
	gym.stop()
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


## Eine fehlerfreie Runde spielen (Zeit läuft in 10-ms-Schritten, jeder Versuch trifft) und die
## erwartete XP aus dem Stand [param before] liefern.
func _play_round(
	g: DefsProgress.GymDef, me: PlayerState, before: PackedFloat64Array
) -> PackedFloat64Array:
	var s: GameSession = GameManager.session
	var gc: GymControl = gym
	var ghost: PlayerState = PlayerState.new()
	ghost.xp = before.duplicate()
	var mods: Character.Mods = Character.mods(s.defs, s.state, me)
	gc.step(GymControl.READY_S + 0.01)
	for _i: int in 4000:
		if gc.phase != GymControl.PHASE_PLAY:
			break
		if gc.game is GymTimingGame:
			var tg: GymTimingGame = gc.game as GymTimingGame
			tg.pos = tg.zone_center
			gc.click_at(Vector2.ZERO)
		elif gc.game is GymTargetsGame:
			for m: GymTargetsGame.Marker in (gc.game as GymTargetsGame).alive.duplicate():
				gc.click_at(m.pos)
		if gc.phase == GymControl.PHASE_PLAY:
			gc.step(0.01)
	_c(gc.phase == GymControl.PHASE_RESULT, "Gym: %s Runde zu Ende" % g.id)
	var rate: float = gc.result.get("rating", 0.0)
	return GymTraining.round_gain(s.defs, g, ghost, mods, rate)
