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


func _with_trees() -> OutsideView:
	var v: OutsideView = OutsideView.new()
	v.with_trees = true
	_anchor.add_child(v)
	return v


func test_attach_builds_grass_slope_under_anchor() -> void:
	var v: OutsideView = OutsideView.attach(_anchor, &"abend", 24.0)
	assert_eq(v.get_parent(), _anchor)
	assert_eq(v.mood, &"abend")
	assert_gt(v.grass_count(), 500)
	assert_eq(v.tree_count(), 0, "Bäume sind standardmäßig aus")
	assert_eq(v.liana_count(), 0)
	assert_eq(v.mid_count(), 0)
	assert_not_null(v.sky)
	assert_not_null(v.ground)


func test_slope_falls_away_below_sill() -> void:
	var v: OutsideView = OutsideView.attach(_anchor)
	assert_lt(v.slope_y(0.0), 0.9, "unter der Brüstung")
	var prev: float = v.slope_y(0.0)
	for d: float in [5.0, 20.0, 30.0, 60.0, 100.0]:
		assert_lt(v.slope_y(d), prev)
		prev = v.slope_y(d)
	assert_almost_eq(v.slope_y(100.0), v.ground_y, 0.01)


func test_optional_trees_stand_in_near_zone() -> void:
	var v: OutsideView = _with_trees()
	assert_gt(v.tree_count(), 5)
	assert_gt(v.liana_count(), 1)
	assert_gt(v.mid_count(), 10)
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
	v.set_variant(&"a")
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
	var v: OutsideView = _with_trees()
	v.set_mood(&"morgen")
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
	for g: MultiMeshInstance3D in v.get_children().filter(
		func(n: Node) -> bool: return n is MultiMeshInstance3D
	):
		assert_eq(g.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	for mmi: MultiMeshInstance3D in v.layers:
		assert_eq(mmi.cast_shadow, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)


func test_variant_switch() -> void:
	var v: OutsideView = OutsideView.attach(_anchor)
	assert_eq(v.variant, &"b", "Variante B ist Standard")
	assert_true(v.cylinder.visible)
	assert_true(v.set_variant(&"a"))
	assert_false(v.cylinder.visible)
	assert_false(v.set_variant(&"c"))
	assert_eq(v.variant, &"a")


func test_variant_b_has_no_blender_sphere_mountains() -> void:
	var v: OutsideView = OutsideView.attach(_anchor)
	var mat: ShaderMaterial = v.sky.material_override as ShaderMaterial
	var no_pano: Texture2D = mat.get_shader_parameter("pano") as Texture2D
	assert_null(no_pano, "Variante B: nur Verlauf als Himmel")
	v.set_variant(&"a")
	mat = v.sky.material_override as ShaderMaterial
	var pano: Texture2D = mat.get_shader_parameter("pano") as Texture2D
	assert_not_null(pano)


func test_view_stays_free_with_optional_trees() -> void:
	var v: OutsideView = _with_trees()
	var tall: int = 0
	for li: int in v.layers.size():
		if not String(v.layers[li].name).begins_with("Baum"):
			continue
		for i: int in v.layers[li].multimesh.instance_count:
			if v.instance_transform(li, i).basis.get_scale().y > 1.5:
				tall += 1
	assert_between(tall, 2, 4)


func test_haze_brightens_with_depth() -> void:
	var v: OutsideView = _with_trees()
	var near_c: Color = Color.BLACK
	var far_c: Color = Color.BLACK
	for li: int in v.layers.size():
		var n: String = String(v.layers[li].name)
		if n.begins_with("Fern_tree_canopy_a"):
			far_c = v.instance_tint(li, 0)
		elif n.begins_with("Baum_tree_canopy_a"):
			near_c = v.instance_tint(li, 0)
	assert_gt(far_c.b / maxf(far_c.g, 0.001), 0.0)
	assert_ne(near_c, far_c)


func test_cylinder_covers_view_angle_of_window_band() -> void:
	for w: float in [5.0, 7.0, 9.0, 24.0]:
		var n: int = OutsideView.cylinder_segments(w)
		assert_eq(n % 2, 1, "ungerade Stückzahl bei %s m" % w)
		var half: float = rad_to_deg(
			atan((w * 0.5 + OutsideView.VIEW_SIDE_M) / OutsideView.VIEW_NEAR_M)
		)
		var arc: float = OutsideView.cylinder_arc_deg(w)
		assert_true(arc * 0.5 >= minf(half, arc * 0.5), "Bogen deckt %s m" % w)
		assert_gt(arc, 85.0)


func test_cylinder_mesh_tiles_mirrored_without_seam() -> void:
	var v: OutsideView = OutsideView.attach(_anchor, &"morgen", 9.0)
	var arrays: Array = v.cylinder.mesh.surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV] as PackedVector2Array
	var col: PackedColorArray = arrays[Mesh.ARRAY_COLOR] as PackedColorArray
	var lo: float = 9.0
	var hi: float = -9.0
	for p: Vector2 in uv:
		lo = minf(lo, p.x)
		hi = maxf(hi, p.x)
	assert_almost_eq(lo, OutsideView.CYL_U0, 0.0001)
	assert_almost_eq(hi, OutsideView.CYL_U1, 0.0001)
	# Nur die äußersten Enden blenden aus: der mittlere Bereich ist voll deckend.
	var opaque: int = 0
	for c: Color in col:
		if c.a > 0.99:
			opaque += 1
	assert_gt(float(opaque), float(col.size()) * 0.5)
