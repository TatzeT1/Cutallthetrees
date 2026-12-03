class_name ScreenshotPlace
extends RefCounted
## Fabrik-Umbau Paket C: Screenshot-Zustände des Platzier-Modus für gekaufte Fahrzeuge
## ([VehiclePlacer]), gereicht über `--hand=platz:<modell>[:bad]` an [ScreenshotHand]:
## - `platz:pickup`      Ghost des Pick-ups auf freier Fläche vor dem Spieler (grün),
## - `platz:pickup:bad`  Ghost auf dem Wachturm (rot, Meldung „Platz belegt“).

## Standort des Spielers, freie Zielstelle und belegte Zielstelle (Wachturm), Welt-x/z.
const STAND_AT: Vector2 = Vector2(2.0, 4.0)
## Standort für den roten Ghost (nah genug am Wachturm, sonst „zu weit“).
const STAND_BAD_AT: Vector2 = Vector2(10.0, -8.0)
const FREE_AT: Vector2 = Vector2(2.0, -9.0)
const TOWER_AT: Vector2 = Vector2(14.0, -26.0)


## Spielstand vor dem Start: das Modell gehört dem Konzern (steht am Heimatplatz).
static func prepare_state(arg: String, st: GameState) -> void:
	DebugTools.give_vehicle(GameManager.defs, st, arg.get_slice(":", 0))


static func setup(arg: String, world: GameWorld) -> bool:
	var model: String = arg.get_slice(":", 0)
	var bad: bool = arg.get_slice(":", 1) == "bad"
	var placer: VehiclePlacer = world.fleet.placer
	if placer == null:
		push_error("SCREENSHOT: --hand=platz: Platzierer fehlt")
		return false
	world.sync(true)
	var stand: Vector2 = STAND_BAD_AT if bad else STAND_AT
	world.teleport(stand.x, stand.y, 0.0)
	var target: Vector2 = TOWER_AT if bad else FREE_AT
	var cam: Vector3 = world.rig.camera().global_position
	var t: Vector3 = world.origin.to_local(target.x, 1.0, target.y)
	var d: Vector3 = t - cam
	world.rig.set_look(atan2(-d.x, -d.z), deg_to_rad(-10.0))
	placer.aim_override = target
	if not placer.begin(model):
		push_error("SCREENSHOT: --hand=platz:%s: Platzieren nicht möglich" % model)
		return false
	placer.ghost.visible = true
	placer.yaw = world.rig.yaw
	placer.update_now()
	if bad:
		world.fleet.notice.emit(VehiclePlaceCheck.reason_key(placer.last_verdict), "")
	return true
