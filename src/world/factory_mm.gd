class_name FactoryMm
extends RefCounted
## Hilfen für MultiMeshes des Werks (M5.9 Teil 2, Paket E): Instanzpuffer direkt füllen (12
## Floats je Transformation, optional 4 für die Farbe) statt je Instanz einen Aufruf.

const XF: int = 12
const XFC: int = 16


## Neues MultiMeshInstance3D mit [param mesh] und Platz für [param capacity] Instanzen
## (sichtbar 0). [param colors]: Farbe je Instanz.
static func make(
	mesh: Mesh, capacity: int, colors: bool, shadows: bool, node_name: String
) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = colors
	mm.mesh = mesh
	mm.instance_count = maxi(capacity, 1)
	mm.visible_instance_count = 0
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.cast_shadow = (
		GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if shadows
		else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	)
	inst.extra_cull_margin = 4.0
	return inst


## Schreibt [param xf] als Instanz [param i] in [param buf] (ohne Farbe).
static func put(buf: PackedFloat32Array, i: int, xf: Transform3D) -> void:
	var o: int = i * XF
	var b: Basis = xf.basis
	buf[o] = b.x.x
	buf[o + 1] = b.y.x
	buf[o + 2] = b.z.x
	buf[o + 3] = xf.origin.x
	buf[o + 4] = b.x.y
	buf[o + 5] = b.y.y
	buf[o + 6] = b.z.y
	buf[o + 7] = xf.origin.y
	buf[o + 8] = b.x.z
	buf[o + 9] = b.y.z
	buf[o + 10] = b.z.z
	buf[o + 11] = xf.origin.z


## Wie [method put], mit Farbe (Puffer mit [constant XFC] Floats je Instanz).
static func put_color(buf: PackedFloat32Array, i: int, xf: Transform3D, c: Color) -> void:
	var o: int = i * XFC
	var b: Basis = xf.basis
	buf[o] = b.x.x
	buf[o + 1] = b.y.x
	buf[o + 2] = b.z.x
	buf[o + 3] = xf.origin.x
	buf[o + 4] = b.x.y
	buf[o + 5] = b.y.y
	buf[o + 6] = b.z.y
	buf[o + 7] = xf.origin.y
	buf[o + 8] = b.x.z
	buf[o + 9] = b.y.z
	buf[o + 10] = b.z.z
	buf[o + 11] = xf.origin.z
	buf[o + 12] = c.r
	buf[o + 13] = c.g
	buf[o + 14] = c.b
	buf[o + 15] = c.a


## Transformation als 12 Floats (Zwischenspeicher je Teil).
static func floats(xf: Transform3D) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(XF)
	put(buf, 0, xf)
	return buf


## Setzt den Puffer ([param n] Instanzen) und die Zahl der sichtbaren Instanzen.
static func commit(inst: MultiMeshInstance3D, buf: PackedFloat32Array, n: int) -> void:
	var mm: MultiMesh = inst.multimesh
	var stride: int = XFC if mm.use_colors else XF
	if n > mm.instance_count:
		mm.instance_count = n + (n >> 2) + 8
	if buf.size() != mm.instance_count * stride:
		buf.resize(mm.instance_count * stride)
	mm.buffer = buf
	mm.visible_instance_count = n
	inst.visible = n > 0


## Instanzzahl und Dreiecke je Instanz (Benchmark).
static func tris_of(inst: MultiMeshInstance3D) -> int:
	if inst == null or not inst.visible:
		return 0
	var mm: MultiMesh = inst.multimesh
	var per: int = FactoryMeshes.triangles(mm.mesh)
	return per * mm.visible_instance_count
