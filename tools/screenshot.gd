extends Node
## Rendert eine Szene unter Xvfb (opengl3) und speichert PNGs.
## Aufruf (unter xvfb-run):
##   godot --rendering-driver opengl3 res://tools/screenshot.tscn -- \
##     --scene=res://scenes/main.tscn --out=build/screenshots/main \
##     --sizes=1280x720,1920x1080 --locales=de,en
## Exit-Code 1 bei leerem (einfarbigem) Bild.

const WARMUP_FRAMES: int = 10

var _scene_path: String = "res://scenes/main.tscn"
var _out_prefix: String = "build/screenshots/main"
var _sizes: Array[Vector2i] = [Vector2i(1280, 720), Vector2i(1920, 1080)]
var _locales: PackedStringArray = ["de", "en"]


func _ready() -> void:
	_parse_args()
	var ok: bool = await _run()
	get_tree().quit(0 if ok else 1)


func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			_scene_path = arg.get_slice("=", 1)
		elif arg.begins_with("--out="):
			_out_prefix = arg.get_slice("=", 1)
		elif arg.begins_with("--sizes="):
			_sizes.clear()
			for s: String in arg.get_slice("=", 1).split(","):
				var w: int = s.get_slice("x", 0).to_int()
				var h: int = s.get_slice("x", 1).to_int()
				_sizes.append(Vector2i(w, h))
		elif arg.begins_with("--locales="):
			_locales = arg.get_slice("=", 1).split(",")


func _run() -> bool:
	var packed: PackedScene = load(_scene_path) as PackedScene
	if packed == null:
		push_error("SCREENSHOT: Szene nicht ladbar: %s" % _scene_path)
		return false
	var all_ok: bool = true
	var root: String = ProjectSettings.globalize_path("res://")
	var base_dir: String = root.path_join(_out_prefix.get_base_dir())
	DirAccess.make_dir_recursive_absolute(base_dir)
	for locale: String in _locales:
		TranslationServer.set_locale(locale)
		for size: Vector2i in _sizes:
			get_window().size = size
			get_window().content_scale_size = Vector2i(1600, 900)
			var inst: Node = packed.instantiate()
			add_child(inst)
			for _i: int in WARMUP_FRAMES:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img: Image = get_viewport().get_texture().get_image()
			var file: String = "%s_%s_%dx%d.png" % [_out_prefix, locale, size.x, size.y]
			var abs_path: String = ProjectSettings.globalize_path("res://").path_join(file)
			img.save_png(abs_path)
			var blank: bool = _is_blank(img)
			var note: String = " LEER!" if blank else ""
			print("SCREENSHOT: %s (%dx%d)%s" % [file, img.get_width(), img.get_height(), note])
			if blank:
				all_ok = false
			inst.queue_free()
			await get_tree().process_frame
	return all_ok


func _is_blank(img: Image) -> bool:
	if img.is_empty():
		return true
	var first: Color = img.get_pixel(0, 0)
	var step_x: int = maxi(1, floori(img.get_width() / 32.0))
	var step_y: int = maxi(1, floori(img.get_height() / 32.0))
	for y: int in range(0, img.get_height(), step_y):
		for x: int in range(0, img.get_width(), step_x):
			if not img.get_pixel(x, y).is_equal_approx(first):
				return false
	return true
