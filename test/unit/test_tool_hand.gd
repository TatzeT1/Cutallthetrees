extends GutTest
## Playtest-Runde 2, Paket Q (H4): Ego-Werkzeuge mit Hand und Unterarm aus dem Feierabend-Set.
## Jedes Werkzeug zu Fuß hat eine Hand am Griffpunkt, der Zahnstocher steckt im Spitzgriff und ist
## groß genug, um als Werkzeug gelesen zu werden; Klinge bzw. Spitze bleiben in Ruhe, beim
## Ausholen, im Schlag und beim Begutachten im Bild.


func _tool(level: int) -> HeldTool:
	var t: HeldTool = HeldTool.new()
	t.set_level(level)
	return t


## Lage des Hand-Empties `grip` relativ zum Werkzeug-Knoten (Ruhe, ohne Szenenbaum).
func _grip_in_tool(t: HeldTool) -> Transform3D:
	var h: ToolHand = t.hand()
	return HeldTool._relative(h, t) * h.grip_in_hand()


func test_every_foot_tool_has_a_hand() -> void:
	for level: int in HeldTool.levels():
		var t: HeldTool = _tool(level)
		assert_true(t.has_user_model(), "Stufe %d: eigenes Modell" % level)
		var h: ToolHand = t.hand()
		assert_not_null(h, "Stufe %d (%s): Hand" % [level, t.tool_id])
		if h != null:
			assert_true(h.is_ancestor_of(h.get_child(0)) or h.get_child_count() > 0)
			assert_between(h.triangle_count(), 500, 3000, "Hand im Dreiecksbudget")
			# Das Empty der Hand sitzt auf dem Drehpunkt des Schwungs (Griffpunkt).
			var g: Vector3 = _grip_in_tool(t).origin
			assert_lt(g.distance_to(t._pivot), 0.002, "%s: Griff am Drehpunkt" % t.tool_id)
		t.free()


func test_tablet_has_no_hand() -> void:
	var t: HeldTool = _tool(0)
	t.set_kind(ToolSwing.Kind.TABLET)
	assert_null(t.hand(), "Tablet ohne Hand")
	t.set_kind(ToolSwing.Kind.AXE)
	assert_not_null(t.hand(), "zurück zu Fuß wieder mit Hand")
	t.free()


## Griffe aus der asset_map: Zahnstocher im Spitzgriff und vergrößert, sonst Faust mit
## geschlossenen Fingern.
func test_grips_from_asset_map() -> void:
	var am: AssetMap = AssetMap.shared()
	assert_true(am.is_valid(), str(am.errors))
	for d: AssetMap.HeldToolDef in am.held_tools:
		if d.tool == "toothpick":
			assert_eq(d.grip.pose, "pinch", "Zahnstocher zwischen Daumen und Zeigefinger")
			assert_gte(d.grip.scale, 1.5, "Zahnstocher größer")
		else:
			assert_eq(d.grip.pose, "fist", "%s: Faust" % d.tool)
			assert_gt(d.grip.curl, 0.0, "%s: Finger um den Stiel" % d.tool)


## Der Zahnstocher liegt zwischen Daumenkuppe und Zeigefinger und ist im Bild lang genug, um als
## Werkzeug gelesen zu werden (mindestens 12 % der Bildhöhe), statt als Strich-Artefakt.
func test_toothpick_reads_as_tool() -> void:
	var t: HeldTool = _tool(0)
	var h: ToolHand = t.hand()
	var pinch: Transform3D = h.pinch_grip()
	var thumb: Vector3 = h._bone_point("thumb_3", ToolHand.PINCH_THUMB_TIP)
	var index: Vector3 = h._bone_point("index_3", ToolHand.PINCH_INDEX_AT)
	assert_lt(pinch.origin.distance_to((thumb + index) * 0.5), 1e-4, "zwischen den Kuppen")
	assert_lt(thumb.distance_to(index), 0.05, "Daumen und Zeigefinger beieinander")
	var rest: Transform3D = t.rest_transform()
	var a: Vector3 = rest * t._pivot
	var b: Vector3 = rest * t._tip
	var ty: float = tan(deg_to_rad(ViewEnvelope.FOV) * 0.5)
	var sa: Vector2 = Vector2(a.x, a.y) / (-a.z * ty)
	var sb: Vector2 = Vector2(b.x, b.y) / (-b.z * ty)
	assert_gt(sa.distance_to(sb) * 0.5, 0.12, "sichtbare Länge (Anteil der Bildhöhe)")
	t.free()


## Spitze bzw. Klinge bleibt in Ruhe, über den ganzen Schwung und beim Begutachten im Bild.
func test_tip_stays_in_view() -> void:
	for level: int in HeldTool.levels():
		var t: HeldTool = _tool(level)
		var m: float = t.tip_margin()
		assert_gt(m, HeldTool.TIP_MARGIN, "%s: in Ruhe im Bild (%.2f)" % [t.tool_id, m])
		var dur: float = ToolSwing.duration(t.style)
		for i: int in range(1, 20):
			t.seek_swing(dur * i / 20.0)
			m = t.tip_margin()
			assert_gt(m, HeldTool.TIP_MARGIN - 0.01, "%s: Schwung %d/20 (%.2f)" % [t.tool_id, i, m])
		for i: int in range(1, 16):
			t.seek_inspect(ToolSwing.INSPECT_DURATION * i / 16.0)
			m = t.tip_margin()
			assert_gt(
				m, HeldTool.TIP_MARGIN - 0.01, "%s: Begutachten %d/16 (%.2f)" % [t.tool_id, i, m]
			)
		t.free()


## Die Spaltaxt holt sichtbar aus (begrenzt, nicht abgeschaltet).
func test_heavy_windup_still_moves() -> void:
	var t: HeldTool = _tool(9)
	assert_eq(t.style, ToolSwing.Style.HEAVY)
	var rest: Vector3 = t.tip_in_camera()
	t.seek_swing(ToolSwing.duration(t.style) * 0.3)
	assert_gt(t.tip_in_camera().distance_to(rest), 0.03, "Ausholen bewegt die Klinge")
	t.free()


## Der Unterarm schwingt beim Schlag nicht als starrer Hebel vor die Kamera: Das Ellbogen-Ende
## bleibt unterhalb der Bildmitte.
func test_forearm_stays_low_in_strike() -> void:
	for level: int in [7, 9]:
		var t: HeldTool = _tool(level)
		t.seek_swing(
			(
				ToolSwing.hit_time(t.style) + 0.02
				if ToolSwing.hit_time(t.style) > 0.0
				else ToolSwing.AXE_HIT
			)
		)
		var h: ToolHand = t.hand()
		var skel: Skeleton3D = h.find_child("Skeleton3D", true, false) as Skeleton3D
		var elbow: Vector3 = (
			t.transform
			* HeldTool._relative(h, t)
			* h._skel_in_model()
			* skel.get_bone_pose(skel.find_bone("forearm")).origin
		)
		assert_lt(elbow.y, 0.0, "%s: Ellbogen unten (%s)" % [t.tool_id, elbow])
		t.free()


## Begutachten mit Hand: Das Werkzeug dreht sich im Handgelenk, der Unterarm bleibt liegen (der
## Ellbogen wandert nicht quer durchs Bild wie bei einer Drehung um die Kamera-Achsen).
func test_inspect_twists_in_wrist() -> void:
	for level: int in HeldTool.levels():
		var t: HeldTool = _tool(level)
		var rest: Transform3D = t.rest_transform()
		var arm0: PackedVector3Array = t.hand().arm_line(rest * t._hand_in_tool)
		var tip0: Vector3 = t.tip_in_camera()
		var moved: float = 0.0
		for i: int in range(1, 8):
			t.seek_inspect(ToolSwing.INSPECT_DURATION * i / 8.0)
			var cur: Transform3D = t.transform
			var arm: PackedVector3Array = t.hand().arm_line(cur * t._hand_in_tool)
			assert_lt(
				arm[1].distance_to(arm0[1]), 0.12, "%s: Ellbogen bleibt (%d/8)" % [t.tool_id, i]
			)
			moved = maxf(moved, t.tip_in_camera().distance_to(tip0))
		assert_gt(moved, 0.02, "%s: Werkzeug dreht sich sichtbar" % t.tool_id)
		t.free()
