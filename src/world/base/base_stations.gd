class_name BaseStations
extends Node3D
## Feste Stationen der Basis (Paket B9, `docs/PLAN_BASIS.md` 5.1 B9): Kartentisch, Werkzeugstand,
## Gym-Ecke und Teleporter-Station. Die Lagen kommen aus den festen Teilen des Start-Raums
## ([BaseLayout]); jede Station ist ein eigener Knoten in eigener Datei. Diese Klasse stellt sie
## auf, prüft den Blick des Spielers (Fadenkreuz) und führt die Taste E aus: Kartentisch und
## Werkzeugstand melden sich per Signal (die Fenster liegen in der Oberfläche), am Gym-Gerät
## beginnt die Einheit ([GymControl]). Der Hinweis neben dem Fadenkreuz kommt aus [Interaction].

## E am Kartentisch bzw. Werkzeugstand: das Fenster soll aufgehen (Hauptszene).
signal map_requested
signal shop_requested
## E an einem Kasino-Tisch: das Spiel soll aufgehen (Tisch-ID aus [CasinoLayout]).
signal casino_requested(table: String)
## Kurze Meldung ohne Taste (Übersetzungs-Key), z. B. „Ohne Gym-Abo …“.
signal notice(key: String)

## Abstand der Blickprüfung (s) und so weit (m) sieht der Blick eine Station.
const PROBE_INTERVAL: float = 0.05
const REACH_VIEW: float = 7.0
## Der Schacht gilt für den Blick als Kugel: Mitte so hoch (m), Radius (m).
const CHUTE_LIFT: float = 1.4
const CHUTE_RADIUS: float = 1.9
## Name-Key je Station (Kartentisch, Werkzeugstand, Teleporter).
const NAME_KEYS: Dictionary[String, String] = {
	BaseLayout.MAP_TABLE: "BASE_MAP_TABLE_NAME",
	BaseLayout.TOOL_STAND: "BASE_TOOL_STAND_NAME",
	BaseLayout.TELEPORTER: "BASE_TELEPORTER_NAME",
	BaseLight.FUSE_BOX: "BASE_FUSE_BOX_NAME",
}
## Ablehnungsgrund des Kerns beim Kauf bzw. Umrüsten -> Meldung.
const HAND_REASON_KEYS: Dictionary[String, String] = {
	HandStations.TOO_EXPENSIVE: "HAND_NOTICE_TOO_EXPENSIVE",
	HandStations.LOCKED: "HAND_NOTICE_LOCKED",
	HandStations.REQUIRES_STATION: "HAND_NOTICE_REQUIRES",
}
## Hinweis „Leuchtmittel tauschen“ beim ersten Betreten: Verzögerung (s) nach dem Aufbau.
const BULB_HINT_DELAY_S: float = 3.0
## Abstand (m) des Ankunftsplatzes vor dem Teleporter-Feld.
const ARRIVAL_DIST: float = 3.4
## Fallback-Größe der Platzhalter (m) ohne Modell.
const FALLBACK_TABLE: Vector3 = Vector3(2.2, 1.0, 1.4)
const FALLBACK_STAND: Vector3 = Vector3(3.0, 2.2, 2.0)

## Der Hinweis zum Leuchtmittel kam in dieser Sitzung schon (einmal je Programmstart).
static var _hinted: bool = false

var def: DefsBase.BaseDef = null
var map_table: BaseProp = null
var tool_stand: BaseProp = null
var teleporter: TeleporterStation = null
## Sicherungskasten im Start-Raum: E tauscht das Leuchtmittel ([BaseLight]).
var fuse_box: FuseBox = null
var gym: GymStation = null
## Kasino-Raum mit Tischen (Raum `casino`), baut sich auf, sobald der Raum offen ist.
var casino: CasinoStation = null
## Hand-Stationen (Paket B10): Ansicht, Arbeit mit Minigame und Umrüst-Moment.
var hand: HandStationsView = null
var work: HandWorkControl = null
var cinematic: UpgradeCinematic = null
## Angeschauter Kandidat und Hinweis (Stand der letzten Prüfung).
var target: Interaction.Target = Interaction.Target.new()
var prompt: Interaction.Prompt = Interaction.Prompt.new()
## Ankunftsplatz vor dem Teleporter (Basis-Koordinaten) und Blickrichtung (rad) dorthin.
var arrival_pos: Vector2 = Vector2.ZERO
var arrival_yaw: float = 0.0

var _base: BaseWorld = null
var _rig: PlayerRig = null
var _probe_acc: float = 0.0
var _hint_t: float = 0.0


## Stellt alle Stationen auf. [param p_walls] bekommt ihre Hindernisse.
func setup(p_base: BaseWorld, p_def: DefsBase.BaseDef, p_walls: PackedFloat32Array) -> void:
	name = "BaseStations"
	_base = p_base
	_rig = p_base.rig
	def = p_def
	var stage: int = 1
	if GameManager.is_running():
		stage = GameManager.session.state.base.stage
	var look: String = BaseModels.look_id(stage)
	map_table = _prop(BaseLayout.MAP_TABLE, "map_table_" + look, FALLBACK_TABLE, p_walls)
	tool_stand = _prop(BaseLayout.TOOL_STAND, "tool_stand_base", FALLBACK_STAND, p_walls)
	if BaseLayout.has(def, BaseLayout.TELEPORTER):
		var at: Vector2 = BaseLayout.center(def, BaseLayout.TELEPORTER)
		var yaw: float = _yaw_to_room(
			at, BaseLayout.station_room_center(def, BaseLayout.TELEPORTER)
		)
		teleporter = TeleporterStation.new()
		add_child(teleporter)
		teleporter.build(at, BaseWorld.PAD_RADIUS, look, yaw)
		var fwd: Vector2 = Vector2(-sin(yaw), -cos(yaw))
		arrival_pos = at + fwd * ARRIVAL_DIST
		arrival_yaw = yaw
	if BaseLayout.has(def, BaseLayout.GYM):
		gym = GymStation.new()
		add_child(gym)
		gym.build(
			BaseLayout.rect_m(def, BaseLayout.GYM), look, p_walls, _base, _rig, _base.report_body
		)
		gym.control.notice.connect(func(key: String) -> void: notice.emit(key))
	var fuse_at: Rect2 = BaseLight.fuse_rect(def)
	if fuse_at.has_area():
		fuse_box = FuseBox.new()
		add_child(fuse_box)
		fuse_box.build(fuse_at.get_center(), _bulb_owned())
	_build_hand(p_walls)
	casino = CasinoStation.new()
	add_child(casino)
	casino.setup(def)


## Hand-Stationen, Arbeit und Umrüst-Moment aufstellen.
func _build_hand(p_walls: PackedFloat32Array) -> void:
	hand = HandStationsView.new()
	add_child(hand)
	hand.setup(p_walls)
	work = HandWorkControl.new()
	add_child(work)
	work.setup(hand, _base.report_body)
	work.notice.connect(func(key: String) -> void: notice.emit(key))
	cinematic = UpgradeCinematic.new()
	add_child(cinematic)
	cinematic.setup(hand, _rig)


## Abschied: eine laufende Gym-Einheit, Handarbeit oder Kamerafahrt endet (Szene wird freigegeben).
func leave() -> void:
	if gym != null and gym.control.using():
		gym.control.stop()
	if work != null:
		work.stop()
	if cinematic != null:
		cinematic.finish()


## Läuft gerade eine Einheit am Gym-Gerät?
func gym_using() -> bool:
	return gym != null and gym.control.using()


## Arbeitet der Spieler an einer Hand-Station oder läuft die Umrüst-Kamerafahrt?
func hand_busy() -> bool:
	return (work != null and work.using()) or (cinematic != null and cinematic.active)


func _process(delta: float) -> void:
	_probe_acc += delta
	if _probe_acc >= PROBE_INTERVAL:
		_probe_acc = 0.0
		probe()
	if teleporter != null:
		teleporter.set_charge(_base.pad_charge())
	if not _hinted and _base.input_enabled:
		_hint_t += delta
		if _hint_t >= BULB_HINT_DELAY_S:
			_hinted = true
			if GameManager.is_running() and not _bulb_owned():
				notice.emit("BASE_NOTICE_BULB_HINT")


# --- Blick ----------------------------------------------------------------------------------


## Kandidat und Hinweis neu bestimmen.
func probe() -> void:
	target = find_target()
	var p: Interaction.Prompt = Interaction.Prompt.new()
	if GameManager.is_running() and _base.input_enabled and not GameManager.session.is_finished():
		var s: GameSession = GameManager.session
		var me: PlayerState = s.state.player(GameManager.local_player())
		p = Interaction.resolve(s.defs, s.eco, s.concession(), s.state, me, target)
	if not p.same_as(prompt):
		prompt = p
	if fuse_box != null:
		fuse_box.set_done(_bulb_owned())


## Die nächste Station auf dem Blickstrahl (keine, solange die Eingabe aus ist oder geübt wird).
func find_target() -> Interaction.Target:
	var none: Interaction.Target = Interaction.Target.new()
	if not GameManager.is_running() or not _base.input_enabled or gym_using() or hand_busy():
		return none
	var r: Array[Vector3] = _rig.ray(_rig.aim_screen_position())
	var from: Vector3 = r[0]
	var dir: Vector3 = r[1].normalized()
	var cands: Array[Interaction.Target] = []
	_station_target(map_table, BaseLayout.MAP_TABLE, from, dir, cands)
	_station_target(tool_stand, BaseLayout.TOOL_STAND, from, dir, cands)
	_station_target(teleporter, BaseLayout.TELEPORTER, from, dir, cands)
	_station_target(fuse_box, BaseLight.FUSE_BOX, from, dir, cands)
	if gym != null:
		var gt: Interaction.Target = gym.control.target_at(from, dir)
		if gt != null:
			cands.append(gt)
	if casino != null:
		cands.append_array(casino.targets(from, dir, REACH_VIEW))
	cands.append_array(
		RoomDoorPicker.targets(def, GameManager.session.state, from, dir, REACH_VIEW)
	)
	if hand != null:
		var ht: Interaction.Target = hand.target_at(from, dir)
		if ht != null:
			cands.append(ht)
	_chute_target(from, dir, cands)
	return Interaction.nearest(cands)


## Der Schacht (festes Werksteil): der Blick trifft eine Kugel um seine Mitte.
func _chute_target(from: Vector3, dir: Vector3, cands: Array[Interaction.Target]) -> void:
	var w: FactoryWorks = GameManager.session.state.works
	if w == null:
		return
	for id: int in w.chute_ids():
		var c: Vector2 = w.part_center(id)
		var t: float = Interaction.ray_sphere(
			from, dir, Vector3(c.x, CHUTE_LIFT, c.y), CHUTE_RADIUS
		)
		if t < 0.0 or t > REACH_VIEW:
			continue
		var tg: Interaction.Target = Interaction.Target.of(Interaction.Kind.WORKS_PART, t)
		tg.id = str(id)
		tg.name_key = "PART_CHUTE_NAME"
		tg.good = "log"
		cands.append(tg)


func _station_target(
	node: Node3D, id: String, from: Vector3, dir: Vector3, cands: Array[Interaction.Target]
) -> void:
	if node == null:
		return
	var t: float = -1.0
	if node is BaseProp:
		t = (node as BaseProp).ray_hit(from, dir, REACH_VIEW)
	elif node is TeleporterStation:
		t = (node as TeleporterStation).ray_hit(from, dir, REACH_VIEW)
	elif node is FuseBox:
		t = (node as FuseBox).ray_hit(from, dir, REACH_VIEW)
	if t < 0.0:
		return
	var c: Interaction.Target = Interaction.Target.of(Interaction.Kind.BASE_STATION, t)
	c.id = id
	c.name_key = NAME_KEYS.get(id, "")
	if id == BaseLayout.TELEPORTER and GameManager.is_running():
		var st: GameState = GameManager.session.state
		var w: DefsWorlds.WorldEntry = GameManager.session.defs.get_world(
			MapTable.destination(st, _base.destination)
		)
		c.status_key = w.name_key if w != null else ""
	cands.append(c)


# --- Taste E --------------------------------------------------------------------------------


## E gedrückt: Aktion des Hinweises (Fenster öffnen, Gerät benutzen); an einem Gerät beendet E die
## Einheit. true, wenn etwas geschah.
func press() -> bool:
	if gym_using():
		gym.control.stop(true)
		return true
	if work != null and work.using():
		work.stop()
		return true
	if cinematic != null and cinematic.active:
		return false
	if not GameManager.is_running() or GameManager.session.is_finished():
		return false
	# Frische Körperlage für die Nähe-Prüfungen des Kerns (Laden), dann der Hinweis.
	_base.report_body()
	probe()
	var ok: bool = false
	match prompt.action:
		Interaction.Action.MAP_OPEN:
			map_requested.emit()
			ok = true
		Interaction.Action.SHOP_OPEN:
			shop_requested.emit()
			ok = true
		Interaction.Action.CASINO_PLAY:
			casino_requested.emit(target.id)
			ok = true
		Interaction.Action.ROOM_UNLOCK:
			ok = _room_unlock(target.id)
		Interaction.Action.BULB_SWAP:
			ok = _bulb_swap()
		Interaction.Action.GYM_USE:
			ok = gym.control.start(target.id)
			probe()
		Interaction.Action.HAND_WORK:
			ok = work.start(target.id)
			probe()
		Interaction.Action.HAND_BUY:
			ok = _hand_command(Interaction.command(prompt, target))
		Interaction.Action.WORKS_TAKE:
			ok = GameManager.submit(Interaction.command(prompt, target)).ok
			probe()
	return ok


## F gedrückt: die zweite Aktion des Hinweises (Station umrüsten). true, wenn etwas geschah.
func press_alt() -> bool:
	if hand_busy() or not GameManager.is_running() or GameManager.session.is_finished():
		return false
	_base.report_body()
	probe()
	if prompt.alt_action != Interaction.Action.HAND_UPGRADE:
		return false
	var id: String = target.id
	if not _hand_command(Interaction.alt_command(prompt, target)):
		return false
	cinematic.play(id)
	return true


## E an einer geschlossenen Raumtür [param door_id]: Raum dahinter freischalten; bei Ablehnung
## eine Meldung.
func _room_unlock(door_id: String) -> bool:
	var door: DefsBase.DoorDef = RoomDoors.find(def, door_id)
	var room: DefsBase.RoomDef = (
		RoomDoors.closed_room(def, GameManager.session.state, door) if door != null else null
	)
	if room == null:
		return false
	var r: CommandResult = GameManager.submit(GameCommand.room_unlock(room.id))
	if not r.ok:
		notice.emit("ROOM_NOTICE_" + r.reason.to_upper())
		return false
	AudioManager.play(AudioCues.BUY)
	casino.refresh()
	probe()
	return true


## E am Sicherungskasten: Leuchtmittel tauschen (Befehl `base_bulb`); bei Ablehnung eine Meldung.
func _bulb_swap() -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.base_bulb())
	if not r.ok:
		notice.emit("BASE_NOTICE_" + r.reason.to_upper())
		return false
	AudioManager.play(AudioCues.BUY)
	notice.emit("BASE_NOTICE_BULB_DONE")
	if fuse_box != null:
		fuse_box.set_done(true)
	probe()
	return true


func _bulb_owned() -> bool:
	return GameManager.is_running() and BaseLight.owned(GameManager.session.state)


## Kauf oder Umbau als Befehl an den Kern; bei Ablehnung eine Meldung. true bei Erfolg.
func _hand_command(cmd: Dictionary) -> bool:
	if cmd.is_empty():
		return false
	var r: CommandResult = GameManager.submit(cmd)
	if not r.ok:
		notice.emit(HAND_REASON_KEYS.get(r.reason, "HAND_NOTICE_REFUSED"))
		return false
	if cmd["type"] == GameCommand.STATION_PLACE:
		AudioManager.play(AudioCues.BUY)
		hand.sync()
	probe()
	return true


func _unhandled_input(event: InputEvent) -> void:
	if not _base.input_enabled and not gym_using() and not hand_busy():
		return
	if InputMap.has_action("interact") and event.is_action_pressed("interact", false, true):
		if press():
			get_viewport().set_input_as_handled()
	elif (
		InputMap.has_action("event_action") and event.is_action_pressed("event_action", false, true)
	):
		if press_alt():
			get_viewport().set_input_as_handled()


# --- Aufstellen -----------------------------------------------------------------------------


func _prop(id: String, model: String, fallback: Vector3, walls: PackedFloat32Array) -> BaseProp:
	if not BaseLayout.has(def, id):
		return null
	var at: Vector2 = BaseLayout.center(def, id)
	var prop: BaseProp = BaseProp.new()
	add_child(prop)
	prop.build(
		id, model, at, _yaw_to_room(at, BaseLayout.station_room_center(def, id)), fallback, walls
	)
	return prop


## Drehung (rad), mit der die Front (−Z) eines Modells an [param at] zur Raummitte zeigt.
func _yaw_to_room(at: Vector2, center: Vector2) -> float:
	var d: Vector2 = center - at
	if d.length() < 0.01:
		return 0.0
	return atan2(-d.x, -d.y)
