class_name ScreenshotVehicle
extends RefCounted
## Screenshot-Zustände im Fahrzeug (Playtest-Runde 2, Paket A: Verfolgerkamera), ausgelagert aus
## `tools/screenshot.gd` (Dateigrenze). Das Argument `--vehicle=<id>[:<option>…]` trägt nach der
## Fahrzeug-ID durch Doppelpunkte getrennte Optionen:
##   cockpit        Cockpitrahmen statt Verfolgerkamera (Taste V)
##   speed=<m/s>    Fahrt (Räder/Ketten drehen, Rotoren unter Last)
##   steer=<-1..1>  Lenkeinschlag (Vorderräder, Lenkrad)
##   turn=<rad/s>   Drehrate (Flügler legen sich in die Kurve)
##   orbit=<grad>   Kamera um so viel um das Fahrzeug gedreht (wie rechte Maustaste)
##   zoom=<faktor>  Abstand der Verfolgerkamera
##   pitch=<grad>   Nicken des Blicks (Höhe der Kamera über dem Fahrzeug)
##   tool           Fahrzeug-Werkzeug kaufen (Zielmarke am Boden sichtbar)
##   hook           Lasthaken des Lasten-Hubschraubers ganz abgesenkt


## Fahrzeug-ID aus dem Argument.
static func vehicle_id(spec: String) -> String:
	return spec.get_slice(":", 0)


## Optionen anwenden, nachdem eingestiegen wurde (das Fahrzeug steht,
## [member PlayerRig.vehicle_frozen]).
static func apply(world: GameWorld, spec: String) -> void:
	var rig: PlayerRig = world.rig
	var vm: VehicleMotion = rig.vehicle
	if vm == null:
		return
	var opts: PackedStringArray = spec.split(":")
	for k: int in range(1, opts.size()):
		var o: String = opts[k]
		var v: float = o.get_slice("=", 1).to_float()
		match o.get_slice("=", 0):
			"cockpit":
				if rig.chase_on:
					rig.toggle_view()
			"speed":
				vm.speed = v
				vm.vel = vm.forward() * v
				vm.throttle = clampf(absf(v) / maxf(vm.v_max(), 1e-3), 0.0, 1.0)
			"steer":
				vm.steer = clampf(v, -1.0, 1.0)
			"turn":
				vm.turn_rate = v
			"orbit":
				rig.chase.orbiting = true
				rig.chase.orbit_yaw = deg_to_rad(v)
			"zoom":
				rig.chase.zoom = clampf(v, ChaseCam.ZOOM_MIN, ChaseCam.ZOOM_MAX)
			"pitch":
				rig.set_look(rig.yaw, deg_to_rad(v))
			"hook":
				if rig.driven != null:
					rig.driven.hook_down()
			"tool":
				pass  # M5.8: Fahrzeug-Werkzeuge arbeiten ab Kauf (kein Freischalt-Upgrade mehr).
	rig.update_vehicle_view(0.0)
