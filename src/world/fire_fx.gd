class_name FireFx
extends RefCounted
## Feuer, Glut und Rauch der Brandrodung (Playtest-Runde 2, Paket Q, Teil 4: M4 „Flammen sind
## identische flache Kegel in Reihe, Rauch besteht aus gestapelten Kugeltürmen“).
##
## Ein Mesh je Effekt, alles in einer Fläche mit einem Shader (ein Draw-Call je MultiMesh): Die
## Bewegung rechnet der Shader aus TIME, die CPU setzt nur die Lage. Jede Ecke eines Sprites
## trägt den Ankerpunkt (VERTEX), die Ecke (UV) und in UV2 Art + Zufallswert (x = Art +
## Zufall in [0, 1)) und Größe (y, m im Modellraum). Arten:
## - 0 **Glutbett**: flach am Boden, verkohlt mit glimmenden, pulsierenden Rissen.
## - 1 **Flammenzunge**: aufrecht zur Kamera gedreht, Tropfenform mit wanderndem Rauschen am Rand,
##   drei Farbstufen (Toon: Gelb innen, Orange, Rot außen), flackert in Höhe und Neigung, jede
##   Zunge mit eigenem Takt.
## - 2 **Funke**: kleine leuchtende Glutteilchen, die spiralig aufsteigen und verlöschen.
## - 3 **Rauchschwade**: weiche, ausgefranste Wolke (Rauschen statt Kreis), steigt auf, wächst,
##   driftet mit dem Wind ab und löst sich auf; unten vom Feuer angeleuchtet, oben heller, zwei
##   Schattierungsstufen wie die übrigen Toon-Flächen.
## - 4 **Bodenrauch**: wie Rauchschwade, steigt aber nur ein Fünftel so hoch und dichter (Basis).
## - 5 **Brandfläche**: verkohlter Boden (Gitter über dem Gelände, Ankerpunkte je Ecke, Größe 0),
##   dunkel mit glimmendem Rand: die Front liest sich als Ring, innen ist schon abgebrannt.
## Abwechslung je Instanz über INSTANCE_ID (kein Mesh gleicht dem anderen im selben Bild).

## Höhe (m) einer Rauchsäule bei Skalierung 1 (wie die alte Säule der Statisten).
const SMOKE_HEIGHT: float = 60.0

const SHADER_CODE: String = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform float smoke_rise = 60.0;
uniform float smoke_rate = 0.045;
uniform vec3 smoke_dark : source_color = vec3(0.24, 0.23, 0.26);
uniform vec3 smoke_light : source_color = vec3(0.8, 0.79, 0.83);
uniform float smoke_alpha = 0.97;
uniform vec2 wind = vec2(0.55, 0.2);

varying vec2 v_uv;
varying float v_type;
varying float v_seed;
varying float v_life;

float hash11(float p) {
	return fract(sin(p * 127.1) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.03 + 7.1) * 0.3 + vnoise(p * 4.1 + 2.3) * 0.15;
}

void vertex() {
	float type = floor(UV2.x + 0.001);
	float seed = fract(UV2.x);
	float size = UV2.y;
	float iseed = fract(float(INSTANCE_ID) * 0.6180339 + 0.37);
	float sc = length(MODEL_MATRIX[1].xyz);
	vec3 anchor = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 cam_right = INV_VIEW_MATRIX[0].xyz;
	vec3 cam_up = INV_VIEW_MATRIX[1].xyz;
	vec2 c = UV - vec2(0.5);
	vec3 world = anchor;
	float life = 0.0;
	float t = TIME + iseed * 37.0 + seed * 11.0;
	if (type < 0.5 || type > 4.5) {
		// Glutbett/Brandfläche: flach am Boden (Instanz-Drehung bleibt).
		world = anchor + (MODEL_MATRIX * vec4(c.x * size, 0.03, c.y * size, 0.0)).xyz;
	} else if (type < 1.5) {
		// Flammenzunge: aufrecht, zur Kamera gedreht, flackert in Höhe, Breite und Neigung.
		vec3 to_cam = cam - anchor;
		to_cam.y = 0.0;
		vec3 right = length(to_cam) > 0.01 ? normalize(cross(vec3(0.0, 1.0, 0.0), to_cam)) : cam_right;
		float flick = vnoise(vec2(t * 3.1, seed * 13.0)) * 0.7 + vnoise(vec2(t * 7.3, seed)) * 0.3;
		float h = size * (0.7 + 0.6 * flick);
		float wn = 0.85 + 0.3 * vnoise(vec2(t * 2.2, 5.0 + seed * 9.0));
		float w = size * (0.5 + 0.55 * fract(seed * 7.3)) * wn;
		float lean = (vnoise(vec2(t * 1.3, seed * 3.0)) - 0.5) * 0.9 * UV.y * UV.y;
		world = anchor + (right * (c.x * w + lean * size) + vec3(0.0, 1.0, 0.0) * (UV.y * h)) * sc;
		life = flick;
	} else if (type < 2.5) {
		// Funke: steigt spiralig auf und verlischt.
		life = fract(t * (0.35 + seed * 0.3));
		float ang = seed * 6.283 + life * 5.0;
		vec3 drift = vec3(cos(ang), 0.0, sin(ang)) * (0.4 + life * 1.2);
		drift += vec3(wind.x, 0.0, wind.y) * life * 2.0;
		vec3 center = anchor + (drift + vec3(0.0, life * size * 22.0, 0.0)) * sc;
		float s = size * (1.0 - life * 0.6) * sc;
		world = center + (cam_right * c.x + cam_up * c.y) * s;
	} else {
		// Rauchschwade: steigt auf, wächst, driftet ab, dreht sich langsam.
		float low = step(3.5, type);
		float rise = smoke_rise * mix(1.0, 0.2, low);
		life = fract(TIME * smoke_rate * (0.8 + seed * 0.4) * mix(1.0, 1.7, low) + seed + iseed);
		float up = rise * pow(life, 0.8);
		vec3 drift = vec3(wind.x, 0.0, wind.y) * rise * 0.32 * pow(life, 1.6);
		drift += vec3(sin(seed * 40.0 + life * 3.0), 0.0, cos(seed * 23.0 + life * 2.0)) * size * 0.25;
		vec3 center = anchor + (drift + vec3(0.0, up, 0.0)) * sc;
		float s = size * (0.35 + 1.4 * life) * sc;
		float rot = seed * 6.283 + life * (seed - 0.5) * 2.0;
		vec2 rc = vec2(c.x * cos(rot) - c.y * sin(rot), c.x * sin(rot) + c.y * cos(rot));
		world = center + (cam_right * rc.x + cam_up * rc.y) * s;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(world, 1.0);
	v_uv = UV;
	v_type = type;
	v_seed = fract(seed + iseed);
	v_life = life;
}

void fragment() {
	vec2 c = v_uv - vec2(0.5);
	float r = length(c) * 2.0;
	vec3 col = vec3(1.0);
	float a = 0.0;
	if (v_type > 4.5) {
		// Brandfläche: Asche mit Rissen, glimmender Rand (Front), innen ausgebrannt.
		float n = fbm(v_uv * 7.0 + v_seed * 13.0);
		float rim = smoothstep(0.5, 0.85, r) * (1.0 - smoothstep(0.88, 1.0, r + (n - 0.5) * 0.3));
		float crack = smoothstep(0.5, 0.6, fbm(v_uv * 14.0 + vec2(v_seed * 7.0, TIME * 0.04)));
		float pulse = 0.7 + 0.3 * sin(TIME * 2.0 + n * 12.0);
		vec3 ash = mix(vec3(0.04, 0.035, 0.035), vec3(0.12, 0.09, 0.075), n);
		vec3 glow = mix(vec3(0.9, 0.22, 0.05), vec3(1.0, 0.68, 0.2), crack * pulse);
		float hot = clamp(rim * (0.35 + crack * 0.9) + crack * (1.0 - r) * 0.2, 0.0, 1.0);
		col = mix(ash, glow, hot);
		a = (1.0 - smoothstep(0.72, 1.0, r + (n - 0.5) * 0.35)) * 0.95;
	} else if (v_type < 0.5) {
		float n = fbm(v_uv * 5.0 + v_seed * 17.0);
		float crack = smoothstep(0.55, 0.62, fbm(v_uv * 9.0 + v_seed * 5.0 + vec2(TIME * 0.05)));
		float pulse = 0.65 + 0.35 * sin(TIME * 2.3 + v_seed * 20.0 + n * 6.0);
		float edge = 1.0 - smoothstep(0.55, 1.0, r + (n - 0.5) * 0.4);
		vec3 ash = mix(vec3(0.13, 0.1, 0.09), vec3(0.24, 0.19, 0.16), n);
		vec3 glow = mix(vec3(0.95, 0.3, 0.06), vec3(1.0, 0.72, 0.25), crack * pulse);
		float hot = crack * (1.0 - smoothstep(0.2, 1.0, r));
		col = mix(ash, glow, hot);
		a = edge * 0.92;
	} else if (v_type < 1.5) {
		float y = v_uv.y;
		float x = c.x * 2.0;
		x += (fbm(vec2(y * 2.5 - TIME * 3.2, v_seed * 9.0)) - 0.5) * 0.7 * y;
		x += sin(y * 3.4 + v_seed * 6.283 + TIME * 2.2) * 0.3 * y;
		float w = pow(clamp(1.0 - y, 0.0, 1.0), 0.6 + 0.5 * v_seed) * smoothstep(0.0, 0.18, y + 0.04);
		float inside = 1.0 - abs(x) / max(w, 0.001);
		float ragged = (fbm(vec2(x * 3.0, TIME * 2.0 + v_seed)) - 0.5) * 0.2;
		float tip = 1.0 - smoothstep(0.82, 1.0, y + ragged);
		float heat = inside * (1.05 - y * 0.75) * (0.8 + 0.35 * fract(v_seed * 5.1));
		vec3 red = vec3(0.92, 0.22, 0.06);
		vec3 orange = vec3(1.0, 0.52, 0.1);
		vec3 yellow = vec3(1.0, 0.88, 0.42);
		col = mix(red, orange, smoothstep(0.18, 0.24, heat));
		col = mix(col, yellow, smoothstep(0.5, 0.56, heat));
		a = smoothstep(0.0, 0.08, inside) * tip;
	} else if (v_type < 2.5) {
		float core = 1.0 - smoothstep(0.0, 1.0, r);
		col = mix(vec3(1.0, 0.45, 0.1), vec3(1.0, 0.9, 0.55), core);
		a = core * core * (1.0 - v_life) * 1.4;
	} else {
		float n = fbm(c * 2.6 + vec2(v_seed * 31.0, v_seed * 17.0 - v_life * 1.5));
		float shape = 1.0 - smoothstep(0.5, 1.0, r + (n - 0.5) * 0.7);
		// Schattierung wie eine Kugel, Licht von oben links, zwei Toon-Stufen.
		vec3 nrm = normalize(vec3(c.x * 2.0, -c.y * 2.0, sqrt(max(0.0, 1.0 - r * r)) + 0.2));
		float lit = dot(nrm, normalize(vec3(-0.45, 0.75, 0.5))) + (n - 0.5) * 0.5;
		float band = smoothstep(0.12, 0.2, lit);
		float lowf = step(3.5, v_type);
		vec3 base = mix(smoke_dark, smoke_light, clamp(v_life * (1.2 - 0.6 * lowf) + 0.15, 0.0, 1.0));
		col = base * mix(0.78, 1.08, band);
		// Unten vom Feuer angeleuchtet.
		col = mix(col, vec3(1.0, 0.5, 0.18), (1.0 - smoothstep(0.0, 0.14, v_life)) * 0.55);
		float fade = smoothstep(0.0, 0.05, v_life) * pow(1.0 - v_life, 0.75);
		a = shape * fade * smoke_alpha;
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0);
}
"""

static var _shader: Shader = null
static var _mat: ShaderMaterial = null
static var _puff: ImageTexture = null


## Gemeinsames Material aller Feuer- und Rauch-Meshes.
static func material() -> ShaderMaterial:
	if _mat == null:
		if _shader == null:
			_shader = Shader.new()
			_shader.code = SHADER_CODE
		_mat = ShaderMaterial.new()
		_mat.shader = _shader
		_mat.set_shader_parameter("smoke_rise", SMOKE_HEIGHT)
	return _mat


## Flammengruppe der Brandrodung (Einheit ~2 m, Anker am Boden): Glutbett, drei bis vier
## unterschiedlich große Zungen um die Mitte, aufsteigende Funken.
static func flame_mesh() -> ArrayMesh:
	var b: _Builder = _Builder.new()
	b.sprite(Vector3.ZERO, 0, 0.11, 4.2)
	var tongues: Array[Vector4] = [
		Vector4(0.0, 0.0, 0.0, 2.5),
		Vector4(0.75, 0.0, 0.35, 1.7),
		Vector4(-0.7, 0.0, -0.25, 1.9),
		Vector4(0.15, 0.0, -0.7, 1.35),
		Vector4(-0.3, 0.0, 0.7, 1.2),
	]
	for k: int in tongues.size():
		var tg: Vector4 = tongues[k]
		b.sprite(Vector3(tg.x, tg.y, tg.z), 1, 0.13 + 0.17 * float(k), tg.w)
	for k: int in 7:
		var a: float = float(k) * 2.4
		b.sprite(Vector3(cos(a) * 0.5, 0.4, sin(a) * 0.5), 2, 0.07 + 0.13 * float(k), 0.16)
	return b.commit(Vector3(4.0, 7.0, 4.0))


## Rauchsäule ([constant SMOKE_HEIGHT] m hoch bei Skalierung 1): Feuer am Fuß (Glutbett, Zungen,
## Funken) und [param puffs] Schwaden, die nacheinander aufsteigen.
static func smoke_mesh(puffs: int = 22) -> ArrayMesh:
	var b: _Builder = _Builder.new()
	b.sprite(Vector3.ZERO, 0, 0.31, 13.0)
	for k: int in 5:
		var a: float = float(k) * 1.9
		var r: float = 1.2 + float(k % 3) * 1.1
		b.sprite(
			Vector3(cos(a) * r, 0.0, sin(a) * r), 1, 0.1 + 0.16 * float(k), 5.5 - 0.6 * float(k)
		)
	for k: int in 10:
		var a: float = float(k) * 2.4
		b.sprite(Vector3(cos(a) * 2.0, 1.0, sin(a) * 2.0), 2, 0.05 + 0.09 * float(k), 0.35)
	for k: int in puffs:
		# Phasen gleichmäßig verteilt (eine durchgehende Säule), Größe leicht gestreut.
		var rnd: float = fposmod(float(k) / float(puffs) + 0.013 * float(k % 5), 0.999)
		var a: float = float(k) * 2.4
		b.sprite(
			Vector3(cos(a) * 1.5, 3.0, sin(a) * 1.5), 3, rnd, 12.0 + 6.0 * float((k * 7) % 5) / 4.0
		)
	var reach: float = SMOKE_HEIGHT
	return b.commit(Vector3(reach * 0.75, reach * 1.45, reach * 0.75))


## Nur Rauch ohne Feuer am Fuß ([param puffs] Schwaden, [param low]: Bodenrauch Art 4, steigt nur
## ein Fünftel so hoch). Für den Waldbrand, der sein Feuer selbst setzt ([FireLayout]).
static func smoke_only_mesh(puffs: int, low: bool) -> ArrayMesh:
	var b: _Builder = _Builder.new()
	var kind: int = 4 if low else 3
	for k: int in puffs:
		var rnd: float = fposmod(float(k) / float(puffs) + 0.013 * float(k % 5), 0.999)
		var a: float = float(k) * 2.4
		var rr: float = 1.0 + 2.0 * float(k % 3)
		b.sprite(
			Vector3(cos(a) * rr, 2.0, sin(a) * rr), kind, rnd, 7.0 + 6.0 * float((k * 7) % 5) / 4.0
		)
	var reach: float = SMOKE_HEIGHT
	return b.commit(Vector3(reach * 0.75, reach * 1.45, reach * 0.75))


## Brandfläche: Gitter über dem Gelände (Quadrat [-r, r], [param n] × [param n] Felder) mit Art 5.
## [param ground] gibt für (x, z) lokal die Höhe über dem Anker; die Ecken tragen ihr UV über
## die Scheibe (der Shader rundet sie ab).
static func char_mesh(r_m: float, ground: Callable, n: int = 10) -> ArrayMesh:
	var b: _Builder = _Builder.new()
	var data: Vector2 = Vector2(5.2, 0.0)
	for j: int in n + 1:
		for i: int in n + 1:
			var u: float = float(i) / float(n)
			var v: float = float(j) / float(n)
			var x: float = (u * 2.0 - 1.0) * r_m * 1.08
			var z: float = (v * 2.0 - 1.0) * r_m * 1.08
			b.verts.append(Vector3(x, FireLayout._gy(ground, x, z) + 0.22, z))
			b.uvs.append(Vector2(u, v))
			b.uv2s.append(data)
	for j: int in n:
		for i: int in n:
			var k: int = j * (n + 1) + i
			b.idx.append_array([k, k + 1, k + n + 2, k, k + n + 2, k + n + 1])
	return b.commit(Vector3(r_m * 1.2, 2.0, r_m * 1.2))


## Weiche, ausgefranste Rauchflocke für Partikel (64 × 64, Rauschen statt Kreis, innen hell
## schattiert, Rand durchsichtig); einmal erzeugt.
static func puff_texture() -> ImageTexture:
	if _puff != null:
		return _puff
	var n: int = 64
	var img: Image = Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y: int in n:
		for x: int in n:
			var u: Vector2 = (Vector2(x, y) + Vector2(0.5, 0.5)) / float(n) - Vector2(0.5, 0.5)
			var r: float = u.length() * 2.0
			var nz: float = _fbm(u * 2.2 + Vector2(3.1, 1.7))
			var shape: float = 1.0 - smoothstep(0.35, 1.0, r + (nz - 0.5) * 0.35)
			var lit: float = clampf(0.82 + (-u.x - u.y) * 0.45 + (nz - 0.5) * 0.25, 0.6, 1.0)
			img.set_pixel(x, y, Color(lit, lit, lit, shape))
	# Mipmaps: aus der Ferne sonst krümelige Pixel statt einer weichen Flocke.
	img.generate_mipmaps()
	_puff = ImageTexture.create_from_image(img)
	return _puff


static func _hash(p: Vector2) -> float:
	var h: float = sin(p.dot(Vector2(127.1, 311.7))) * 43758.5453
	return h - floorf(h)


static func _vnoise(p: Vector2) -> float:
	var i: Vector2 = p.floor()
	var f: Vector2 = p - i
	var u: Vector2 = f * f * (Vector2(3.0, 3.0) - 2.0 * f)
	var a: float = _hash(i)
	var b: float = _hash(i + Vector2(1, 0))
	var c: float = _hash(i + Vector2(0, 1))
	var d: float = _hash(i + Vector2(1, 1))
	return lerpf(lerpf(a, b, u.x), lerpf(c, d, u.x), u.y)


static func _fbm(p: Vector2) -> float:
	return _vnoise(p) * 0.55 + _vnoise(p * 2.03 + Vector2(7.1, 7.1)) * 0.3 + _vnoise(p * 4.1) * 0.15


## Sammelt Sprites (je vier Ecken, zwei Dreiecke) für eine Fläche.
class _Builder:
	extends RefCounted
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var uv2s: PackedVector2Array = PackedVector2Array()
	var idx: PackedInt32Array = PackedInt32Array()

	## Sprite der Art [param type] (0–3) am Anker [param at] mit Zufallswert [param rnd]
	## (0..1) und Größe [param size] (m).
	func sprite(at: Vector3, type: int, rnd: float, size: float) -> void:
		var base: int = verts.size()
		var data: Vector2 = Vector2(float(type) + clampf(rnd, 0.0, 0.999), size)
		for corner: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
			verts.append(at)
			uvs.append(corner)
			uv2s.append(data)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

	## Fertiges Mesh; [param extent]: halbe Ausdehnung (x, y nach oben, z) des Hüllquaders, weil
	## der Shader die Sprites aus dem Anker heraus bewegt.
	func commit(extent: Vector3) -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_TEX_UV2] = uv2s
		arrays[Mesh.ARRAY_INDEX] = idx
		var mesh: ArrayMesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(0, FireFx.material())
		mesh.custom_aabb = AABB(
			Vector3(-extent.x, -1.0, -extent.z), Vector3(extent.x * 2.0, extent.y, extent.z * 2.0)
		)
		return mesh
