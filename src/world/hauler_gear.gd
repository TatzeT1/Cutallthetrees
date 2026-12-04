class_name HaulerGear
extends RefCounted
## Ausrüstung der sichtbaren Träger ([HaulerView]): Trage auf dem Rücken mit Stämmen und die Karre
## vor der Figur. Nur Darstellung.

## Stämme auf dem Rücken bzw. in der Karre (sichtbar, höchstens).
const BACK_LOGS: int = 6
const CART_LOGS: int = 12
const CARRIER_MODEL: String = "res://assets/models/yard/back_carrier.glb"
const CART_MODEL: String = "res://assets/models/yard/hand_cart.glb"


## Hängt Trage und Karre an [param fig]; [param u] bekommt Stämme und Karre eingetragen.
static func attach(u: HaulerView.Unit, fig: Node3D) -> void:
	var log_mesh: ArrayMesh = HandLogView.log_mesh()
	var back: Node3D = fig.find_child("back", true, false) as Node3D
	if back != null and ResourceLoader.exists(CARRIER_MODEL):
		var frame: Node3D = (load(CARRIER_MODEL) as PackedScene).instantiate() as Node3D
		AssetMeshes.toonify(frame)
		back.add_child(frame)
		for k: int in BACK_LOGS:
			var slot: Node3D = frame.find_child("log_%d" % (k % 3 + 1), true, false) as Node3D
			var mi: MeshInstance3D = log_instance(log_mesh, 0.4)
			mi.rotation.y = PI * 0.5
			var at: Vector3 = slot.position if slot != null else Vector3(0.0, -0.4, 0.0)
			mi.position = at + Vector3(0.0, -0.08, 0.2 * floorf(k / 3.0))
			frame.add_child(mi)
			u.logs.append(mi)
	if ResourceLoader.exists(CART_MODEL):
		var cart: Node3D = (load(CART_MODEL) as PackedScene).instantiate() as Node3D
		CartModel.fix(cart)
		AssetMeshes.toonify(cart)
		# Der Griff (Modell −Z) liegt an der Figur, der Kasten vor ihr.
		cart.rotation.y = PI
		cart.position = Vector3(0.0, 0.0, -1.55)
		cart.visible = false
		fig.add_child(cart)
		u.cart = cart
		var load_node: Node3D = cart.find_child("load", true, false) as Node3D
		var base: Vector3 = load_node.position if load_node != null else Vector3(0.0, 0.65, 0.0)
		for k: int in CART_LOGS:
			var mi2: MeshInstance3D = log_instance(log_mesh, 0.4)
			var layer: int = floori(float(k) / 4.0)
			var col: int = k % 4
			mi2.position = base + Vector3((float(col) - 1.5) * 0.22, float(layer) * 0.2 - 0.12, 0.0)
			cart.add_child(mi2)
			u.cart_logs.append(mi2)


static func log_instance(mesh: ArrayMesh, s: float) -> MeshInstance3D:
	var mi: MeshInstance3D = MeshInstance3D.new()
	mi.mesh = mesh
	mi.scale = Vector3.ONE * s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
