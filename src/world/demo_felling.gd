class_name DemoFelling
extends RefCounted
## Effekte vorführen, ohne den Spielstand zu ändern (Benchmark, `EgoBenchmark`); ausgelagert aus
## [GameWorld] (Dateigrenze).


## Die nächsten stehenden Bäume vor der Kamera kippen, dazu Späne und ein Tier.
static func run(world: GameWorld) -> void:
	var free_slots: int = FellingEffects.MAX_FALLING - world.effects.falling_count()
	if free_slots <= 0:
		return
	var eye: Vector3 = world.rig.camera().global_position
	var fwd: Vector3 = world.rig.forward()
	var cands: Array[ForestCells.TreeInfo] = []
	for t: ForestCells.TreeInfo in world.renderer.streamer.standing_near(eye, 60.0, 200):
		var d: Vector3 = world.renderer.streamer.local_of(t) - eye
		if Vector3(d.x, 0.0, d.z).normalized().dot(fwd) > 0.7:
			cands.append(t)
	cands.shuffle()
	for i: int in mini(free_slots, cands.size()):
		var t: ForestCells.TreeInfo = cands[i]
		var pos: Vector3 = world.renderer.streamer.local_of(t)
		var dir: Vector3 = Vector3(pos.x - eye.x, 0.0, pos.z - eye.z).normalized()
		world.effects.fall_tree(
			world.renderer.streamer.fall_mesh(t, eye),
			world.renderer.streamer.leaf_tint(t),
			pos,
			world.renderer.streamer.tree_basis(t),
			dir.rotated(Vector3.UP, 0.9),
			ForestCells.TREE_HEIGHT * t.height_scale()
		)
		world.effects.chips(pos + Vector3.UP, eye - pos)
	if world.animals.alive_count() < 2:
		world.animals.spawn(eye, fwd, world.renderer.front_radius + 1.2)
