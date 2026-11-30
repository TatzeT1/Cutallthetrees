extends GutTest
## Fäll-Effekte, Werkzeug in der Hand und fliehende Tiere (M3 Teil C) als einzelne Nodes.

var map: AssetMap


func before_all() -> void:
	map = AssetMap.shared()


func _tree_mesh() -> Mesh:
	return AssetMeshes.mesh_for("tree_canopy_a_mid", map)


func test_tree_falls_bounces_and_vanishes() -> void:
	var fx: FellingEffects = FellingEffects.new()
	add_child_autofree(fx)
	var basis: Basis = Basis(Vector3.UP, 0.4).scaled(Vector3(1.1, 1.2, 1.1))
	assert_true(
		fx.fall_tree(_tree_mesh(), Color.GREEN, Vector3(5, 0, 3), basis, Vector3.RIGHT, 14.0)
	)
	assert_eq(fx.falling_count(), 1)
	assert_almost_eq(fx.oldest_fall_time(), 0.0, 1e-9)
	watch_signals(fx)
	fx.seek(FallMotion.IMPACT * 0.5)
	var pivot: Node3D = null
	for n: Node in fx.get_children():
		if n.name.begins_with("Falling"):
			pivot = n as Node3D
	var up: Vector3 = pivot.basis.y.normalized()
	assert_gt(up.x, 0.05, "kippt in Fallrichtung")
	assert_almost_eq(up.z, 0.0, 1e-4, "nur um die Kippachse")
	gut.simulate(fx, 12, 0.05)
	assert_signal_emitted(fx, "impact")
	var params: Array = get_signal_parameters(fx, "impact")
	var hit: Vector3 = params[0]
	assert_gt(hit.x, 5.0, "Staub dort, wo die Krone aufschlägt")
	var expect: Vector3 = Vector3(5, 0, 3) + Vector3.RIGHT * 14.0 * FellingEffects.IMPACT_REACH
	assert_almost_eq(hit, expect, Vector3.ONE * 1e-3, "Skalierung nicht doppelt")
	gut.simulate(fx, 40, 0.05)
	assert_eq(fx.falling_count(), 0, "verschwindet")
	assert_eq(fx.oldest_fall_time(), -1.0)


func test_falling_is_capped_and_cleared() -> void:
	var fx: FellingEffects = FellingEffects.new()
	add_child_autofree(fx)
	for i: int in FellingEffects.MAX_FALLING:
		assert_true(
			fx.fall_tree(_tree_mesh(), Color.GREEN, Vector3(i, 0, 0), Basis(), Vector3.BACK, 12.0)
		)
	assert_false(fx.fall_tree(_tree_mesh(), Color.GREEN, Vector3.ZERO, Basis(), Vector3.BACK, 12.0))
	assert_false(fx.fall_tree(null, Color.GREEN, Vector3.ZERO, Basis(), Vector3.BACK, 12.0))
	fx.clear()
	assert_eq(fx.falling_count(), 0)


func test_chips_and_dust_emit_from_pools() -> void:
	var fx: FellingEffects = FellingEffects.new()
	add_child_autofree(fx)
	fx.chips(Vector3(1, 1, 1), Vector3.BACK)
	fx.chips(Vector3(1, 1, 1), Vector3.BACK, 30.0)
	fx.dust(Vector3(2, 0, 2))
	fx.dust(Vector3(2, 0, 2), 40.0, true)
	var emitting: int = 0
	var big: float = 0.0
	for n: Node in fx.get_children():
		var p: CPUParticles3D = n as CPUParticles3D
		if p != null and p.emitting:
			emitting += 1
			big = maxf(big, p.scale_amount_max)
	assert_eq(emitting, 4, "Späne und Staub aus den Pools")
	assert_gt(big, 20.0, "aus der Höhe in Bildgröße")
	fx.clear()


func test_held_tool_levels_swing_and_wobble() -> void:
	var tool: HeldTool = HeldTool.new()
	add_child_autofree(tool)
	assert_eq(String(tool.name), "Tool")
	assert_eq(tool.level, 0)
	assert_not_null(tool.find_child("Head", true, false), "Axtkopf eigenes Teil")
	tool.swing()
	assert_true(tool.is_swinging())
	var rest: Basis = Basis.from_euler(HeldTool.REST_ROTATION)
	tool.advance(ToolSwing.AXE_HIT - 0.01, 0.0, 0.0)
	assert_false(tool.basis.is_equal_approx(rest), "Schlag bewegt die Axt")
	tool.advance(0.05, 0.0, 0.0)
	assert_ne(tool.wobble_angle(), 0.0, "stumpfe Axt: Kopf schlackert")
	tool.advance(1.0, 0.0, 0.0)
	assert_false(tool.is_swinging())
	tool.set_level(2)
	tool.swing()
	tool.advance(0.3, 0.0, 0.0)
	assert_eq(tool.wobble_angle(), 0.0, "Stahlaxt sitzt fest")
	tool.set_level(3)
	assert_eq(tool.style, ToolSwing.Style.SAW)
	assert_not_null(tool.find_child("Saw", true, false), "Motorsäge")
	# M5.5b: eigene Motorsäge, beim Sägen läuft „Cut“, sonst „Idle“.
	var saw_ap: AnimationPlayer = (
		tool.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	)
	tool.advance(0.01, 0.0, 0.0)
	assert_eq(saw_ap.current_animation, "Idle")
	tool.swing()
	tool.advance(0.01, 0.0, 0.0)
	assert_eq(saw_ap.current_animation, "Cut", "Kette läuft beim Sägen")
	tool.set_level(99)
	assert_eq(tool.level, ToolModels.LEVELS - 1, "begrenzt")
	tool.seek_swing(ToolSwing.SAW_DURATION * 0.5)
	assert_lt(tool.position.z, HeldTool.SAW_POSITION.z, "Säge drückt nach vorn")


func test_tool_models_are_low_poly() -> void:
	for l: int in 3:
		var tris: int = AssetMeshes.triangle_count(ToolModels.axe_handle(l))
		tris += AssetMeshes.triangle_count(ToolModels.axe_head(l))
		assert_between(tris, 40, 1500, "Axt %d" % l)
	assert_between(AssetMeshes.triangle_count(ToolModels.chainsaw()), 40, 1500)
	assert_true(ToolModels.is_saw(3))
	assert_false(ToolModels.is_saw(0))


func test_animals_flee_with_animation_and_despawn() -> void:
	var animals: FleeingAnimals = FleeingAnimals.new()
	add_child_autofree(animals)
	assert_true(animals.notice_felling(Vector3.ZERO, Vector3.FORWARD, 30.0), "erstes Fällen")
	assert_eq(animals.alive_count(), 1)
	assert_false(animals.notice_felling(Vector3.ZERO, Vector3.FORWARD, 30.0), "Pause dazwischen")
	var node: Node3D = null
	for n: Node in animals.get_children():
		node = n as Node3D
	var ap: AnimationPlayer = node.find_children("*", "AnimationPlayer", true, false)[0]
	assert_true(ap.is_playing(), "Galopp läuft")
	assert_eq(ap.get_animation(ap.current_animation).loop_mode, Animation.LOOP_LINEAR)
	var start: Vector3 = node.position
	assert_almost_eq(Vector2(start.x, start.z).length(), 30.0 + FleePath.EDGE_OFFSET, 0.01)
	assert_lt(start.z, 0.0, "vor dem Spieler")
	gut.simulate(animals, 10, 0.1)
	assert_gt(Vector2(node.position.x, node.position.z).length(), 30.0 + FleePath.EDGE_OFFSET)
	assert_between(node.scale.x, 0.05, 2.0, "auf Zielhöhe normiert")
	gut.simulate(animals, 60, 0.1)
	assert_eq(animals.alive_count(), 0, "im Wald verschwunden")
	assert_true(animals.spawn(Vector3.ZERO, Vector3.FORWARD, 20.0))
	animals.seek(1.0)
	animals.clear()
	assert_eq(animals.alive_count(), 0)
