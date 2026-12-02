extends GutTest
## Asset-Schicht (M3 Teil B): data/asset_map.json, Loader/Validator (AssetMap) und
## Mesh-Aufbau (AssetMeshes): Pfade existieren, Budgets, Normierung, Fehlerfälle.

var map: AssetMap


func before_all() -> void:
	map = AssetMap.load_file()


func _valid_dict() -> Dictionary:
	return {
		"version": 1,
		"palette": {"g": "#33aa33", "white": "#ffffff"},
		"roles":
		{
			"t":
			{
				"model": "res://assets/vendor/kenney_nature/tree_fat.glb",
				"mode": "baked",
				"height_m": 12.0,
				"width_m": 6.0,
				"max_triangles": 60,
				"recolor": {"leafs": "white"},
				"sway": 0.3,
			},
			"a":
			{
				"model": "res://assets/vendor/quaternius_animals/Fox.gltf",
				"mode": "scene",
				"max_triangles": 2500,
				"animation": "Gallop",
			},
		},
		"tree_variants":
		[{"id": "a", "near": "t", "mid": "t", "far": "t", "weight": 1.0, "stretch": [1, 1]}],
		"leaf_tints": ["g"],
		"bloom_tints": ["g"],
		"stumps": ["t"],
		"undergrowth": [{"role": "t", "weight": 1.0}],
		"clump_crowns": [{"role": "t", "weight": 1.0}],
		"fleeing_animals": [{"role": "a", "weight": 1.0, "speed_mps": 6.0}],
	}


func test_real_file_is_valid() -> void:
	assert_true(map.is_valid(), "Fehler: %s" % [map.errors])
	assert_gt(map.tree_variants.size(), 2, "mehrere Baumarten")
	assert_false(map.stumps.is_empty())
	assert_false(map.undergrowth.is_empty())
	assert_false(map.clump_crowns.is_empty())
	assert_same(AssetMap.shared(), AssetMap.shared(), "gemeinsame Instanz")


func test_all_model_paths_exist_and_are_vendor_assets() -> void:
	var paths: PackedStringArray = map.model_paths()
	assert_gt(paths.size(), 10)
	for p: String in paths:
		# Seit M5.5 Teil 4 auch eigene Modelle des Users unter assets/models/.
		assert_true(
			p.begins_with("res://assets/vendor/") or p.begins_with("res://assets/models/"), p
		)
		assert_true(ResourceLoader.exists(p), "fehlt: " + p)


func test_required_roles_present() -> void:
	for r: String in ["log", "vehicle_seaplane", "vehicle_skycrane"]:
		assert_true(map.has_role(r), r)
	for v: AssetMap.TreeVariant in map.tree_variants:
		assert_true(map.has_role(v.near) and map.has_role(v.mid) and map.has_role(v.far), v.id)
		assert_true(v.stretch_min > 0.0 and v.stretch_max >= v.stretch_min)
		assert_eq(map.role(v.far).mode, "baked")
	assert_null(map.role("gibt_es_nicht"))
	# Blüten nur auf Laubbäumen, nicht auf Palmen oder der kantigen Plateau-Krone.
	for v: AssetMap.TreeVariant in map.tree_variants:
		if v.bloom:
			assert_false(map.role(v.mid).model.contains("plateau"), v.id)
			assert_false(map.role(v.mid).model.contains("palm"), v.id)


func test_rainforest_palette_is_green() -> void:
	for c: Color in map.leaf_tints:
		assert_gt(c.g, c.r, "Laub grün: %s" % c)
		assert_gt(c.g, c.b)


func test_validator_accepts_minimal_and_rejects_errors() -> void:
	assert_true(AssetMap.from_dict(_valid_dict()).is_valid())
	var cases: Dictionary = {
		"unbekanntes Feld": func(d: Dictionary) -> void: d["extra"] = 1,
		"Version": func(d: Dictionary) -> void: d["version"] = 2,
		"Modell fehlt":
		func(d: Dictionary) -> void: d["roles"]["t"]["model"] = "res://assets/vendor/x/nope.glb",
		"nicht vendor": func(d: Dictionary) -> void: d["roles"]["t"]["model"] = "res://icon.svg",
		"Modus": func(d: Dictionary) -> void: d["roles"]["t"]["mode"] = "fancy",
		"Höhe fehlt":
		func(d: Dictionary) -> void: (d["roles"]["t"] as Dictionary).erase("height_m"),
		"Höhe negativ": func(d: Dictionary) -> void: d["roles"]["t"]["height_m"] = -1.0,
		"Palette": func(d: Dictionary) -> void: d["roles"]["t"]["recolor"] = {"leafs": "lila"},
		"Farbe kaputt": func(d: Dictionary) -> void: d["palette"]["g"] = "grün",
		"Rolle in Art": func(d: Dictionary) -> void: d["tree_variants"][0]["near"] = "x",
		"Streckung": func(d: Dictionary) -> void: d["tree_variants"][0]["stretch"] = [2, 1],
		"Blüte kein bool": func(d: Dictionary) -> void: d["tree_variants"][0]["bloom"] = "ja",
		"Tönung fehlt": func(d: Dictionary) -> void: d["leaf_tints"] = ["x"],
		"Stümpfe leer": func(d: Dictionary) -> void: d["stumps"] = [],
		"Unterholz Rolle": func(d: Dictionary) -> void: d["undergrowth"] = [{"role": "x"}],
		"Wind negativ": func(d: Dictionary) -> void: d["roles"]["t"]["sway"] = -0.1,
		"Animation ohne Szene": func(d: Dictionary) -> void: d["roles"]["t"]["animation"] = "Run",
		"Tier ohne Szene": func(d: Dictionary) -> void: d["fleeing_animals"][0]["role"] = "t",
		"Tier Tempo": func(d: Dictionary) -> void: d["fleeing_animals"][0]["speed_mps"] = 0,
		"Tiere fehlen": func(d: Dictionary) -> void: d.erase("fleeing_animals"),
		"Tier Feld": func(d: Dictionary) -> void: d["fleeing_animals"][0]["fell"] = "braun",
		"Tönung unbekannt": func(d: Dictionary) -> void: d["roles"]["t"]["tint"] = "bunt",
		"Fern-Rolle fehlt": func(d: Dictionary) -> void: d["tree_variants"][0]["far"] = "x",
		"Moos-Farbe fehlt": func(d: Dictionary) -> void: d["roles"]["t"]["demoss"] = "lila",
		"Moos ohne baked": func(d: Dictionary) -> void: d["roles"]["a"]["demoss"] = "g",
		"Aufhellen zu stark": func(d: Dictionary) -> void: d["roles"]["t"]["lift"] = 0.95,
		"Blüten-Farbe fehlt": func(d: Dictionary) -> void: d["roles"]["t"]["unbloom"] = "lila",
		"Blüte ohne baked": func(d: Dictionary) -> void: d["roles"]["a"]["unbloom"] = "g",
	}
	for label: String in cases.keys():
		var d: Dictionary = _valid_dict().duplicate(true)
		var mutate: Callable = cases[label]
		mutate.call(d)
		var m: AssetMap = AssetMap.from_dict(d)
		assert_false(m.is_valid(), "%s muss ein Fehler sein" % label)
	assert_false(AssetMap.from_json_string("{kaputt").is_valid())
	assert_false(AssetMap.load_file("res://data/gibt_es_nicht.json").is_valid())


func test_pick_weighted() -> void:
	var w: PackedFloat32Array = PackedFloat32Array([1.0, 3.0])
	assert_eq(AssetMap.pick_weighted(w, 0.0), 0)
	assert_eq(AssetMap.pick_weighted(w, 0.24), 0)
	assert_eq(AssetMap.pick_weighted(w, 0.26), 1)
	assert_eq(AssetMap.pick_weighted(w, 1.0), 1)
	assert_eq(AssetMap.pick_weighted(PackedFloat32Array(), 0.5), 0)
	assert_eq(map.variant_weights().size(), map.tree_variants.size())
	assert_eq(AssetMap.weights_of(map.undergrowth).size(), map.undergrowth.size())


func test_meshes_stay_within_triangle_budget() -> void:
	for role_name: String in map.roles.keys():
		var r: AssetMap.Role = map.role(role_name)
		var tris: int = 0
		if r.mode == "scene":
			tris = AssetMeshes.scene_triangle_count(r.model)
		else:
			tris = AssetMeshes.triangle_count(AssetMeshes.mesh_for(role_name, map))
		assert_gt(tris, 0, role_name)
		assert_lte(tris, r.max_triangles, "%s: %d Dreiecke" % [role_name, tris])


func test_meshes_are_normalized_to_role_size() -> void:
	for role_name: String in ["tree_canopy_a", "tree_canopy_a_mid", "tree_canopy_a_far", "stump_a"]:
		var r: AssetMap.Role = map.role(role_name)
		var aabb: AABB = AssetMeshes.mesh_for(role_name, map).get_aabb()
		assert_almost_eq(aabb.end.y, r.height_m, r.height_m * 0.01, role_name + " Höhe")
		var w: float = maxf(aabb.size.x, aabb.size.z)
		assert_almost_eq(w, r.width_m, r.width_m * 0.01, role_name + " Breite")


func test_baked_mesh_has_one_surface_and_tintable_leaves() -> void:
	var mesh: ArrayMesh = AssetMeshes.mesh_for("tree_canopy_a_mid", map)
	assert_eq(mesh.get_surface_count(), 1, "ein Draw-Call je MultiMesh")
	var colors: PackedColorArray = mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var tintable: int = 0
	var fixed: int = 0
	for c: Color in colors:
		if c.a > 0.5:
			tintable += 1
			assert_true(AssetMeshes.is_leaf_color(c), "tönbar ist nur grünes Laub: %s" % c)
		else:
			fixed += 1
			assert_false(AssetMeshes.is_leaf_color(c), "Stamm bleibt fest: %s" % c)
	assert_gt(tintable, 0, "Laub tönbar")
	assert_gt(fixed, 0, "Stamm behält seine Farbe")
	var mat: ShaderMaterial = mesh.surface_get_material(0) as ShaderMaterial
	assert_not_null(mat)
	var ref: Vector3 = mat.get_shader_parameter("tint_ref")
	var want: Color = map.tint_ref
	assert_almost_eq(ref, Vector3(want.r, want.g, want.b), Vector3.ONE * 1e-4, "Bezugsfarbe")
	# Paket-Modelle (weiß gebacken) tönen ohne Bezugsfarbe.
	var pkg: ShaderMaterial = AssetMeshes.mesh_for("palm_short", map).surface_get_material(0)
	var pkg_ref: Vector3 = pkg.get_shader_parameter("tint_ref")
	assert_eq(pkg_ref, Vector3.ONE)


## M5.5b: Nah-, Mittel- und Fern-Modell jeder Art stammen aus derselben Modellfamilie und
## haben dieselben Maße (gleiche Silhouette, kein Stilbruch beim LOD-Wechsel).
func test_tree_lod_chain_shares_style_and_size() -> void:
	for v: AssetMap.TreeVariant in map.tree_variants:
		var near: AssetMap.Role = map.role(v.near)
		var base: String = near.model.get_basename()
		for lod: String in [v.mid, v.far]:
			var r: AssetMap.Role = map.role(lod)
			assert_true(r.model.begins_with(base + "_"), "%s aus %s" % [lod, base])
			assert_eq(r.tint, "palette", lod)
			assert_almost_eq(r.height_m, near.height_m, 1e-6, lod)
			assert_almost_eq(r.width_m, near.width_m, near.width_m * 0.12, lod + " Breite")
		var t_near: int = AssetMeshes.triangle_count(AssetMeshes.mesh_for(v.near, map))
		var t_mid: int = AssetMeshes.triangle_count(AssetMeshes.mesh_for(v.mid, map))
		var t_far: int = AssetMeshes.triangle_count(AssetMeshes.mesh_for(v.far, map))
		assert_true(t_near >= t_mid and t_mid > t_far, "%s: Dreiecke fallen" % v.id)
		assert_lte(t_far, 60, "%s: Fern-LOD im Budget (Plan 3.4)" % v.id)


func test_textured_mesh_keeps_bark_and_recolors_leaves() -> void:
	var mesh: ArrayMesh = AssetMeshes.build(map.role("bush"), true)
	assert_eq(mesh.get_surface_count(), 2, "Rinde + Laub")
	var leaf: int = 0
	var bark: int = 0
	for s: int in mesh.get_surface_count():
		var sm: ShaderMaterial = mesh.surface_get_material(s) as ShaderMaterial
		assert_not_null(sm, "Laub- bzw. Rinden-Shader (Wind und Fall-Welle, M5.5 Teil 4)")
		if sm == null:
			continue
		var tex: Variant = sm.get_shader_parameter("leaf_texture")
		if tex is Texture2D:
			leaf += 1
		elif sm.shader.code.contains("albedo_tex"):
			bark += 1
			assert_true(sm.shader.code.contains("fall_param"), "Rinde kippt mit")
	assert_eq(leaf, 1, "Laub mit Paket-Textur")
	assert_eq(bark, 1, "Rinde behält ihre Textur")
	assert_true(AssetMeshes.baked_material() is ShaderMaterial)
	assert_same(AssetMeshes.baked_material(), AssetMeshes.baked_material())


func test_collect_and_build() -> void:
	var parts: Array[Dictionary] = AssetMeshes.collect(map.role("log").model)
	assert_false(parts.is_empty())
	assert_true(AssetMeshes.collect("res://assets/vendor/gibt/es_nicht.glb").is_empty())
	var built: ArrayMesh = AssetMeshes.build(map.role("log"))
	assert_eq(
		AssetMeshes.triangle_count(built), AssetMeshes.triangle_count(AssetMeshes.mesh_for("log"))
	)
	assert_eq(AssetMeshes.triangle_count(null), 0)


func test_wind_and_animals() -> void:
	var tree: AssetMap.Role = map.role("tree_canopy_a")
	assert_gt(tree.sway, 0.0, "Kronen wiegen sich im Wind")
	assert_eq(map.role("stump_a").sway, 0.0, "Stümpfe stehen still")
	var mesh: ArrayMesh = AssetMeshes.mesh_for("tree_canopy_a_mid", map)
	var mat: ShaderMaterial = mesh.surface_get_material(0) as ShaderMaterial
	var sway: float = mat.get_shader_parameter("sway")
	var sway_h: float = mat.get_shader_parameter("sway_height")
	assert_almost_eq(sway, map.role("tree_canopy_a_mid").sway, 1e-6)
	assert_almost_eq(sway_h, 12.0, 1e-6)
	assert_ne(AssetMeshes.baked_material(0.3, 12.0), AssetMeshes.baked_material(), "je Wind eins")
	var near: ArrayMesh = AssetMeshes.mesh_for("tree_canopy_a", map)
	for s: int in near.get_surface_count():
		var m: ShaderMaterial = near.surface_get_material(s) as ShaderMaterial
		if m != null:
			var leaf_sway: float = m.get_shader_parameter("sway")
			assert_gt(leaf_sway, 0.0, "Laub wiegt sich")
	assert_false(map.fleeing_animals.is_empty(), "fliehende Tiere")
	for a: AssetMap.Animal in map.fleeing_animals:
		var r: AssetMap.Role = map.role(a.role)
		assert_eq(r.mode, "scene")
		var root: Node = (load(r.model) as PackedScene).instantiate()
		var players: Array[Node] = root.find_children("*", "AnimationPlayer", true, false)
		assert_false(players.is_empty(), "%s hat Animationen" % a.role)
		var ap: AnimationPlayer = players[0] as AnimationPlayer
		assert_true(ap.has_animation(r.animation), "%s: %s" % [a.role, r.animation])
		root.free()


## Paket Q (H11, Moos-Kappen): Stümpfe und liegende Stämme tragen keine grünen Moos-Kappen mehr
## (aus der Ferne wirkten sie wie Steine oder Müllsäcke); die Farbe kommt aus `demoss`.
func test_stumps_and_logs_have_no_moss_caps() -> void:
	var d: Dictionary = _valid_dict().duplicate(true)
	d["roles"]["t"]["demoss"] = "g"
	d["roles"]["t"]["lift"] = 0.3
	assert_true(AssetMap.from_dict(d).is_valid(), "demoss und lift sind erlaubt")
	for role: String in ["stump_a", "stump_b", "log"]:
		var r: AssetMap.Role = map.role(role)
		assert_gt(r.demoss.a, 0.0, "%s hat eine Moos-Farbe" % role)
		var colors: PackedColorArray = AssetMeshes.mesh_for(role, map).surface_get_arrays(0)[
			Mesh.ARRAY_COLOR
		]
		assert_gt(colors.size(), 0)
		for c: Color in colors:
			assert_false(AssetMeshes.is_leaf_color(c), "%s ohne grünes Moos: %s" % [role, c])


## Paket Q (N4): Mittel- und Fern-Modell der Blütenbäume zeigen keine großen roten Dreiecke
## mehr (wirkten wie im Kronendach schwebende Fähnchen); das Nah-Modell behält seine Blüten.
func test_blossom_lods_have_no_red_flag_triangles() -> void:
	for role: String in ["tree_blossom_mid", "tree_blossom_far"]:
		assert_gt(map.role(role).unbloom.a, 0.0, "%s macht Blüten zu Laub" % role)
		var colors: PackedColorArray = AssetMeshes.mesh_for(role, map).surface_get_arrays(0)[
			Mesh.ARRAY_COLOR
		]
		assert_gt(colors.size(), 0)
		for c: Color in colors:
			assert_false(AssetMeshes.is_bloom_color(c), "%s ohne rote Blüten: %s" % [role, c])
	var near: PackedColorArray = AssetMeshes.mesh_for("tree_blossom", map).surface_get_arrays(0)[
		Mesh.ARRAY_COLOR
	]
	var red: int = 0
	for c: Color in near:
		if AssetMeshes.is_bloom_color(c):
			red += 1
	assert_gt(red, 0, "das Nah-Modell blüht weiter")
