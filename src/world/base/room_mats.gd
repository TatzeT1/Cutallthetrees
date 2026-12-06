class_name RoomMats
extends RefCounted
## Materialien der Basis-Räume (Eingangsflur, Annahme, Werkstatt, Gym; Stilblatt
## `docs/art/ref/raeume/stilblatt.png`): kleine, im Code erzeugte Texturen (Büroteppich, Gipsplatte,
## Deckenplatte, Beton, Wellblech, Sicherheitsstreifen, Dielen, Sperrholz, Lochwand, Gummimatte,
## Balken) und die Bild-Texturen für Poster und Weltkarte. Die Flächen mappen in Weltkoordinaten
## (Triplanar), damit jede Wandlänge ohne UVs richtig gekachelt aussieht. Die Ausbaustufe tönt
## alles heller und sauberer ([constant STAGE_TINT]). Alles ist zwischengespeichert; reine Optik.

const SIZE: int = 96
## Helligkeitsfaktor je Ausbaustufe (1 = Bruchbude: schmutzig, 4 = Labor: sauber).
const STAGE_TINT: PackedFloat32Array = [0.86, 0.94, 1.0, 1.08]
## Kachelgröße (m) je Textur-ID.
const TILE_M: Dictionary[String, float] = {
	"carpet": 2.0,
	"plaster": 2.4,
	"ceiling": 2.4,
	"concrete": 3.0,
	"corrugated": 1.2,
	"hazard": 0.8,
	"planks": 2.0,
	"plywood": 2.4,
	"pegboard": 0.6,
	"rubber": 1.0,
	"beam": 2.0,
}

static var _tex: Dictionary[String, ImageTexture] = {}
static var _mats: Dictionary[String, StandardMaterial3D] = {}
static var _noise: FastNoiseLite = null


## Material der Textur [param id] in Ausbaustufe [param stage] (Weltkoordinaten-Kachelung).
static func tiled(id: String, stage: int) -> StandardMaterial3D:
	var key: String = "t|%s|%d" % [id, stage]
	if _mats.has(key):
		return _mats[key]
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_texture = texture(id)
	var k: float = STAGE_TINT[clampi(stage, 1, 4) - 1]
	m.albedo_color = Color(k, k, k)
	m.roughness = 0.92
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	var s: float = 1.0 / (TILE_M[id] if TILE_M.has(id) else 2.0)
	m.uv1_scale = Vector3(s, s, s)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_mats[key] = m
	return m


## Einfarbiges Material; [param rough] und [param metal] nach Bedarf.
static func flat(color: Color, rough: float = 0.85, metal: float = 0.0) -> StandardMaterial3D:
	var key: String = "f|%s|%.2f|%.2f" % [color.to_html(), rough, metal]
	if _mats.has(key):
		return _mats[key]
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metal
	_mats[key] = m
	return m


## Selbstleuchtendes Material (Lampenflächen); [param energy] > 1 lässt es blühen.
static func glow(color: Color, energy: float) -> StandardMaterial3D:
	var key: String = "g|%s|%.2f" % [color.to_html(), energy]
	if _mats.has(key):
		return _mats[key]
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = color
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	_mats[key] = m
	return m


## Bild-Material mit eigenen UVs (Poster, Weltkarte): Textur [param id] (`poster_a`, `poster_b`,
## `map`), leicht selbstleuchtend, damit es im Raumlicht nicht absäuft.
static func picture(id: String) -> StandardMaterial3D:
	var key: String = "p|" + id
	if _mats.has(key):
		return _mats[key]
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_texture = texture(id)
	m.roughness = 0.8
	m.emission_enabled = true
	m.emission_texture = m.albedo_texture
	m.emission_energy_multiplier = 0.25
	_mats[key] = m
	return m


## Textur [param id] (einmal erzeugt, dann zwischengespeichert).
static func texture(id: String) -> ImageTexture:
	if _tex.has(id):
		return _tex[id]
	var size: int = SIZE
	var img: Image = null
	if id == "poster_a" or id == "poster_b":
		img = _poster(id == "poster_b")
	elif id == "map":
		img = _map()
	else:
		img = Image.create(size, size, true, Image.FORMAT_RGB8)
		for y: int in size:
			for x: int in size:
				var c: Color = _pixel(id, float(x) / float(size), float(y) / float(size))
				img.set_pixel(x, y, c)
		img.generate_mipmaps()
	var t: ImageTexture = ImageTexture.create_from_image(img)
	_tex[id] = t
	return t


# --- Muster ---------------------------------------------------------------------------------


static func _n(u: float, v: float, f: float) -> float:
	if _noise == null:
		_noise = FastNoiseLite.new()
		_noise.seed = 4242
		_noise.frequency = 1.0
	# Nahtlos kacheln: der Rand läuft über Sinus-Einbettung auf einen Zylinder/Torus nicht
	# exakt, daher Rauschen mit ganzzahliger Periode über zwei gespiegelte Abtastungen mischen.
	var a: float = _noise.get_noise_2d(u * f, v * f)
	var b: float = _noise.get_noise_2d((u - 1.0) * f, v * f)
	var c: float = _noise.get_noise_2d(u * f, (v - 1.0) * f)
	var d: float = _noise.get_noise_2d((u - 1.0) * f, (v - 1.0) * f)
	var wu: float = u
	var wv: float = v
	return lerpf(lerpf(a, b, wu), lerpf(c, d, wu), wv)


static func _hash(i: int, j: int) -> float:
	return float(hash(Vector2i(i, j)) % 1000) / 1000.0


static func _shade(base: Color, k: float) -> Color:
	return Color(
		clampf(base.r * k, 0.0, 1.0), clampf(base.g * k, 0.0, 1.0), clampf(base.b * k, 0.0, 1.0)
	)


static func _pixel(id: String, u: float, v: float) -> Color:
	match id:
		"carpet":
			return _carpet(u, v)
		"plaster":
			var seam: bool = fposmod(u * 2.0, 1.0) < 0.018 or fposmod(v * 2.0, 1.0) < 0.018
			var k: float = 1.0 + _n(u, v, 6.0) * 0.07 + _n(u, v, 24.0) * 0.03
			return _shade(Color(0.52, 0.55, 0.55), k * (0.62 if seam else 1.0))
		"ceiling":
			var seam2: bool = fposmod(u * 4.0, 1.0) < 0.03 or fposmod(v * 4.0, 1.0) < 0.03
			var dots: float = 0.07 * _n(u, v, 40.0)
			return _shade(Color(0.62, 0.64, 0.64), (0.6 if seam2 else 1.0) + dots)
		"concrete":
			var k2: float = (
				1.0 + _n(u, v, 4.0) * 0.12 + _n(u, v, 16.0) * 0.06 + _n(u, v, 48.0) * 0.04
			)
			return _shade(Color(0.42, 0.43, 0.43), k2)
		"corrugated":
			var ridge: float = 0.84 + 0.2 * sin(u * TAU * 8.0)
			var streak: float = 1.0 + _n(u, v * 0.3, 10.0) * 0.08
			return _shade(Color(0.29, 0.36, 0.4), ridge * streak)
		"hazard":
			var stripe: bool = fposmod((u + v) * 4.0, 1.0) < 0.5
			var wear: float = 1.0 + _n(u, v, 12.0) * 0.12
			return _shade(Color(0.84, 0.66, 0.1) if stripe else Color(0.07, 0.07, 0.07), wear)
		"planks":
			return _planks(u, v)
		"plywood":
			var seam3: bool = fposmod(u * 2.0, 1.0) < 0.012 or fposmod(v * 2.0, 1.0) < 0.012
			var grain: float = _n(u * 0.25, v, 38.0) * 0.1 + _n(u, v, 5.0) * 0.05
			return _shade(Color(0.74, 0.55, 0.31), (0.62 if seam3 else 1.0) + grain)
		"pegboard":
			var fu: float = fposmod(u * 6.0, 1.0) - 0.5
			var fv: float = fposmod(v * 6.0, 1.0) - 0.5
			var hole: bool = fu * fu + fv * fv < 0.03
			var k3: float = 1.0 + _n(u, v, 18.0) * 0.06
			return _shade(Color(0.12, 0.07, 0.04) if hole else Color(0.66, 0.46, 0.24), k3)
		"rubber":
			var fu2: float = fposmod(u * 8.0, 1.0) - 0.5
			var fv2: float = fposmod(v * 8.0, 1.0) - 0.5
			var knob: float = 0.2 if fu2 * fu2 + fv2 * fv2 < 0.09 else 0.0
			var seam4: bool = u < 0.012 or v < 0.012
			var k4: float = 1.0 + knob + _n(u, v, 30.0) * 0.1
			return _shade(Color(0.1, 0.1, 0.11), k4 * (0.4 if seam4 else 1.0))
		"beam":
			var g: float = _n(u * 0.2, v, 34.0) * 0.14 + _n(u, v, 7.0) * 0.05
			return _shade(Color(0.3, 0.17, 0.09), 1.0 + g)
	return Color(1.0, 0.0, 1.0)


static func _carpet(u: float, v: float) -> Color:
	var fu: float = fposmod(u * 4.0, 1.0)
	var fv: float = fposmod(v * 4.0, 1.0)
	var kind: int = int(_hash(int(u * 4.0), int(v * 4.0)) * 2.0)
	var stripe: int = int((fu if kind == 0 else fv) * 4.0) % 2
	var k: float = 1.0 + (0.28 if stripe == 1 else 0.0) + _n(u, v, 40.0) * 0.1
	var seam: bool = fu < 0.035 or fv < 0.035
	return _shade(Color(0.05, 0.16, 0.18), k * (0.55 if seam else 1.0))


static func _planks(u: float, v: float) -> Color:
	var rows: float = 8.0
	var r: int = int(v * rows)
	var fv: float = fposmod(v * rows, 1.0)
	var tone: float = 0.82 + 0.34 * _hash(r, 7)
	var grain: float = _n(u * 0.3, v, 46.0) * 0.1
	# Stoß der Bretter: ein Querstrich je Brett an versetzter Stelle.
	var joint: float = absf(fposmod(u + _hash(r, 3), 1.0) - 0.5)
	var seam: bool = fv < 0.06 or joint > 0.492
	return _shade(Color(0.5, 0.31, 0.16), (tone + grain) * (0.5 if seam else 1.0))


## Plakat ohne lesbaren Text: Berg, Figur mit erhobenen Armen (Konzern-Motivationsplakat).
static func _poster(red: bool) -> Image:
	var w: int = 72
	var h: int = 100
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var bg: Color = Color(0.45, 0.13, 0.1) if red else Color(0.11, 0.3, 0.28)
	var peak: Color = Color(0.9, 0.62, 0.55) if red else Color(0.86, 0.7, 0.2)
	var fig: Color = Color(0.1, 0.07, 0.06) if red else Color(0.06, 0.12, 0.1)
	for y: int in h:
		for x: int in w:
			var u: float = float(x) / float(w)
			var v: float = float(y) / float(h)
			var c: Color = bg
			if v > 0.3 and absf(u - 0.5) < (v - 0.3) * 0.75:
				c = peak
			if _figure(u, v):
				c = fig
			if u < 0.05 or u > 0.95 or v < 0.035 or v > 0.965:
				c = Color(0.84, 0.8, 0.7)
			img.set_pixel(x, y, c)
	return img


static func _figure(u: float, v: float) -> bool:
	var head: bool = (u - 0.5) * (u - 0.5) * 1.8 + (v - 0.34) * (v - 0.34) < 0.0036
	var body: bool = absf(u - 0.5) < 0.07 and v > 0.4 and v < 0.66
	var legs: bool = absf(absf(u - 0.5) - 0.035) < 0.026 and v >= 0.66 and v < 0.86
	var arm: bool = false
	for sgn: float in [-1.0, 1.0]:
		# Arm vom Schulterpunkt (0,5 ± 0,06, 0,42) schräg nach oben außen.
		var t: float = (0.42 - v) / 0.16
		if t > -0.05 and t < 1.0:
			arm = arm or absf(u - (0.5 + sgn * (0.06 + 0.13 * t))) < 0.03
	return head or body or legs or arm


## Weltkarte: Meer, Landmassen (Rauschen), Gitter, eine Stecknadel; kein Text.
static func _map() -> Image:
	var w: int = 128
	var h: int = 80
	var img: Image = Image.create(w, h, false, Image.FORMAT_RGB8)
	var n: FastNoiseLite = FastNoiseLite.new()
	n.seed = 77
	n.frequency = 0.035
	for y: int in h:
		for x: int in w:
			var u: float = float(x) / float(w)
			var v: float = float(y) / float(h)
			var land: float = n.get_noise_2d(float(x), float(y)) + 0.25 * sin(u * 6.0 + 1.0)
			var c: Color = Color(0.2, 0.42, 0.55)
			if land > 0.12 and v > 0.08 and v < 0.92:
				c = Color(0.42, 0.58, 0.3) if land < 0.38 else Color(0.58, 0.5, 0.34)
			if fposmod(u * 12.0, 1.0) < 0.05 or fposmod(v * 8.0, 1.0) < 0.06:
				c = c.lerp(Color(0.85, 0.88, 0.9), 0.22)
			var pin: float = (u - 0.32) * (u - 0.32) * 2.0 + (v - 0.6) * (v - 0.6)
			if pin < 0.0016:
				c = Color(0.86, 0.15, 0.1)
			if u < 0.02 or u > 0.98 or v < 0.03 or v > 0.97:
				c = Color(0.18, 0.2, 0.22)
			img.set_pixel(x, y, c)
	return img
