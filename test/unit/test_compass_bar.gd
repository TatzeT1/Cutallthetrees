extends GutTest
## Kompass-Leiste (Paket Q): Icons und Entfernungen nebeneinander liegender Marken überdecken
## sich nicht, Etiketten bleiben nahe an der Leiste.


func _marker(id: String, x: float, distance: float, pinned: bool = false) -> HudModel.Marker:
	var m: HudModel.Marker = HudModel.Marker.new()
	m.id = id
	m.x = x
	m.distance = distance
	m.pinned = pinned
	return m


func _bar(markers: Array[HudModel.Marker]) -> CompassBar:
	var bar: CompassBar = CompassBar.new()
	add_child_autofree(bar)
	bar.update_view(0.0, markers, "")
	return bar


func _assert_disjoint(rects: Array[Rect2], what: String) -> void:
	for i: int in rects.size():
		for j: int in range(i + 1, rects.size()):
			assert_false(
				rects[i].grow(-0.5).intersects(rects[j].grow(-0.5)),
				"%s %d und %d überdecken sich: %s / %s" % [what, i, j, rects[i], rects[j]]
			)


func test_close_markers_do_not_overlap() -> void:
	var markers: Array[HudModel.Marker] = [
		_marker(HudModel.MARK_TRADER, 0.62, 7.0),
		_marker(HudModel.MARK_OFFICE, 0.66, 845.0),
		_marker(HudModel.MARK_FRONT, 0.64, 1234.0),
	]
	var lay: Dictionary = _bar(markers).marker_layout()
	var labels: Array[Rect2] = lay["labels"]
	var icons: Array[Rect2] = lay["icons"]
	assert_eq(labels.size(), 3)
	_assert_disjoint(labels, "Entfernungen")
	_assert_disjoint(icons, "Icons")
	for r: Rect2 in labels:
		assert_gte(r.position.x, -16.0 - 1e-3, "links nahe an der Leiste")
		assert_lte(r.end.x, CompassBar.BAR_SIZE.x + 16.0 + 1e-3, "rechts nahe an der Leiste")


func test_markers_pinned_to_the_same_edge_stay_apart() -> void:
	var markers: Array[HudModel.Marker] = [
		_marker(HudModel.MARK_BASE, 1.0, 309.0, true),
		_marker(HudModel.MARK_TRADER, 1.0, 12.0, true),
	]
	var lay: Dictionary = _bar(markers).marker_layout()
	var labels: Array[Rect2] = lay["labels"]
	var icons: Array[Rect2] = lay["icons"]
	_assert_disjoint(labels, "Entfernungen")
	_assert_disjoint(icons, "Icons")
	for r: Rect2 in icons:
		assert_lte(r.end.x, CompassBar.BAR_SIZE.x - 12.0, "Icons in der Leiste (runde Kappe)")


func test_single_marker_label_is_centred_under_its_icon() -> void:
	var markers: Array[HudModel.Marker] = [_marker(HudModel.MARK_FRONT, 0.0, 29.0)]
	var lay: Dictionary = _bar(markers).marker_layout()
	var icon: Rect2 = (lay["icons"] as Array[Rect2])[0]
	var label: Rect2 = (lay["labels"] as Array[Rect2])[0]
	assert_almost_eq(label.get_center().x, icon.get_center().x, 0.01)
	assert_almost_eq(icon.get_center().x, CompassBar.BAR_SIZE.x * 0.5, 0.01)


func test_vehicle_readout_sits_below_the_distances() -> void:
	var markers: Array[HudModel.Marker] = [_marker(HudModel.MARK_BASE, 0.0, 1200.0)]
	var bar: CompassBar = CompassBar.new()
	add_child_autofree(bar)
	bar.update_view(0.0, markers, "812 m · 140 km/h")
	var label: Rect2 = (bar.marker_layout()["labels"] as Array[Rect2])[0]
	var readout: Label = bar.get_node("Readout") as Label
	assert_true(readout.visible)
	assert_gte(readout.position.y + 2.0, label.end.y, "Höhenmesser unter den Entfernungen")
