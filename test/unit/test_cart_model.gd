extends GutTest
## Handkarren-Nacharbeit (Playtest-Runde 2, Paket Q, N1): Räder neben dem Kasten mit Lücke,
## Achse bis in die Naben, keine schwarze Griffstange mehr vor den Holmen.

const CART: String = "res://assets/models/yard/hand_cart.glb"
## Außenkante der Bordwand samt Beschlägen (m, Betrag von x).
const BOX_OUTER: float = 0.465


func _cart() -> Node3D:
	var cart: Node3D = (load(CART) as PackedScene).instantiate() as Node3D
	add_child_autofree(cart)
	return cart


func _body_verts(cart: Node3D) -> PackedVector3Array:
	var mi: MeshInstance3D = cart.find_child("hand_cart_body", true, false) as MeshInstance3D
	var out: PackedVector3Array = PackedVector3Array()
	var arrays: Array = mi.mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	for i: int in idx:
		out.append(verts[i])
	return out


func test_original_has_the_bar_and_the_fix_removes_it() -> void:
	var cart: Node3D = _cart()
	var before: int = 0
	for p: Vector3 in _body_verts(cart):
		if CartModel.on_grip_bar(p):
			before += 1
	assert_gt(before, 0, "Griffstange im Original")
	CartModel.fix(cart)
	for p: Vector3 in _body_verts(cart):
		assert_false(CartModel.on_grip_bar(p), "keine Griffstange mehr: %s" % p)


func test_wheels_sit_beside_the_box_on_the_axle() -> void:
	var cart: Node3D = _cart()
	CartModel.fix(cart)
	var wheels: int = 0
	for n: Node in cart.find_children("wheel_*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		var x: float = absf(mi.global_position.x)
		assert_almost_eq(x, CartModel.WHEEL_X, 0.01, "Radmitte außen")
		var half: float = mi.get_aabb().size.x * 0.5
		assert_gt(x - half, BOX_OUTER + 0.08, "sichtbare Lücke zwischen Bordwand und Rad")
		assert_almost_eq(mi.global_position.y, CartModel.AXLE_Y, 0.01, "Rad auf der Achse")
		wheels += 1
	assert_eq(wheels, 2)
	var axle_max: float = 0.0
	for p: Vector3 in _body_verts(cart):
		if absf(p.y - CartModel.AXLE_Y) < 0.03 and absf(p.z) < 0.03:
			axle_max = maxf(axle_max, absf(p.x))
	assert_almost_eq(
		axle_max, CartModel.WHEEL_X - CartModel.AXLE_INSET, 0.005, "Achse reicht bis in die Nabe"
	)
