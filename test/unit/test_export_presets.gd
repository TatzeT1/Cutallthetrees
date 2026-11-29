extends GutTest
## Export-Presets (M3 Teil D): Die Drittanbieter-Pakete unter assets/vendor/ sind zum großen
## Teil ungenutzt (~200 MB). Die Presets schließen ungenutzte Pakete und Modellfamilien über
## exclude_filter aus; dieser Test stellt sicher, dass dabei kein Modell der Asset-Schicht
## (data/asset_map.json) und keine seiner Abhängigkeiten (Texturen, Puffer) verloren geht.

const PRESETS: String = "res://export_presets.cfg"


func _filters(cfg: ConfigFile, section: String) -> PackedStringArray:
	var out: PackedStringArray = []
	for f: String in str(cfg.get_value(section, "exclude_filter", "")).split(","):
		var t: String = f.strip_edges()
		if t != "":
			out.append(t)
	return out


func _excluded(path: String, filters: PackedStringArray) -> String:
	var rel: String = path.trim_prefix("res://")
	for f: String in filters:
		if rel.matchn(f) or path.matchn(f) or path.get_file().matchn(f):
			return f
	return ""


## Datei und alle Abhängigkeiten (rekursiv) als res://-Pfade.
func _with_dependencies(path: String, seen: Dictionary[String, bool]) -> void:
	if seen.has(path):
		return
	seen[path] = true
	for dep: String in ResourceLoader.get_dependencies(path):
		var p: String = dep.get_slice("::", 2) if dep.contains("::") else dep
		if p.begins_with("uid://"):
			p = ResourceUID.get_id_path(ResourceUID.text_to_id(p))
		if p.begins_with("res://"):
			_with_dependencies(p, seen)


func test_presets_keep_every_asset_map_model() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK, "export_presets.cfg lesbar")
	var amap: AssetMap = AssetMap.load_file()
	assert_true(amap.is_valid(), "asset_map.json gültig")
	var needed: Dictionary[String, bool] = {}
	for model: String in amap.model_paths():
		_with_dependencies(model, needed)
	assert_gt(needed.size(), amap.model_paths().size(), "Abhängigkeiten gefunden (Texturen)")
	var presets: int = 0
	for section: String in cfg.get_sections():
		if section.ends_with(".options"):
			continue
		presets += 1
		var filters: PackedStringArray = _filters(cfg, section)
		assert_true(
			filters.has("assets/vendor/quaternius_medieval/*"),
			"%s: ungenutzte Pakete ausgeschlossen" % section
		)
		for path: String in needed:
			var hit: String = _excluded(path, filters)
			assert_eq(hit, "", "%s: %s wird von '%s' ausgeschlossen" % [section, path, hit])
	assert_gte(presets, 2, "Windows und Linux")


func test_filter_matching_examples() -> void:
	var filters: PackedStringArray = [
		"assets/vendor/quaternius_nature/Plant_1.*", "assets/vendor/kenney_car/*"
	]
	assert_ne(_excluded("res://assets/vendor/quaternius_nature/Plant_1.gltf", filters), "")
	assert_eq(_excluded("res://assets/vendor/quaternius_nature/Plant_1_Big.gltf", filters), "")
	assert_ne(_excluded("res://assets/vendor/kenney_car/truck.glb", filters), "")
