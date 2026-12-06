extends GutTest
## Playtest-Kleinkram: Hand-Stationen-Labels mit Tiefentest, Einführungsliste weicht Fenstern,
## Domino-Shop-Symbole.


func test_all_hand_stations_have_models_and_depth_tested_labels() -> void:
	var defs: Defs = Defs.load_file()
	var ids: PackedStringArray = []
	for sd: DefsHandStations.StationDef in defs.base.hand.stations:
		assert_true(sd.model != "", sd.id + ": Modell eingetragen")
		var path: String = "res://assets/models/" + sd.model + ".glb"
		assert_true(ResourceLoader.exists(path), sd.id + ": " + path)
		var node: HandStationNode = HandStationNode.new()
		add_child_autofree(node)
		node.build(sd, Vector2.ZERO, 0.0, Vector2(2.0, 2.0))
		assert_not_null(node.model, sd.id + ": kein Platzhalter")
		var label: Label3D = node.get_node("Name") as Label3D
		assert_false(label.no_depth_test, sd.id + ": Label mit Tiefentest")
		assert_false(label.visible, sd.id + ": Label hinter Modell versteckt")
		ids.append(sd.id)
	assert_eq(ids.size(), 11, "alle elf Hand-Stationen")


func test_tutorial_list_hides_while_modal_open() -> void:
	var list: FactoryTaskList = FactoryTaskList.new()
	add_child_autofree(list)
	var t: BaseTutorial.Result = BaseTutorial.Result.new()
	t.done = []
	for i: int in BaseTutorial.STEP_COUNT:
		t.done.append(false)
	list.tutorial = t
	var modal: Array[bool] = [false]
	list.hidden_when = func() -> bool: return modal[0]
	list._apply()
	assert_true(list.visible, "ohne Fenster sichtbar")
	modal[0] = true
	list._apply()
	assert_false(list.visible, "mit Kasino-Fenster ausgeblendet")


func test_domino_items_have_row_model_and_icon() -> void:
	for id: String in ShopArt.DOMINO:
		assert_true(ShopArt.has_model(id), id + ": Modell")
		var m: Node3D = ShopArt.make_model(id)
		assert_not_null(m, id + ": Reihe gebaut")
		if m != null:
			assert_eq(
				m.find_children("*", "MeshInstance3D", true, false).size(), ShopArt.DOMINO[id] * 2
			)
			m.free()
		assert_true(ResourceLoader.exists(ShopArt.DIR + id + ".png"), id + ": Symbol")
