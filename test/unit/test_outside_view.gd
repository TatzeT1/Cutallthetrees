extends GutTest
## Fensteraussicht (`OutsideView`): Stimmungen, Aufbau am Anker, Sichtbarkeit, Texturen.

var _anchor: Node3D = null


func before_each() -> void:
	_anchor = Node3D.new()
	_anchor.name = "outside_anchor"
	add_child_autofree(_anchor)


func test_moods_listed() -> void:
	assert_eq(OutsideView.MOODS.size(), 3)
	for m: StringName in [&"morgen", &"gewitter", &"abend"]:
		assert_true(OutsideView.MOODS.has(m), String(m))


func test_panorama_files_exist() -> void:
	for m: StringName in OutsideView.MOODS:
		var path: String = OutsideView.PANO_DIR % String(m)
		assert_true(ResourceLoader.exists(path), path)


func test_attach_builds_layers_under_anchor() -> void:
	var v: OutsideView = OutsideView.attach(_anchor, &"abend", 24.0)
	assert_eq(v.get_parent(), _anchor)
	assert_eq(v.mood, &"abend")
	assert_gt(v.tree_count(), 10)
	assert_gt(v.plant_count(), 10)
	assert_gt(v.liana_count(), 1)
	assert_gt(v.mid_count(), 10)
	assert_not_null(v.sky)
	assert_not_null(v.ground)


func test_trees_stand_in_near_zone() -> void:
	var v: OutsideView = OutsideView.attach(_anchor)
	var depth_min: float = INF
	var depth_max: float = -INF
	for li: int in v.layers.size():
		if not String(v.layers[li].name).begins_with("Baum"):
			continue
		for i: int in v.layers[li].multimesh.instance_count:
			var o: Vector3 = v.instance_transform(li, i).origin
			depth_min = minf(depth_min, -o.z)
			depth_max = maxf(depth_max, -o.z)
			assert_lte(absf(o.x), v.width_m * 0.5 + 0.01)
	assert_gte(depth_min, v.near_m - 0.5)
	assert_lte(depth_max, v.far_m + 0.5)


func test_set_mood_switches_texture() -> void:
	var v: OutsideView = OutsideView.attach(_anchor, &"morgen")
	var mat: ShaderMaterial = v.sky.material_override as ShaderMaterial
	var tex_morgen: Texture2D = mat.get_shader_parameter("pano") as Texture2D
	assert_not_null(tex_morgen)
	assert_true(v.set_mood(&"gewitter"))
	assert_eq(v.mood, &"gewitter")
	var tex_gewitter: Texture2D = mat.get_shader_parameter("pano") as Texture2D
	assert_ne(tex_gewitter, tex_morgen)


func test_unknown_mood_rejected() -> void:
	var v: OutsideView = OutsideView.attach(_anchor, &"abend")
	assert_false(v.set_mood(&"nebel"))
	assert_eq(v.mood, &"abend")


func test_mood_tints_instances() -> void:
	var v: OutsideView = OutsideView.attach(_anchor, &"morgen")
	var a: Color = v.instance_tint(0, 0)
	v.set_mood(&"abend")
	var b: Color = v.instance_tint(0, 0)
	assert_ne(a, b)


func test_active_override() -> void:
	var v: OutsideView = OutsideView.attach(_anchor)
	v.set_active(false)
	assert_false(v.visible)
	v.set_active(true)
	assert_true(v.visible)


func test_budget() -> void:
	var v: OutsideView = OutsideView.attach(_anchor)
	assert_lt(v.triangle_count(), 60000)
	for mmi: MultiMeshInstance3D in v.layers:
		assert_eq(mmi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
