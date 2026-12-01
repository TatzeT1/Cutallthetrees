class_name SkillTreeRail
extends RefCounted
## Feste Schilderleiste am linken Rand der Wachstumsstrategie (Paket Q, M5): Sobald die
## Pfad-Schilder links aus dem Bild geschoben sind, zeigt eine schmale Leiste je Pfad Icon und
## investierte Stufen; die Knoten laufen darunter durch, statt am Bildrand angeschnitten zu
## wirken. Mit der Maus über einem Eintrag klappt das Etikett mit dem Pfadnamen aus. Im
## Hochformat bleibt es beim Etikett am Rand ([method draw_tab]). Zeichnet in die übergebene
## Ansicht (nur aus deren [method CanvasItem._draw] aufrufen).

## Breite der Leiste (px, unabhängig vom Zoom).
const WIDTH: float = 62.0
const ICON_PX: float = 38.0
## Fangbereich eines Eintrags um die Spur (px).
const ROW_HALF: float = 40.0


## Leiste mit einem Eintrag je Pfad; [param lanes] = Pfad -> Bildschirm-y der Spur.
static func draw(
	view: Control,
	t: SkillTree,
	lanes: Dictionary[String, float],
	top: float,
	bottom: float,
	hovered_path: String
) -> void:
	var rect: Rect2 = Rect2(Vector2(-24.0, top), Vector2(WIDTH + 24.0, bottom - top))
	view.draw_style_box(ToonTheme.card(ToonTheme.COLOR_PAPER, 18), rect)
	var f: Font = ToonTheme.font(700)
	for path: String in lanes:
		var y: float = lanes[path]
		var c: Vector2 = Vector2(WIDTH * 0.5 - 2.0, y - 12.0)
		var col: Color = ToonTheme.path_color(path)
		view.draw_circle(c, ICON_PX * 0.5 + 4.0, ToonTheme.COLOR_INK)
		view.draw_circle(c, ICON_PX * 0.5 + 1.0, col)
		var icon: Texture2D = SkillIcons.named(SkillTreeView.path_icon(path))
		if icon != null:
			view.draw_texture_rect(
				icon, Rect2(c - Vector2(ICON_PX, ICON_PX) * 0.5, Vector2(ICON_PX, ICON_PX)), false
			)
		var num: String = str(t.invested(path))
		var fs: int = 17
		var ts: Vector2 = f.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var pos: Vector2 = Vector2(c.x - ts.x * 0.5, c.y + ICON_PX * 0.5 + 6.0 + f.get_ascent(fs))
		view.draw_string_outline(
			f, pos, num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, ToonTheme.COLOR_INK
		)
		view.draw_string(f, pos, num, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	if hovered_path != "" and lanes.has(hovered_path):
		draw_tab(view, t, hovered_path, lanes[hovered_path] + 12.0, WIDTH - 8.0)


## Pfad unter dem Bildpunkt [param pos] in der Leiste oder "".
static func hit(lanes: Dictionary[String, float], pos: Vector2) -> String:
	if pos.x < 0.0 or pos.x > WIDTH:
		return ""
	for path: String in lanes:
		if absf(pos.y - (lanes[path] - 12.0)) <= ROW_HALF:
			return path
	return ""


## Etikett mit Pfadname und Stufen, links an [param left] bündig, auf Höhe der Spur [param y].
static func draw_tab(view: Control, t: SkillTree, path: String, y: float, left: float) -> void:
	var f: Font = ToonTheme.font(700)
	var fs: int = 16
	var text: String = "%s  %d" % [view.tr(SkillTree.PATH_KEYS[path]).to_upper(), t.invested(path)]
	var ts: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var rect: Rect2 = Rect2(Vector2(left, y - 46.0), Vector2(ts.x + 66.0, 34.0))
	view.draw_style_box(ToonTheme.card(ToonTheme.path_color(path), 12), rect)
	var icon: Texture2D = SkillIcons.named(SkillTreeView.path_icon(path))
	if icon != null:
		view.draw_texture_rect(icon, Rect2(Vector2(left + 20.0, y - 47.0), Vector2(36, 36)), false)
	view.draw_string(
		f,
		Vector2(left + 60.0, y - 29.0 + f.get_ascent(fs) * 0.5),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		fs,
		ToonTheme.COLOR_INK
	)
