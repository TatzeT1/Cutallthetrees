extends Node
## Erzeugt die Shop-Symbole (M5.10): schneidet die 2x2-Raster des Users
## (`assets/ui/shop_src/*.webp`) in Einzel-Symbole und rendert die übrigen aus den
## 3D-Modellen. Ergebnis: `assets/ui/shop/<id>.png` (256 px, RGBA, Tinten-Kontur).
## Aufruf (mit Fenster, Renderer opengl3):
##   godot --rendering-driver opengl3 res://tools/shop_icons.tscn [-- --only=cut|render]

const SRC: String = "res://assets/ui/shop_src/"
const OUT: String = "res://assets/ui/shop/"
const SIZE: int = 256
const RENDER_SIZE: int = 512
## Abstand zum Hintergrund (mittlere RGB-Differenz), bis zu dem ein Pixel Hintergrund ist.
const BG_TOLERANCE: float = 0.075
const OUTLINE_PX: int = 7
const INK: Color = Color(0.09, 0.12, 0.29, 1.0)
## Raster: Datei -> Namen (oben links, oben rechts, unten links, unten rechts).
const GRIDS: Dictionary[String, Array] = {
	"shop_categories": ["cat_tool", "cat_gear", "cat_vehicle", "cat_consumable"],
	"shop_items_a": ["strap", "gloves", "safety_boots", "ear_protection"],
	"shop_items_b": ["fitness_watch", "planting_bag", "gym_pass", "sapling"],
	"shop_items_c": ["beer", "cig", "flask", "beer_crate"],
}


func _ready() -> void:
	var only: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.get_slice("=", 1)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if only != "render":
		_cut_all()
	if only != "cut":
		await _render_all()
	get_tree().quit(0)


func _load(file: String) -> Image:
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(SRC + file + ".webp"))
	img.convert(Image.FORMAT_RGBA8)
	return img


func _cut_all() -> void:
	for file: String in GRIDS:
		var img: Image = _load(file)
		var half: int = img.get_width() >> 1
		var names: Array = GRIDS[file]
		for i: int in 4:
			var q: Image = img.get_region(Rect2i((i % 2) * half, (i >> 1) * half, half, half))
			_save(_cut(q), names[i] as String)
	_save(_cut(_load("shop_logo")), "logo")
	var bg: Image = _load("shop_bg")
	bg.resize(418, 418, Image.INTERPOLATE_LANCZOS)
	bg.save_png(ProjectSettings.globalize_path(OUT + "bg_tile.png"))


## Hintergrund (Flächenfarbe, vom Rand aus) freistellen, auf die Figur zuschneiden, quadratisch.
func _cut(src: Image) -> Image:
	var w: int = src.get_width()
	var h: int = src.get_height()
	var bg: Color = src.get_pixel(4, 4)
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(w * h)
	var stack: PackedInt32Array = PackedInt32Array()
	for x: int in w:
		stack.append(x)
		stack.append((h - 1) * w + x)
	for y: int in h:
		stack.append(y * w)
		stack.append(y * w + w - 1)
	while not stack.is_empty():
		var p: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		if seen[p] != 0:
			continue
		var x: int = p % w
		var y: int = floori(float(p) / w)
		var c: Color = src.get_pixel(x, y)
		if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > BG_TOLERANCE * 3.0:
			continue
		seen[p] = 1
		if x > 0:
			stack.append(p - 1)
		if x < w - 1:
			stack.append(p + 1)
		if y > 0:
			stack.append(p - w)
		if y < h - 1:
			stack.append(p + w)
	var lo: Vector2i = Vector2i(w, h)
	var hi: Vector2i = Vector2i(-1, -1)
	for y: int in h:
		for x: int in w:
			if seen[y * w + x] != 0:
				src.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	# Randpixel der Kontur: helle Mischfarben des Hintergrunds entfernen (Halo).
	for y: int in range(1, h - 1):
		for x: int in range(1, w - 1):
			var c: Color = src.get_pixel(x, y)
			if c.a > 0.0 and seen[y * w + x] == 0:
				var touches: bool = (
					seen[y * w + x - 1] != 0
					or seen[y * w + x + 1] != 0
					or seen[(y - 1) * w + x] != 0
					or seen[(y + 1) * w + x] != 0
				)
				if touches and c.get_luminance() > 0.55:
					src.set_pixel(x, y, Color(c.r, c.g, c.b, 0.0))
	return _square(src, Rect2i(lo, hi - lo + Vector2i.ONE))


## Schneidet [param r] aus [param src], zentriert in ein Quadrat mit 5 % Rand, auf [constant SIZE].
func _square(src: Image, r: Rect2i) -> Image:
	var side: int = maxi(r.size.x, r.size.y)
	var pad: int = roundi(side * 0.05)
	var sq: Image = Image.create(side + 2 * pad, side + 2 * pad, false, Image.FORMAT_RGBA8)
	sq.fill(Color(0, 0, 0, 0))
	sq.blit_rect(src, r, Vector2i(pad + ((side - r.size.x) >> 1), pad + ((side - r.size.y) >> 1)))
	sq.resize(SIZE, SIZE, Image.INTERPOLATE_LANCZOS)
	return sq


func _save(img: Image, id: String) -> void:
	var path: String = ProjectSettings.globalize_path(OUT + id + ".png")
	img.save_png(path)
	print("SHOP_ICONS: ", id, " -> ", path)


func _render_all() -> void:
	var vp: SubViewport = SubViewport.new()
	vp.size = Vector2i(RENDER_SIZE, RENDER_SIZE)
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var cam: Camera3D = Camera3D.new()
	cam.fov = 28.0
	vp.add_child(cam)
	ShopArt.add_lights(vp)
	cam.position = Vector3(0.0, 2.2, 6.2)
	cam.look_at(Vector3.ZERO, Vector3.UP)
	cam.current = true
	for id: String in ShopArt.RENDERED_ICONS:
		var model: Node3D = ShopArt.make_model(id)
		if model == null:
			push_error("SHOP_ICONS: Modell fehlt: " + id)
			continue
		model.rotation.y = deg_to_rad(ShopArt.view_yaw_deg(id))
		vp.add_child(model)
		for _i: int in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img: Image = vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		_save(_outline(img), id)
		vp.remove_child(model)
		model.queue_free()


## Tinten-Kontur um die Silhouette (gleicher Stil wie die Bilder des Users), dann verkleinern.
func _outline(img: Image) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var solid: PackedByteArray = PackedByteArray()
	solid.resize(w * h)
	for y: int in h:
		for x: int in w:
			solid[y * w + x] = 1 if img.get_pixel(x, y).a > 0.5 else 0
	var ring: PackedByteArray = solid.duplicate()
	for _r: int in OUTLINE_PX:
		var next: PackedByteArray = ring.duplicate()
		for y: int in range(1, h - 1):
			for x: int in range(1, w - 1):
				var i: int = y * w + x
				if (
					ring[i] == 0
					and (
						ring[i - 1] != 0 or ring[i + 1] != 0 or ring[i - w] != 0 or ring[i + w] != 0
					)
				):
					next[i] = 1
		ring = next
	var out: Image = Image.create(w, h, false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	var lo: Vector2i = Vector2i(w, h)
	var hi: Vector2i = Vector2i(-1, -1)
	for y: int in h:
		for x: int in w:
			var i: int = y * w + x
			if solid[i] != 0:
				var c: Color = img.get_pixel(x, y)
				out.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))
			elif ring[i] != 0:
				out.set_pixel(x, y, INK)
			else:
				continue
			lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
			hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	return _square(out, Rect2i(lo, hi - lo + Vector2i.ONE))
