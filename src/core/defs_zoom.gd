class_name DefsZoom
extends RefCounted
## Prüfung des Abschnitts "zoom_stages" von balance.json für [Defs] (ausgelagert wegen der
## Dateigrenze von 1.000 Zeilen). Reine Logik ohne Nodes.


## Grenzen aufsteigend, eindeutig, die letzte gleich `target_trees`.
static func validate(d: Defs) -> void:
	if d.zoom_stages.is_empty():
		d._err("zoom_stages", "mindestens eine Stufe nötig")
		return
	var ids: Dictionary[String, String] = {}
	for i: int in d.zoom_stages.size():
		var z: Defs.ZoomStageDef = d.zoom_stages[i]
		var p: String = "zoom_stages[%d]" % i
		d._unique(z.id, p, ids)
		d._positive(z.trees, p + ".trees")
		if i > 0 and z.trees <= d.zoom_stages[i - 1].trees:
			d._err(p + ".trees", "Grenzen müssen aufsteigen")
	var last: float = d.zoom_stages[d.zoom_stages.size() - 1].trees
	if last != d.target_trees:
		d._err(
			"zoom_stages[%d].trees" % (d.zoom_stages.size() - 1),
			"letzte Grenze muss target_trees sein (%s != %s)" % [last, d.target_trees]
		)
