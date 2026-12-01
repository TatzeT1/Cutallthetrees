class_name CartModel
extends RefCounted
## Nacharbeit am Handkarren (`assets/models/yard/hand_cart.glb`, Playtest-Runde 2, Paket Q, N1:
## „Räder stecken seitlich im Kasten, ein schwarzer Querbalken schwebt über den Griffen“).
##
## - Die Räder rücken nach außen ([constant WHEEL_X] statt 0,58 m), sodass zwischen Bordwand
##   (außen 0,465 m) und Rad eine sichtbare Lücke bleibt; die Achse im Mesh wird bis in die
##   Naben verlängert.
## - Die schwarze Griffstange vor den Holmen (Zylinder bei Höhe 0,84 m, 1,52 m vor der Achse)
##   fällt weg; die Holme enden als Griffe.
##
## Modellraum wie im glTF-Import: x rechts, y oben, Griffe bei −z.

## Neue Radmitte (m, Betrag von x).
const WHEEL_X: float = 0.66
## Die Achse endet so weit (m) innerhalb der Radmitte (wie im Original 0,04 m).
const AXLE_INSET: float = 0.04
## Achse im Modell: Höhe (m) und Enden (Betrag von x) im Original.
const AXLE_Y: float = 0.36
const AXLE_END: float = 0.54
## Griffstange im Modell: Höhe, Lage (−z), halbe Länge, Radius (m).
const BAR_Y: float = 0.84
const BAR_Z: float = -1.52
const BAR_HALF: float = 0.36
const BAR_R: float = 0.025


## Wendet die Nacharbeit auf den instanziierten Karren [param cart] an (vor dem Toonify).
static func fix(cart: Node3D) -> void:
	var body: MeshInstance3D = cart.find_child("hand_cart_body", true, false) as MeshInstance3D
	if body != null and body.mesh is ArrayMesh:
		body.mesh = patched_body(body.mesh as ArrayMesh)
	for att: Node in cart.find_children("*", "BoneAttachment3D", true, false):
		var ba: BoneAttachment3D = att as BoneAttachment3D
		if not ba.bone_name.begins_with("wheel_"):
			continue
		var skel: Skeleton3D = ba.get_parent() as Skeleton3D
		if skel == null:
			continue
		var bone: int = skel.find_bone(ba.bone_name)
		if bone < 0:
			continue
		var rest: Transform3D = skel.get_bone_rest(bone)
		rest.origin.x = signf(rest.origin.x) * WHEEL_X
		skel.set_bone_rest(bone, rest)
		skel.set_bone_pose_position(bone, rest.origin)
		# Sofort sichtbar (sonst erst nach dem nächsten Skelett-Update).
		ba.position.x = rest.origin.x


## Körper-Mesh ohne Griffstange und mit verlängerter Achse (neues Mesh, Material bleibt).
static func patched_body(src: ArrayMesh) -> ArrayMesh:
	var out: ArrayMesh = ArrayMesh.new()
	for s: int in src.get_surface_count():
		var arrays: Array = src.surface_get_arrays(s)
		var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		for i: int in verts.size():
			if is_axle_end(verts[i]):
				verts[i].x = signf(verts[i].x) * (WHEEL_X - AXLE_INSET)
		arrays[Mesh.ARRAY_VERTEX] = verts
		var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		if not idx.is_empty():
			var kept: PackedInt32Array = PackedInt32Array()
			for t: int in range(0, idx.size() - 2, 3):
				var on_bar: bool = (
					on_grip_bar(verts[idx[t]])
					and on_grip_bar(verts[idx[t + 1]])
					and on_grip_bar(verts[idx[t + 2]])
				)
				if not on_bar:
					kept.append_array([idx[t], idx[t + 1], idx[t + 2]])
			arrays[Mesh.ARRAY_INDEX] = kept
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		out.surface_set_material(out.get_surface_count() - 1, src.surface_get_material(s))
	return out


## true, wenn [param p] auf der Griffstange liegt (Mantel oder Deckel; nicht auf den Holmen,
## deren Enden auf schrägen Flächen knapp daneben liegen).
static func on_grip_bar(p: Vector3) -> bool:
	if absf(p.x) > BAR_HALF + 1e-3:
		return false
	var r: float = Vector2(p.y - BAR_Y, p.z - BAR_Z).length()
	return r <= BAR_R + 1e-3


## true, wenn [param p] ein Endpunkt der Achse ist.
static func is_axle_end(p: Vector3) -> bool:
	return absf(absf(p.x) - AXLE_END) < 1e-3 and Vector2(p.y - AXLE_Y, p.z).length() <= BAR_R + 1e-3
