class_name HandFellControl
extends Node
## Hand-Fällen als Minigame in der Welt (Entscheidung 2026-12-06): Fällen auf einen Baum startet
## [HandFellGame] statt eines Hiebs. Der Spieler steht still ([member PlayerRig.station_lock]) und
## blickt auf den Stamm; die Tafel ([HandFellView]) zeigt Richtung, Kerbe und Schnitt, am Baum
## wächst die Kerbe ([ChopTarget.pose_fell]), das Werkzeug schlägt, Späne fliegen. Am Ende geht das
## Ergebnis als Befehl `fell` an den Core ([HandFellCommand]); die Welt zeigt dessen Ergebnis: der
## Baum fällt in die vom Core bewertete Richtung. Mit der Lizenz „Schnellfällen“ (Taste U schaltet
## um) fällt Halten ohne Minigame, langsamer als gutes Spiel. Eingabe: Maus/A-D (Richtung), Klick
## oder Leertaste (Treffer; halten zum Sägen), Esc bricht ab.

## Meldung ohne Taste (Übersetzungs-Key) für die HUD-Zeile.
signal notice(key: String)

## Drehung der Richtung: Tasten (rad/s), Maus (rad/px); Mauslinie der Motorsäge (Anteil/px).
const TURN_SPEED: float = 2.2
const MOUSE_TURN: float = 0.006
const GUIDE_SENS: float = 0.0035
## Höhe (m) der Späne am Stamm und Pause (s), bevor die Sperre nach dem Fall endet.
const CHIP_HEIGHT: float = 1.0
const RESULT_HOLD_S: float = 0.7
## Takt (s) der Hieb-Effekte beim Sägen und beim Schnellfällen.
const SAW_FX_S: float = 0.22
## Höchstzahl der Bäume, die nach einem Fällen (Kette) sichtbar kippen.
const MAX_FALLS: int = 8
## Abstand (m) des Spielers vom Stamm beim Umrunden.
const ORBIT_M: float = 1.7

var world: GameWorld = null
var game: HandFellGame = null
var view: HandFellView = null
var tree: ForestCells.TreeInfo = null
## Schnellfällen eingeschaltet (nur mit Lizenz wirksam).
var quick_mode: bool = false

var _layer: CanvasLayer = null
## Lage und Blick des Spielers beim Start (lokal) und dort gemeldeter Körper (Welt, x/z).
var _home: Vector3 = Vector3.ZERO
var _home_yaw: float = 0.0
var _home_pitch: float = 0.0
var _home_xz: Vector2 = Vector2.ZERO
var _side: int = 0
var _quick_t: float = 0.0
var _quick_tree: ForestCells.TreeInfo = null
var _fx_t: float = 0.0
var _tag_t: float = 0.0
var _done: bool = false
var _end_t: float = -1.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	name = "HandFellControl"
	process_mode = Node.PROCESS_MODE_ALWAYS


func setup(p_world: GameWorld) -> void:
	world = p_world
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)
	view = HandFellView.new()
	_layer.add_child(view)


## true, solange ein Minigame läuft.
func active() -> bool:
	return game != null


## Fällen auf den Baum [param t] statt eines Hiebs. false, wenn das Hand-Fällen nicht aktiv ist
## (dann gilt der alte Hieb, z. B. ohne Daten).
func use(t: ForestCells.TreeInfo) -> bool:
	# Headless-Läufe (Smoke-Tests, GUT) schlagen weiter einzeln; das Minigame braucht Anzeige
	# und Eingabe.
	if world == null or not GameManager.is_running() or DisplayServer.get_name() == "headless":
		return false
	var s: GameSession = GameManager.session
	if not HandFellRules.enabled(s.defs) or t == null:
		return false
	if active():
		return true
	var p: PlayerState = s.state.player(GameManager.local_player())
	if p == null:
		return false
	if quick_mode and HandFellRules.quick_unlocked(s.defs, s.state, p):
		if _quick_tree == null or _quick_tree.key() != t.key():
			_quick_t = 0.0
		_quick_tree = t
		return true
	return _start(t)


## Schnellfällen umschalten (Taste); meldet das Ergebnis.
func toggle_quick() -> void:
	if not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	var p: PlayerState = s.state.player(GameManager.local_player())
	if p == null or not HandFellRules.enabled(s.defs):
		return
	if not HandFellRules.quick_unlocked(s.defs, s.state, p):
		notice.emit("FELL_QUICK_LOCKED")
		return
	quick_mode = not quick_mode
	notice.emit("FELL_QUICK_ON" if quick_mode else "FELL_QUICK_OFF")
	_quick_reset()


## Minigame abbrechen (Esc, Menü, Werkzeugwechsel): nichts wird gebucht.
func cancel() -> void:
	if game == null:
		return
	_close()
	notice.emit("FELL_ABORT")


func _start(t: ForestCells.TreeInfo) -> bool:
	var s: GameSession = GameManager.session
	var td: DefsHandFell.ToolDef = HandFellRules.tool_of(s.defs, s.state)
	if td == null or world.rig.station_lock:
		return false
	world.report_body()
	var me: PlayerState = s.state.player(GameManager.local_player())
	var away: float = (Vector2(t.wx, t.wz) - Vector2(me.x, me.z)).angle()
	_rng.seed = hash([t.gx, t.gz, s.state.sim_tick])
	game = HandFellGame.create(s.defs.felling.hand, td, _rng.randi(), away, Vector2i(t.gx, t.gz))
	tree = t
	_home = world.rig.motion.pos
	_home_yaw = world.rig.yaw
	_home_pitch = world.rig.pitch
	_home_xz = Vector2(me.x, me.z)
	_side = 0
	_done = false
	_end_t = -1.0
	_fx_t = 0.0
	_tag_t = 0.0
	world.rig.station_lock = true
	world.aim_at(t, 1.4)
	view.game = game
	view.quick = -1.0
	view.visible = true
	view.flash_t = 99.0
	_refresh_view(true)
	return true


func _close() -> void:
	if game != null:
		world.chop.release()
		world.rig.place(_home, _home_yaw, _home_pitch)
	game = null
	tree = null
	_done = false
	_end_t = -1.0
	view.game = null
	view.visible = false
	world.rig.station_lock = false
	# Kein Nachlauf: die Taste, die das Minigame gestartet hat, hat ihr Loslassen hier verloren.
	world.rig.held_tool().stop_swing()


func _quick_reset() -> void:
	_quick_t = 0.0
	_quick_tree = null
	if game == null and view != null:
		view.quick = -1.0
		view.visible = false


func _process(delta: float) -> void:
	if world == null or not GameManager.is_running():
		return
	if Input.is_action_just_pressed("fell_mode") and game == null and world.input_enabled:
		toggle_quick()
	if game == null:
		_process_quick(delta)
		return
	if not world.input_enabled:
		cancel()
		return
	if _end_t >= 0.0:
		_end_t -= delta
		if _end_t < 0.0:
			_close()
		return
	if game.phase == HandFellGame.Phase.DIRECTION:
		var axis: float = Input.get_axis("move_left", "move_right")
		if axis != 0.0:
			game.turn(axis * TURN_SPEED * delta)
	game.advance(delta)
	_orbit()
	_handle_events()
	_pose_tree()
	_tag_t -= delta
	_refresh_view(_tag_t <= 0.0)
	if game.phase == HandFellGame.Phase.DONE and not _done:
		_done = true
		_finish()


func _input(event: InputEvent) -> void:
	if game == null or _done:
		return
	var motion: InputEventMouseMotion = event as InputEventMouseMotion
	if motion != null:
		if game.phase == HandFellGame.Phase.DIRECTION:
			game.turn(motion.relative.x * MOUSE_TURN)
		elif game.phase == HandFellGame.Phase.NOTCH and game.tool.is_hold():
			game.set_guide(game.guide + motion.relative.x * GUIDE_SENS)
		return
	if event.is_action_pressed("ui_cancel"):
		cancel()
		get_viewport().set_input_as_handled()
		return
	var down: bool = _is_down(event)
	var up: bool = _is_up(event)
	if not down and not up:
		return
	get_viewport().set_input_as_handled()
	match game.phase:
		HandFellGame.Phase.DIRECTION:
			if down:
				game.confirm()
				_refresh_view(true)
		HandFellGame.Phase.NOTCH:
			if game.tool.is_hold():
				game.hold_notch(down)
			elif down:
				_swing()
				game.hit_notch()
		HandFellGame.Phase.CUT:
			game.saw(down)


func _is_down(event: InputEvent) -> bool:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		return mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed
	var key: InputEventKey = event as InputEventKey
	return key != null and key.keycode == KEY_SPACE and key.pressed and not key.echo


func _is_up(event: InputEvent) -> bool:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		return mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed
	var key: InputEventKey = event as InputEventKey
	return key != null and key.keycode == KEY_SPACE and not key.pressed


## Hieb-Bewegung des Werkzeugs, Ton und Späne am Stamm auf der Fallseite.
func _swing() -> void:
	world.rig.swing_tool()
	AudioManager.play_tool_hit(world.rig.tool_kind())
	if tree == null:
		return
	var base: Vector3 = world.renderer.streamer.local_of(tree)
	var d: Vector2 = Vector2.from_angle(game.dir)
	var at: Vector3 = base + Vector3(d.x * 0.35, CHIP_HEIGHT, d.y * 0.35)
	world.effects.chips(at, Vector3(d.x, 0.0, d.y), 1.0)
	world.rig.add_shake(0.1)


func _handle_events() -> void:
	for ev: String in game.take_events():
		match ev:
			HandFellGame.EV_PERFECT:
				view.flash(tr("GYM_GAME_PERFECT"), HandFellView.COLOR_PERFECT)
			HandFellGame.EV_HIT:
				view.flash(tr("GYM_GAME_GOOD"), Color(0.62, 0.95, 0.5))
			HandFellGame.EV_MISS:
				view.flash(tr("GYM_GAME_MISS"), ToonTheme.COLOR_BAD)
			HandFellGame.EV_STUCK:
				view.flash(tr("FELL_STUCK"), HandFellView.COLOR_POINTER)
	# Sägen: Werkzeug und Späne im Takt (Motorsäge in der Kerbe-Phase, Schnitt in der Schnitt-Phase).
	var working: bool = game.sawing or (game.notching and game.tool.is_hold())
	if working:
		_fx_t -= get_process_delta_time()
		if _fx_t <= 0.0:
			_fx_t = SAW_FX_S
			_swing()


## Der Spieler umrundet den Stamm: zum Fallkerb steht er auf der Fallseite, zum Fällschnitt auf der
## Gegenseite (Seite 1 bzw. 2); so sind Kerbe und Schnitt im Bild.
func _orbit() -> void:
	var want: int = 0
	match game.phase:
		HandFellGame.Phase.NOTCH:
			want = 1
		HandFellGame.Phase.CUT, HandFellGame.Phase.DONE:
			want = 2
	if want == 0 or want == _side or tree == null:
		return
	_side = want
	var base: Vector3 = world.renderer.streamer.local_of(tree)
	var d: Vector2 = Vector2.from_angle(game.dir) * (ORBIT_M if want == 1 else -ORBIT_M)
	var stand: Vector3 = Vector3(base.x + d.x, 0.0, base.z + d.y)
	var yaw: float = atan2(base.x - stand.x, base.z - stand.z) + PI
	world.rig.place(stand, yaw, deg_to_rad(-22.0))
	world.rig.add_shake(0.12)


func _pose_tree() -> void:
	if tree == null:
		return
	var d: Vector2 = Vector2.from_angle(game.dir)
	var fall: Vector3 = Vector3(d.x, 0.0, d.y)
	var lean: float = 0.0
	if game.phase == HandFellGame.Phase.CUT:
		var travel: float = 1.0 - game.def.notch_depth - game.def.hinge_center
		lean = 4.0 * clampf(game.cut / maxf(travel, 1e-6), 0.0, 1.0)
	world.chop.pose_fell(tree, fall, game.notch_progress() * 0.7, lean)


func _refresh_view(recompute_tag: bool) -> void:
	if view == null or game == null or tree == null:
		return
	var s: GameSession = GameManager.session
	var fw: Vector3 = world.rig.forward()
	view.heading = Vector2(fw.x, fw.z)
	var tp: Vector2 = Vector2(tree.wx, tree.wz)
	view.to_player = _home_xz - tp
	var pd: float = HandFellRules.pickup_dir(s.defs, s.state, tree)
	view.to_pickup = Vector2.from_angle(pd) if not is_nan(pd) else Vector2.ZERO
	if recompute_tag:
		_tag_t = 0.15
		var fs: ForestState = s.forest()
		view.tag = HandFellRules.tag_of(
			s.defs, s.state, fs.cells(), fs.standing_check(s.state), tree, game.dir, _home_xz
		)


func _finish() -> void:
	var t: ForestCells.TreeInfo = tree
	world.report_body()
	var args: Dictionary = game.command_args()
	args["px"] = snappedf(_home_xz.x, 0.01)
	args["pz"] = snappedf(_home_xz.y, 0.01)
	var res: CommandResult = GameManager.submit(GameCommand.fell(args))
	if res.ok:
		var fd: Dictionary = res.data.get("fell", {})
		var dd: float = fd.get("dir", rad_to_deg(game.dir))
		_present(res, t, deg_to_rad(dd))
		var oc: String = game.outcome
		var col: Color = (
			HandFellView.COLOR_OUTER
			if oc == HandFellRules.OUT_CLEAN
			else (
				ToonTheme.COLOR_BAD if oc == HandFellRules.OUT_SNAP else HandFellView.COLOR_PERFECT
			)
		)
		var done_key: String = HandFellView.DONE_KEYS.get(oc, "FELL_DONE_ROUGH")
		view.flash(tr(done_key), col)
	_end_t = RESULT_HOLD_S


## Zeigt das Ergebnis des Befehls `fell` an [param t]: Baum (und Kette) fällt, Geld und Holz
## schweben auf. [param dir] = vom Core bewertete Fallrichtung (rad).
func _present(res: CommandResult, t: ForestCells.TreeInfo, dir: float) -> void:
	var streamer: ForestStreamer = world.renderer.streamer
	var felled: Array[ForestCells.TreeInfo] = []
	for e: Variant in res.data.get("cells", []) as Array:
		var c: PackedFloat64Array = HandFelled.numbers(e, 2)
		var ft: ForestCells.TreeInfo = (
			world.renderer.cells.tree_at(int(c[0]), int(c[1])) if not c.is_empty() else null
		)
		if ft != null:
			felled.append(ft)
	var swath: PackedFloat64Array = HandFelled.numbers(res.data.get("swath", []), 3)
	world.chop.release()
	if not swath.is_empty():
		streamer.refresh_area(swath[0], swath[1], swath[2])
	elif not felled.is_empty():
		streamer.refresh_trees(felled)
	var eye: Vector3 = world.rig.camera().global_position
	var n: int = 0
	# Mitgefallene (Domino-Fällen) kippen mit kleinem Versatz in dieselbe Richtung.
	var domino: int = int(res.number("domino"))
	var spread: float = (
		deg_to_rad(GameManager.session.defs.felling.domino.offset_deg) if domino > 0 else 0.9
	)
	for ft: ForestCells.TreeInfo in felled:
		if n >= MAX_FALLS:
			break
		var pos: Vector3 = streamer.local_of(ft)
		var way: Vector3 = Vector3(cos(dir), 0.0, sin(dir))
		if ft.key() != t.key():
			way = way.rotated(Vector3.UP, _rng.randf_range(-spread, spread))
		if world.effects.fall_tree(
			streamer.fall_mesh(ft, eye),
			streamer.leaf_tint(ft),
			pos,
			streamer.tree_basis(ft),
			way,
			ForestCells.TREE_HEIGHT * ft.height_scale()
		):
			n += 1
	world.sync()
	var at: Vector3 = streamer.local_of(t) + Vector3(0.0, 1.8, 0.0)
	world.click_feedback.emit(at, res.number("earned"), res.number("trees"))
	if not felled.is_empty() and res.number("fm") > 0.0:
		var cls: int = world.renderer.conc.world.class_index(str(res.data.get("class", "")))
		var key: String = world.renderer.conc.world.tree_classes[cls].name_key if cls >= 0 else ""
		world.wood_felled.emit(at, res.number("fm"), key)
	var fd: Dictionary = res.data.get("fell", {})
	var tag: String = str(fd.get("tag", HandFellRules.TAG_FREE))
	if tag != HandFellRules.TAG_FREE:
		var tag_key: String = HandFellView.TAG_KEYS.get(tag, "FELL_TAG_FREE")
		notice.emit(tag_key)
	if domino > 0:
		notice.emit(tr("FELL_DOMINO") % domino)
	world.rig.add_shake(0.3)


# --- Schnellfällen -------------------------------------------------------------------------


func _process_quick(delta: float) -> void:
	if _quick_tree == null:
		return
	var holding: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	var aimed: ForestCells.TreeInfo = world.target_tree() if holding else null
	if not holding or not world.input_enabled or world.rig.station_lock or aimed == null:
		_quick_reset()
		return
	if aimed.key() != _quick_tree.key():
		_quick_tree = aimed
		_quick_t = 0.0
	var s: GameSession = GameManager.session
	var td: DefsHandFell.ToolDef = HandFellRules.tool_of(s.defs, s.state)
	if td == null:
		_quick_reset()
		return
	var need: float = HandFellRules.quick_s(s.defs.felling.hand, td)
	_quick_t += delta
	_fx_t -= delta
	view.visible = true
	view.game = null
	view.quick = clampf(_quick_t / need, 0.0, 1.0)
	if _fx_t <= 0.0:
		_fx_t = SAW_FX_S * 2.0
		world.rig.swing_tool()
		AudioManager.play_tool_hit(world.rig.tool_kind())
	if _quick_t < need:
		return
	var t: ForestCells.TreeInfo = _quick_tree
	_quick_t = 0.0
	world.report_body()
	var args: Dictionary = {"gx": t.gx, "gz": t.gz, "quick": true, "secs": snappedf(need, 0.1)}
	args["dir"] = 0.0
	args["outcome"] = HandFellRules.OUT_CLEAN
	args["quality"] = s.defs.felling.hand.quick_quality
	var res: CommandResult = GameManager.submit(GameCommand.fell(args))
	# Genau ein Baum je Halten: erst nach erneutem Drücken folgt der nächste.
	_quick_tree = null
	world.rig.held_tool().stop_swing()
	if res.ok:
		var fd: Dictionary = res.data.get("fell", {})
		var dd: float = fd.get("dir", 0.0)
		_present(res, t, deg_to_rad(dd))
	else:
		_quick_reset()
