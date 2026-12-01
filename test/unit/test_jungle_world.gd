extends GutTest
## Welt-Teil des Dschungel-Geländes (Playtest-Runde 2, Paket W2): Wasserfall-Set und Wasserband
## am Nebenfluss ([JungleWater]) und die Deko-Ebenen ([JunglePropsView]) – Lage aus dem Kern,
## Stapel der Fall-Segmente, Band über den Stufen, Wald-Deko verschwindet mit der Rodung, nur
## Instanzen in Sichtweite werden gezeichnet.

const SEED: int = 20261128

var t: Terrain


func before_all() -> void:
	t = Terrain.shared(SEED)


func test_waterfall_kit_stacks_to_each_drop() -> void:
	var pieces: Array[Dictionary] = JungleWater.pieces(t.trib)
	var falls: Array[Tributary.Fall] = t.trib.falls()
	var edges: int = 0
	var pools: int = 0
	var fall_m: float = 0.0
	for p: Dictionary in pieces:
		var m: String = p["model"]
		if m == "waterfall_edge":
			edges += 1
		elif m == "waterfall_pool":
			pools += 1
		elif m.begins_with("waterfall_fall_"):
			fall_m += float(m.trim_prefix("waterfall_fall_"))
	assert_eq(edges, falls.size(), "eine Kante je Fall")
	assert_eq(pools, falls.size(), "ein Becken je Fall")
	var want: float = 0.0
	for f: Tributary.Fall in falls:
		want += f.drop() - 1.0
	assert_almost_eq(fall_m, want, 0.01, "Fall-Segmente füllen jede Stufe")
	# Die Kante sitzt 1 m unter dem oberen Spiegel auf der Bachmitte.
	var f0: Tributary.Fall = falls[0]
	var edge: Transform3D = pieces[0]["xform"]
	assert_almost_eq(edge.origin.y, f0.top - 1.0, 1e-4)
	var lip: Vector2 = Vector2(edge.origin.x, edge.origin.z) + f0.down * 0.45
	assert_almost_eq(lip.distance_to(f0.lip), 0.0, 1e-3, "Wasser fällt an der Kante")
	# Modell-−Z zeigt bachab.
	var fwd: Vector3 = -edge.basis.z.normalized()
	assert_almost_eq(Vector2(fwd.x, fwd.z).dot(f0.down), 1.0, 1e-4)


func test_ribbon_lies_above_the_main_water_level() -> void:
	var spans: Array[Vector2] = JungleWater.ribbon_spans(t.trib)
	assert_eq(spans.size(), t.trib.falls().size(), "je Abschnitt über einem Fall ein Band")
	for s: Vector2 in spans:
		assert_lt(s.x, s.y)
		assert_gt(t.trib.level(s.x), Terrain.WATER_LEVEL + 1.0, "über dem allgemeinen Spiegel")
	var mesh: ArrayMesh = JungleWater.ribbon_mesh(t.trib)
	assert_eq(mesh.get_surface_count(), 1)
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	assert_gt(verts.size(), 300)
	for i: int in range(0, verts.size(), 37):
		var v: Vector3 = verts[i]
		var fr: Vector3 = t.trib.frame(v.x, v.z)
		assert_almost_eq(v.y, t.trib.level(fr.x), 0.6, "Band auf dem Spiegel")
	var falls: Array[Tributary.Fall] = t.trib.falls()
	assert_gt(JungleWater.foam_at(t.trib, falls, t.trib.rapids()[0].x + 20.0), 0.3, "Schaum")


func test_build_water_node() -> void:
	var w: JungleWater = JungleWater.new()
	add_child_autofree(w)
	w.build(t, WorldOrigin.new())
	assert_eq(w.kit.mesh.get_surface_count(), 2, "Fels und fließendes Wasser")
	assert_eq(
		w.mist.puff_count(),
		t.trib.falls().size() * (WaterfallMist.PUFFS + WaterfallMist.SPRAY),
		"Gischt an jedem Fall"
	)
	var mat: ShaderMaterial = w.water_material()
	var ribbon: float = mat.get_shader_parameter("ribbon")
	assert_eq(ribbon, 1.0, "Wasser-Shader im Band-Modus")
	var empty: JungleWater = JungleWater.new()
	add_child_autofree(empty)
	empty.build(null, WorldOrigin.new())
	assert_false(empty.visible, "ohne Gelände nichts")


func test_props_view_follows_clearing_and_range() -> void:
	var cells: ForestCells = ForestCells.new(
		ClearingPattern.shared(SEED, 3.9e11), SEED, [], PackedFloat32Array(), t
	)
	var view: JunglePropsView = JunglePropsView.new()
	add_child_autofree(view)
	view.build(cells.jungle, cells, AssetMap.shared(), WorldOrigin.new())
	var giants: int = cells.jungle.counts()["kapok_giant"]
	view.set_felled_eff(0.0)
	assert_eq(view.standing_count("kapok_giant"), giants, "Wald steht: alle Riesen")
	view.set_felled_eff(1.0e15)
	assert_eq(view.standing_count("kapok_giant"), 0, "alles gerodet: keine Riesen")
	assert_gt(view.standing_count("karst_needle_40"), 0, "Felsen bleiben")
	view.set_felled_eff(0.0)
	var g: JungleProps.Prop = null
	for p: JungleProps.Prop in cells.jungle.props:
		if p.model == "kapok_giant":
			g = p
			break
	view.follow(Vector3(g.x + 30.0, g.y + 2.0, g.z), WorldOrigin.new(), 1.0)
	assert_gt(view.shown_count("kapok_giant"), 0, "Riese in der Nähe gezeichnet")
	assert_true(view.layer_node("jungle_kapok_giant").visible)
	view.follow(Vector3(9000.0, 0.0, 9000.0), WorldOrigin.new(), 1.0)
	assert_eq(view.shown_count("moss_cushion"), 0, "weit weg: kein Moos")
	assert_false(view.layer_node("jungle_moss_cushion").visible, "leere Ebene ohne Draw-Call")
