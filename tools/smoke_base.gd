class_name SmokeBase
extends RefCounted
## Smoke-Test-Schritt „Basis und Warp“ (Basis-Umbau B7), ausgelagert aus tools/smoke_test.gd.
## Der Bot schaltet den Szenen-Host ein (Start in der Basis), läuft auf das Teleporter-Feld,
## reist in die Welt (Warp, Messung der Dauer), fällt dort einen Baum, hält H für die Heimkehr
## und prüft jedes Mal Ort im Kern, geparkte Welt, Kamera und Eingabe. Danach schaltet er den
## Host wieder aus, damit der Rest des Smoke-Tests in der Welt läuft.

## Längste erlaubte Wechselzeit (Plan 5.1 B7, „Wechsel ≤ 4 s“) und Wartegrenze je Warp (s).
const MAX_WARP_S: float = 4.0
const WAIT_LIMIT_S: float = 12.0

var smoke: Node
var main: Node
var world: GameWorld
var host: SceneHost


func _init(p_smoke: Node) -> void:
	smoke = p_smoke
	main = smoke.get("_main") as Node
	world = smoke.get("_world") as GameWorld


func _c(cond: bool, what: String) -> bool:
	return smoke.call("_check", cond, what) as bool


func _done(text: String) -> void:
	smoke.call("_ok", text)


func _frames(n: int) -> void:
	for _i: int in n:
		await smoke.get_tree().process_frame


## Wartet, bis kein Warp mehr läuft; false bei Zeitüberschreitung.
func _wait_warp() -> bool:
	var t0: int = Time.get_ticks_msec()
	await _frames(2)
	while host.busy():
		if Time.get_ticks_msec() - t0 > int(WAIT_LIMIT_S * 1000.0):
			return false
		await smoke.get_tree().process_frame
	return true


func _cam_is(rig: PlayerRig) -> bool:
	return smoke.get_viewport().get_camera_3d() == rig.camera()


## Welt-Bauten (Paket B11): Ankunft am Landepad, Haupt-Annahme mit Händler, eine Annahme setzen,
## Stämme abgeben (landen in der Röhre).
func _world_intake(st: GameState) -> void:
	var site: WorldSiteView = world.logs.site
	if not _c(site != null and site.pad != null, "Landepad: steht in der Welt"):
		return
	_c(site.figures.has(WorldIntakes.MAIN_ID), "Haupt-Annahme: Händler steht dort")
	var s: GameSession = GameManager.session
	st.capital = 1.0e6
	st.refinement_level = maxi(st.refinement_level, 1)
	# Der Durchlauf-Bot schaltet das Werk F3 ab (smoke_test.gd): für den Röhren-Test kurz an.
	var f3_before: bool = GameManager.defs.factory3.active
	GameManager.defs.factory3.active = true
	BaseFixed.ensure(GameManager.defs, st)
	var why: Array[String] = []
	var has_chute: bool = st.works != null and st.works.has_chute()
	if not has_chute and FactoryChain.place(s, "chute", 60, -38, 0, "", why) <= 0:
		_c(false, "Schacht für den Röhren-Test setzen (%s)" % why[0])
		GameManager.defs.factory3.active = f3_before
		return
	st.base.tube.level = 1
	var me: PlayerState = st.host()
	var at: Vector2 = Vector2(me.x, me.z) + Vector2(5.0, 12.0)
	var placed: CommandResult = GameManager.submit(GameCommand.intake_place(at.x, at.y))
	_c(
		placed.ok or placed.reason == WorldIntakes.NOT_CLEARED,
		"Annahme setzen (%s)" % placed.reason
	)
	await _frames(3)
	if placed.ok:
		_c(site.nodes.size() == 2, "Annahme: steht in der Welt")
	for _i: int in 3:
		me.logs.append(HandLogs.code(0, false))
	me.x = GameManager.defs.tube.main_at.x
	me.z = GameManager.defs.tube.main_at.y
	var r: CommandResult = GameManager.submit(GameCommand.intake_hand_in(WorldIntakes.MAIN_ID))
	_c(r.ok and me.logs.is_empty(), "Abgabe an der Haupt-Annahme (%s)" % r.reason)
	_c(st.base.tube.stems(12) > 0, "Abgabe: Stämme liegen in der Röhre")
	await _frames(3)
	GameManager.defs.factory3.active = f3_before
	_done("Welt-Bauten: Landepad, Händler, Annahme setzen, Abgabe in die Röhre")


func run() -> void:
	GameManager.start_new(false)
	await _frames(2)
	host = main.get("scene_host") as SceneHost
	var st: GameState = GameManager.session.state
	host.enable()
	await _frames(5)
	if not _c(host.in_base() and host.base != null, "Basis: Start in der Basis"):
		host.disable()
		return
	_c(st.host().in_base(), "Basis: Ort im Kern ist die Basis")
	_c(world.parked and not world.visible, "Basis: Welt ruht unsichtbar")
	_c(_cam_is(host.base.rig), "Basis: Kamera der Basis aktiv")
	var tick0: int = st.sim_tick
	await _frames(40)
	_c(world.parked, "Basis: Welt bleibt geparkt")
	GameManager.session.advance(3.0)
	GameManager.ticked.emit()
	_c(st.sim_tick > tick0, "Basis: Kern simuliert weiter")
	# Auf das Teleporter-Feld laufen: die Wartezeit löst den Warp aus.
	var rig: PlayerRig = host.base.rig
	rig.place(Vector3(host.base.pad_pos.x, 0.0, host.base.pad_pos.y), 0.0)
	await _frames(2)
	host.base._pad_armed = true
	var started: bool = false
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		await smoke.get_tree().process_frame
		if host.busy():
			started = true
			break
	if not _c(started, "Warp: Teleporter-Feld löst aus"):
		host.disable()
		return
	_c(not world.input_enabled, "Warp: Eingabe gesperrt")
	if not _c(await _wait_warp(), "Warp Basis -> Welt endet"):
		host.disable()
		return
	var to_world_s: float = host.last_warp_s
	_c(to_world_s <= MAX_WARP_S, "Warp: Wechsel in die Welt ≤ 4 s (%.2f s)" % to_world_s)
	_c(not host.in_base() and not world.parked, "Welt: angezeigt, nicht geparkt")
	_c(st.host().loc.begins_with("world:"), "Welt: Ort im Kern ist die Welt")
	_c(host.base == null, "Welt: Basis freigegeben")
	_c(_cam_is(world.rig), "Welt: Kamera der Welt aktiv")
	_c(world.input_enabled, "Welt: Eingabe nach dem Warp frei")
	# Fällen in der Welt: der Klick-Befehl bringt Holz, die Welt zieht den Stand nach.
	var felled0: float = st.felled
	_c(GameManager.submit(GameCommand.click()).ok, "Welt: Fällbefehl angenommen")
	await _frames(3)
	_c(st.felled > felled0, "Welt: gefällt (%.2f -> %.2f)" % [felled0, st.felled])
	await _world_intake(st)
	# Heimkehr: H eine Sekunde halten.
	Input.action_press(SceneHost.ACTION_HOME)
	var held_ms: int = Time.get_ticks_msec()
	while not host.busy() and Time.get_ticks_msec() - held_ms < 4000:
		await smoke.get_tree().process_frame
	Input.action_release(SceneHost.ACTION_HOME)
	var held_s: float = (Time.get_ticks_msec() - held_ms) / 1000.0
	_c(host.busy(), "Heimkehr: H gehalten löst den Warp aus")
	_c(held_s >= HomeHold.HOLD_S - 0.15, "Heimkehr: erst nach 1 s (%.2f s)" % held_s)
	if not _c(await _wait_warp(), "Warp Welt -> Basis endet"):
		host.disable()
		return
	var to_base_s: float = host.last_warp_s
	_c(to_base_s <= MAX_WARP_S, "Warp: Wechsel in die Basis ≤ 4 s (%.2f s)" % to_base_s)
	_c(host.in_base() and world.parked, "Basis: zurück, Welt geparkt")
	_c(st.host().in_base(), "Basis: Ort im Kern ist die Basis (zurück)")
	_c(_cam_is(host.base.rig), "Basis: Kamera der Basis aktiv (zurück)")
	await _frames(30)
	_c(not host.busy(), "Basis: Ankunft löst nicht sofort wieder aus")
	# Kein Doppel-Laden: genau eine Welt und höchstens eine Basis im Baum.
	_c(main.find_children("World", "GameWorld", true, false).size() == 1, "genau eine Welt-Szene")
	host.disable()
	await _frames(3)
	_c(not host.enabled and not world.parked, "Host aus: Welt wieder angezeigt")
	_done(
		(
			"Basis: Start, Warp in die Welt (%.2f s), Fällen, H-Heimkehr (%.2f s), kein Doppel-Laden"
			% [to_world_s, to_base_s]
		)
	)
