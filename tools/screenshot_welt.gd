class_name ScreenshotWelt
extends RefCounted
## Screenshot-Zustände der Welt-Anpassung (Paket B11), gereicht über `--hand=welt:<art>` an
## [ScreenshotHand]:
## - `pad`       Landepad mit Haupt-Annahme und Händler,
## - `annahme`   aufgestellte Welt-Annahme mit Händler (Stelle 1),
## - `verkauf`   Rohverkauf: Stämme auf der Trage, Händler nimmt sie an der Haupt-Annahme,
## - `siedlung`  Siedlung als Kulisse (Hüllen ohne Innenraum, Wachturm).

## Stelle der aufgestellten Annahme im Bild.
const EXTRA_AT: Vector2 = Vector2(16.0, -12.0)
const SETTLEMENT_AT: Vector2 = Vector2(0.0, 200.0)


## Spielstand vor dem Start.
static func prepare_state(arg: String, st: GameState) -> void:
	if arg == "annahme":
		st.run().intakes.append({"id": 1, "x": EXTRA_AT.x, "z": EXTRA_AT.y, "level": 0})
	if arg == "verkauf":
		var me: PlayerState = st.host()
		for _i: int in 4:
			me.logs.append(HandLogs.code(0, false))


static func setup(arg: String, world: GameWorld) -> bool:
	world.auto_logs = false
	world.sync(true)
	var site: WorldSiteView = world.logs.site
	if site == null:
		push_error("SCREENSHOT: --hand=welt: keine Welt-Bauten (Röhre aus)")
		return false
	site.sync_now()
	var d: Defs = GameManager.defs
	match arg:
		"pad":
			var pad: Vector2 = d.tube.pad_at
			world.teleport(pad.x + 9.0, pad.y + 9.5, 0.0)
			_aim(world, (pad + d.tube.main_at) * 0.5, 1.0)
			return true
		"annahme":
			_stand_before(world, EXTRA_AT, 7.0)
			_aim(world, EXTRA_AT, 1.3)
			return true
		"verkauf":
			var m: Vector2 = d.tube.main_at
			_stand_before(world, m, 5.0)
			_aim(world, m, 1.3)
			var f: Node3D = site.figures.get(WorldIntakes.MAIN_ID) as Node3D
			if f != null and site.act(f, "take_logs"):
				var ap: AnimationPlayer = VehicleModels.player_of(f)
				ap.seek(0.5 * ap.current_animation_length, true)
				ap.pause()
			return true
		"siedlung":
			world.teleport(SETTLEMENT_AT.x + 6.0, SETTLEMENT_AT.y - 32.0, 0.0)
			_aim(world, SETTLEMENT_AT, 4.0)
			return true
	push_error("SCREENSHOT: unbekanntes --hand=welt:%s" % arg)
	return false


## Spieler [param dist] m vor der Annahme [param at], auf der Seite des Landepads, leicht seitlich.
static func _stand_before(world: GameWorld, at: Vector2, dist: float) -> void:
	var f: Vector2 = (GameManager.defs.tube.pad_at - at).normalized()
	var right: Vector2 = Vector2(-f.y, f.x)
	var from: Vector2 = at + f * dist + right * 1.6
	world.teleport(from.x, from.y, 0.0)


static func _aim(world: GameWorld, target: Vector2, y: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var t: Vector3 = world.origin.to_local(target.x, y, target.y)
	var dv: Vector3 = t - cam
	world.rig.set_look(atan2(-dv.x, -dv.z), atan2(dv.y, Vector2(dv.x, dv.z).length()))
