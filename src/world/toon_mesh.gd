class_name ToonMesh
extends RefCounted
## Baukasten für Low-Poly-Modelle mit Vertex-Farben im Quaternius-Stil (M5 Teil B):
## kräftige Formen, flache Schattierung, abgeschrägte Kanten, wenige satte Farben. Genutzt
## für das Werkzeug in der Hand ([ToolModels]) und die Cockpitrahmen ([CockpitFrames]).
##
## Alle Teile landen in einem [SurfaceTool]; [method commit] erzeugt ein Mesh mit dem
## gemeinsamen Toon-Material ([method material]): Vertex-Farbe (sRGB), Toon-Licht
## (`toon_light.gdshaderinc`), kein Nebel, keine empfangenen Schatten (wie ein Viewmodel).
##
## Koordinaten in Metern. Alle Bausteine nehmen eine Farbe; Oberseiten werden leicht
## aufgehellt, Unterseiten abgedunkelt (gemalter Cartoon-Look auch bei flachem Licht).

## Shader für alle Toon-Modelle der Ego-Sicht (Werkzeug, Cockpit). Die Farbe kommt aus den
## Vertex-Farben (sRGB); `gloss` legt einen kleinen, harten Glanzpunkt auf (Lack, Metall).
const SHADER_CODE: String = """
shader_type spatial;
render_mode specular_disabled, cull_disabled, fog_disabled, shadows_disabled;
#include "res://src/world/shaders/toon_light.gdshaderinc"
uniform float brightness = 1.0;
uniform float fill = 0.0;
vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
void fragment() {
	ALBEDO = to_linear(COLOR.rgb) * brightness;
	EMISSION = ALBEDO * fill;
	ROUGHNESS = 0.8;
}
"""

static var _material: ShaderMaterial = null
static var _bright: ShaderMaterial = null
static var _cockpit: ShaderMaterial = null

var st: SurfaceTool = SurfaceTool.new()
var _count: int = 0


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)


## Gemeinsames Toon-Material (einmal erzeugt).
static func material() -> ShaderMaterial:
	if _material == null:
		var sh: Shader = Shader.new()
		sh.code = SHADER_CODE
		_material = ShaderMaterial.new()
		_material.shader = sh
		_material.set_shader_parameter("toon_lit", 0.62)
		_material.set_shader_parameter("toon_shadow_level", 0.55)
		_material.set_shader_parameter("toon_rim", 0.22)
	return _material


## Wie [method material], aber heller (Paket-Teile mit dunklen Atlas-Farben, z. B. die
## Space-Kit-Teile vor der Station, die sonst neben dem hellen Rahmen grau wirken).
static func material_bright() -> ShaderMaterial:
	if _bright == null:
		_bright = material().duplicate() as ShaderMaterial
		_bright.set_shader_parameter("brightness", 1.45)
	return _bright


## Wie [method material], mit Grundhelligkeit für Innenräume (Cockpit, Laderaum; Paket Q,
## H9): Flächen, die von der Sonne weg zeigen (Decke, Rückwand), werden nicht mehr fast
## schwarz, die eingebackene Schattierung der Vertex-Farben bleibt sichtbar.
static func material_cockpit() -> ShaderMaterial:
	if _cockpit == null:
		_cockpit = material().duplicate() as ShaderMaterial
		_cockpit.set_shader_parameter("brightness", 0.4)
		_cockpit.set_shader_parameter("fill", 2.1)
	return _cockpit


## Anzahl der bisher angelegten Dreiecke.
func triangle_count() -> int:
	return _count


## Mesh aus allen Teilen (flache Normalen, Toon-Material).
func commit() -> ArrayMesh:
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	if mesh.get_surface_count() > 0:
		mesh.surface_set_material(0, material())
	return mesh


## Dreieck; mit [param n] ≠ 0 wird die Reihenfolge so gedreht, dass die Fläche nach
## [param n] zeigt (Godot: Vorderseite im Uhrzeigersinn, Normale = (c − a) × (b − a)).
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color, n: Vector3 = Vector3.ZERO) -> void:
	var pts: Array[Vector3] = [a, b, c]
	if n != Vector3.ZERO and (c - a).cross(b - a).dot(n) < 0.0:
		pts = [a, c, b]
	for v: Vector3 in pts:
		st.set_color(col)
		st.add_vertex(v)
	_count += 1


func quad(
	a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, n: Vector3 = Vector3.ZERO
) -> void:
	tri(a, b, c, col, n)
	tri(a, c, d, col, n)


## Quader um [param center] mit Kantenlängen [param size], gedreht um [param basis].
func box(center: Vector3, size: Vector3, col: Color, basis: Basis = Basis.IDENTITY) -> void:
	var h: Vector3 = size * 0.5
	var c: Array[Vector3] = []
	for i: int in 8:
		var local: Vector3 = Vector3(
			h.x if i & 1 else -h.x, h.y if i & 2 else -h.y, h.z if i & 4 else -h.z
		)
		c.append(center + basis * local)
	quad(c[4], c[5], c[7], c[6], col, basis.z)
	quad(c[1], c[0], c[2], c[3], col, -basis.z)
	quad(c[5], c[1], c[3], c[7], col, basis.x)
	quad(c[0], c[4], c[6], c[2], col, -basis.x)
	quad(c[6], c[7], c[3], c[2], col.lightened(0.07), basis.y)
	quad(c[0], c[1], c[5], c[4], col.darkened(0.08), -basis.y)


## Quader mit abgeschrägten Kanten (Fase [param bevel], Cartoon-Rundung) um
## [param center], gedreht um [param basis]. 26 Flächen: 6 Seiten, 12 Kanten, 8 Ecken.
func bevel_box(
	center: Vector3, size: Vector3, bevel: float, col: Color, basis: Basis = Basis.IDENTITY
) -> void:
	var h: Vector3 = size * 0.5
	var b: float = clampf(bevel, 0.0, minf(h.x, minf(h.y, h.z)) * 0.95)
	if b <= 1e-5:
		box(center, size, col, basis)
		return
	var inner: Vector3 = h - Vector3(b, b, b)
	var xf: Transform3D = Transform3D(basis, center)
	var axes: Array[Vector3] = [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	# Seitenflächen.
	for a: int in 3:
		for sgn: float in [-1.0, 1.0]:
			var n: Vector3 = axes[a] * sgn
			var u: Vector3 = axes[(a + 1) % 3]
			var v: Vector3 = axes[(a + 2) % 3]
			var p: Array[Vector3] = []
			for k: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				p.append(_bev(xf, inner, b, n + u * k.x + v * k.y, n))
			quad(p[0], p[1], p[2], p[3], shade(col, basis * n), basis * n)
	# Kanten (zwischen zwei Seiten).
	for a: int in 3:
		var u: Vector3 = axes[(a + 1) % 3]
		var v: Vector3 = axes[(a + 2) % 3]
		var w: Vector3 = axes[a]
		for su: float in [-1.0, 1.0]:
			for sv: float in [-1.0, 1.0]:
				var nu: Vector3 = u * su
				var nv: Vector3 = v * sv
				var p0: Vector3 = _bev(xf, inner, b, nu + nv - w, nu)
				var p1: Vector3 = _bev(xf, inner, b, nu + nv + w, nu)
				var p2: Vector3 = _bev(xf, inner, b, nu + nv + w, nv)
				var p3: Vector3 = _bev(xf, inner, b, nu + nv - w, nv)
				var en: Vector3 = basis * (nu + nv).normalized()
				quad(p0, p1, p2, p3, shade(col, en), en)
	# Ecken.
	for i: int in 8:
		var s: Vector3 = Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
		var a0: Vector3 = _bev(xf, inner, b, s, Vector3(s.x, 0, 0))
		var a1: Vector3 = _bev(xf, inner, b, s, Vector3(0, s.y, 0))
		var a2: Vector3 = _bev(xf, inner, b, s, Vector3(0, 0, s.z))
		var cn: Vector3 = basis * s.normalized()
		tri(a0, a1, a2, shade(col, cn), cn)


## Rohr von [param a] nach [param b] mit Radien [param r0], [param r1] und Deckeln.
func tube(
	a: Vector3, b: Vector3, r0: float, r1: float, sides: int, col: Color, caps: bool = true
) -> void:
	var axis: Vector3 = b - a
	if axis.length_squared() < 1e-12:
		return
	axis = axis.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(axis.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var u: Vector3 = axis.cross(ref).normalized()
	var v: Vector3 = axis.cross(u).normalized()
	for i: int in sides:
		var a0: float = TAU * float(i) / float(sides)
		var a1: float = TAU * float(i + 1) / float(sides)
		var d0: Vector3 = u * cos(a0) + v * sin(a0)
		var d1: Vector3 = u * cos(a1) + v * sin(a1)
		var sn: Vector3 = (d0 + d1).normalized()
		quad(a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, shade(col, sn), sn)
		if caps:
			tri(b, b + d0 * r1, b + d1 * r1, col.lightened(0.05), axis)
			tri(a, a + d1 * r0, a + d0 * r0, col.darkened(0.05), -axis)


## Rohr entlang mehrerer Punkte (gleicher Radius), Gelenke mit Kugeln geschlossen.
func path(pts: Array[Vector3], r: float, sides: int, col: Color) -> void:
	for i: int in pts.size() - 1:
		tube(pts[i], pts[i + 1], r, r, sides, col, false)
	for p: Vector3 in pts:
		sphere(p, r, col, maxi(sides, 4), maxi(int(sides / 2.0), 2))


## Kugel (UV, [param seg] Segmente × [param rings] Ringe), optional gestaucht.
func sphere(
	center: Vector3,
	r: float,
	col: Color,
	seg: int = 8,
	rings: int = 5,
	squash: Vector3 = Vector3.ONE
) -> void:
	for j: int in rings:
		var t0: float = PI * float(j) / float(rings)
		var t1: float = PI * float(j + 1) / float(rings)
		for i: int in seg:
			var p0: float = TAU * float(i) / float(seg)
			var p1: float = TAU * float(i + 1) / float(seg)
			var a: Vector3 = sph(t0, p0) * squash
			var b: Vector3 = sph(t0, p1) * squash
			var c: Vector3 = sph(t1, p1) * squash
			var d: Vector3 = sph(t1, p0) * squash
			var on: Vector3 = (a + b + c + d).normalized()
			var col_s: Color = shade(col, on)
			if j == 0:
				tri(center + a * r, center + c * r, center + d * r, col_s, on)
			elif j == rings - 1:
				tri(center + a * r, center + b * r, center + c * r, col_s, on)
			else:
				quad(center + a * r, center + b * r, center + c * r, center + d * r, col_s, on)


## Ring (Torus) um [param center] in der Ebene senkrecht zu [param axis].
func ring(
	center: Vector3,
	axis: Vector3,
	radius: float,
	thickness: float,
	col: Color,
	seg: int = 24,
	sides: int = 6
) -> void:
	var n: Vector3 = axis.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(n.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var u: Vector3 = n.cross(ref).normalized()
	var v: Vector3 = n.cross(u).normalized()
	for i: int in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		var c0: Vector3 = u * cos(a0) + v * sin(a0)
		var c1: Vector3 = u * cos(a1) + v * sin(a1)
		for k: int in sides:
			var b0: float = TAU * float(k) / float(sides)
			var b1: float = TAU * float(k + 1) / float(sides)
			var q: Array[Vector3] = []
			# Ecken des Viereck-Stücks: (Ring-Winkel, Rohr-Winkel) = (0,0), (1,0), (1,1), (0,1).
			for e: int in 4:
				var cdir: Vector3 = c1 if e == 1 or e == 2 else c0
				var b: float = b1 if e >= 2 else b0
				var off: Vector3 = cdir * cos(b) + n * sin(b)
				q.append(center + cdir * radius + off * thickness)
			var nrm: Vector3 = (
				(c0 + c1).normalized() * cos((b0 + b1) * 0.5) + n * sin((b0 + b1) * 0.5)
			)
			quad(q[0], q[1], q[2], q[3], shade(col, nrm), nrm)


## Kreisscheibe (Fächer) mit Normale [param axis], beidseitig sichtbar (cull_disabled).
func disc(center: Vector3, axis: Vector3, radius: float, col: Color, seg: int = 16) -> void:
	var n: Vector3 = axis.normalized()
	var ref: Vector3 = Vector3.FORWARD if absf(n.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var u: Vector3 = n.cross(ref).normalized()
	var v: Vector3 = n.cross(u).normalized()
	for i: int in seg:
		var a0: float = TAU * float(i) / float(seg)
		var a1: float = TAU * float(i + 1) / float(seg)
		tri(
			center,
			center + (u * cos(a0) + v * sin(a0)) * radius,
			center + (u * cos(a1) + v * sin(a1)) * radius,
			col,
			n
		)


## Flaches Vieleck (z. B. Streifen auf einer Fläche), Vorderseite nach [param n].
func poly(pts: Array[Vector3], col: Color, n: Vector3 = Vector3.ZERO) -> void:
	for i: int in range(1, pts.size() - 1):
		tri(pts[0], pts[i], pts[i + 1], col, n)


## Keil/Prisma: Grundfläche [param base] (4 Punkte) nach oben um [param up] verschoben,
## oben um [param taper] (0..1) zur Mitte verjüngt.
func prism(base: Array[Vector3], up: Vector3, taper: float, col: Color) -> void:
	var c: Vector3 = (base[0] + base[1] + base[2] + base[3]) * 0.25
	var top: Array[Vector3] = []
	for p: Vector3 in base:
		top.append(p.lerp(c, clampf(taper, 0.0, 1.0)) + up)
	var upn: Vector3 = up.normalized()
	quad(base[3], base[2], base[1], base[0], col.darkened(0.08), -upn)
	quad(top[0], top[1], top[2], top[3], col.lightened(0.07), upn)
	for i: int in 4:
		var j: int = (i + 1) % 4
		var side: Vector3 = ((base[i] + base[j]) * 0.5 - c).normalized()
		quad(base[i], base[j], top[j], top[i], shade(col, side), side)


## Punkt auf der Fase: Ecke des inneren Quaders (Vorzeichen [param s]) plus Versatz um
## [param b] entlang [param n] (Normale der Fläche, Kante oder Ecke).
static func _bev(xf: Transform3D, inner: Vector3, b: float, s: Vector3, n: Vector3) -> Vector3:
	return xf * (s * inner + n * b)


static func sph(theta: float, phi: float) -> Vector3:
	return Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))


## Gemalte Schattierung: Oberseiten heller, Unterseiten dunkler (Normale [param n]).
static func shade(col: Color, n: Vector3) -> Color:
	var up: float = n.normalized().y
	if up > 0.0:
		return col.lightened(0.08 * up)
	return col.darkened(0.1 * -up)
