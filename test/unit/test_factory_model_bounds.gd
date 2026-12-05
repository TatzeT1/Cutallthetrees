extends GutTest
## R2-14: Kein Fabrikmodell ragt über seine Grundfläche (und damit über die Kollisionsbox der
## festen Teile, [FactoryLink.solid_walls]) hinaus; sonst liefe der Spieler ins Modell.

const MANIFEST: String = "res://assets/models/factory/manifest.json"
## Erlaubter Überstand des Modells über die Grundfläche (m); die Box ist um WALL_INSET kleiner.
const TOLERANCE_M: float = 0.1


func test_models_stay_inside_their_footprint() -> void:
	var defs: Defs = Defs.load_file()
	var json: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	assert_true(json is Dictionary, "Manifest lesbar")
	var models: Dictionary = (json as Dictionary)["models"] as Dictionary
	var checked: int = 0
	for def: DefsFactory3.PartDef in defs.factory3.parts:
		if not FactoryLink.SOLID_KINDS.has(def.kind) or def.model == "":
			continue
		var key: String = def.model.get_file()
		if not models.has(key):
			continue
		var m: Dictionary = models[key] as Dictionary
		var lo: Array = m["min_xyz"] as Array
		var hi: Array = m["max_xyz"] as Array
		var half: Vector2 = Vector2(def.size) * DefsFactory3.CELL_M * 0.5
		var limit: float = FactoryLink.WALL_INSET + TOLERANCE_M
		var over: float = maxf(
			maxf(absf(lo[0] as float), absf(hi[0] as float)) - half.x,
			maxf(absf(lo[1] as float), absf(hi[1] as float)) - half.y
		)
		assert_lt(over, limit, "%s (%s) ragt %.2f m über die Grundfläche" % [def.id, key, over])
		checked += 1
	assert_gt(checked, 10, "Teile geprüft")
