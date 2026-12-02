extends SceneTree
## Prüft die Platzierung der Natur-Teile aus Paket W2 (Felsbögen, Baumstamm-Brücken, Würgefeigen,
## Mangroven, Faultiere) gegen die Blender-Karte und gibt Orte für die Screenshot-Zustände aus.
## Aufruf: godot --headless -s res://tools/nature_probe.gd


func _init() -> void:
	var map: TerrainMap = TerrainMap.shared()
	if map == null:
		print("keine Karte")
		quit(1)
		return
	var t: Terrain = Terrain.shared(20261128)
	var t0: int = Time.get_ticks_msec()
	var jp: JungleProps = JungleProps.of(t)
	print("Platzierung: ", Time.get_ticks_msec() - t0, " ms")
	var c: Dictionary[String, int] = jp.counts()
	for k: String in c:
		print("  ", k, " ", c[k])
	for model: String in [
		"rock_arch_a",
		"rock_arch_b",
		"log_bridge",
		"strangler_fig",
		"mangrove_roots",
		"sloth_hanging"
	]:
		var n: int = 0
		for p: JungleProps.Prop in jp.props:
			if p.model == model and n < 6:
				print(
					model,
					" x=",
					snappedf(p.x, 0.1),
					" z=",
					snappedf(p.z, 0.1),
					" y=",
					snappedf(p.y, 0.1),
					" yaw=",
					snappedf(p.yaw, 0.01),
					" r=",
					snappedf(Vector2(p.x, p.z).length(), 1.0)
				)
				n += 1
	quit(0)
