extends SceneTree
## Schreibt den Farbpaletten-Atlas (M5 Schritt 1) als Bild: oben alle benannten Farben aus
## [Palette] ([method Palette.atlas_colors], 8 Spalten), darunter je Aufstiegsstufe ein
## Streifen mit Himmel oben, Horizont und Nebel ([method Palette.stage_look]) und zuletzt
## der Bodenverlauf des Welt-Feedbacks (frisch -> ausgelaugt, [method WorldMood.ground_color]).
##
## Aufruf:
##   godot --headless -s res://tools/palette_atlas.gd -- --out=build/screenshots/palette_atlas.png

const CELL: int = 48
const COLUMNS: int = 8
const DEFAULT_OUT: String = "build/screenshots/palette_atlas.png"


func _initialize() -> void:
	var out: String = DEFAULT_OUT
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	var img: Image = build_image()
	var path: String = (
		out if out.is_absolute_path() else ProjectSettings.globalize_path("res://" + out)
	)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err: Error = img.save_png(path)
	if err != OK:
		print("PALETTE FEHLER: %s nicht geschrieben (%d)" % [path, err])
		quit(1)
		return
	print(
		(
			"PALETTE: %s (%dx%d, %d Farben)"
			% [out, img.get_width(), img.get_height(), Palette.swatches().size()]
		)
	)
	quit(0)


## Atlas als Bild (sRGB-Farben, ohne Text).
static func build_image() -> Image:
	var atlas: PackedColorArray = Palette.atlas_colors(COLUMNS)
	var rows: int = ceili(float(atlas.size()) / float(COLUMNS))
	var stages: int = Palette.stage_count()
	var w: int = COLUMNS * CELL
	var h: int = (rows + stages + 1) * CELL
	var img: Image = Image.create_empty(w, h, false, Image.FORMAT_RGB8)
	img.fill(Color(0.1, 0.1, 0.12))
	for i: int in atlas.size():
		var x: int = (i % COLUMNS) * CELL
		var y: int = floori(float(i) / float(COLUMNS)) * CELL
		img.fill_rect(Rect2i(x + 2, y + 2, CELL - 4, CELL - 4), atlas[i])
	for s: int in stages:
		var look: Palette.StageLook = Palette.stage_look(float(s))
		var y: int = (rows + s) * CELL
		var third: int = floori(float(w) / 3.0)
		img.fill_rect(Rect2i(0, y + 2, third, CELL - 4), look.sky_top)
		img.fill_rect(Rect2i(third, y + 2, third, CELL - 4), look.sky_horizon)
		img.fill_rect(Rect2i(third * 2, y + 2, w - third * 2, CELL - 4), look.fog)
	var gy: int = (rows + stages) * CELL
	for x: int in w:
		var c: Color = WorldMood.ground_color(float(x) / float(w - 1))
		img.fill_rect(Rect2i(x, gy + 2, 1, CELL - 4), c)
	return img
