class_name BuildHotbar
extends PanelContainer
## Schnellleiste des Bau-Modus unten in der Mitte (M5.9 Paket UI, Fabrik-Umbau Paket A;
## `docs/PLAN_FABRIK_UMBAU.md` 2.1 Punkt 2): zehn Plätze auf den Tasten 1 bis 9 und 0, je mit
## Vorschaubild, Name und Preis; darunter die Beschreibung des gewählten Teils. Das Q-Menü belegt
## die Plätze um. Gesperrte Teile bleiben sichtbar (grau, Schloss) und nennen den Knoten, der sie
## freischaltet; Teile, die das Kapital nicht hergibt, zeigen die Münze neben dem Preis (Form +
## Icon, nicht nur Farbe). Im Abriss- und Blaupausen-Modus steht über den Plätzen ein Banner. Neu
## gebaut wird nur, wenn sich etwas ändert ([member signature]).

const CHIP_WIDTH: float = 106.0
const THUMB_PX: float = 50.0

## Zustand, aus dem die Tafeln zuletzt gebaut wurden (Tests).
var signature: String = ""
## Text der Beschreibungszeile (Tests).
var detail_text: String = ""
## Vorschaubilder (die Oberfläche teilt sie mit dem Menü); null = Symbole.
var thumbs: BuildThumbs = null

var _chips: HBoxContainer
var _detail: Label
var _banner: HBoxContainer
var _banner_label: Label
var _banner_glyph: BuildGlyph


func _init() -> void:
	name = "BuildHotbar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 16)
	style.content_margin_left = 12.0
	style.content_margin_right = 12.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 10.0
	add_theme_stylebox_override("panel", style)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	_banner = HBoxContainer.new()
	_banner.add_theme_constant_override("separation", 8)
	_banner.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner_glyph = BuildGlyph.new(BuildText.GLYPH_BLOCK, ToonTheme.COLOR_BAD, 22.0)
	_banner.add_child(_banner_glyph)
	_banner_label = ToonTheme.label(20, ToonTheme.COLOR_BAD, false, 700)
	_banner.add_child(_banner_label)
	col.add_child(_banner)
	_chips = HBoxContainer.new()
	_chips.add_theme_constant_override("separation", 5)
	_chips.alignment = BoxContainer.ALIGNMENT_CENTER
	_chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_chips)
	_detail = ToonTheme.label(16, ToonTheme.COLOR_MUTED, true)
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.custom_minimum_size = Vector2(760, 0)
	col.add_child(_detail)


## Tafeln nach dem Stand von [param t] neu zeichnen, wenn sich etwas geändert hat.
func refresh(t: BuildTool) -> void:
	var list: Array[BuildPalette.Entry] = t.slot_entries()
	var money: float = t.session.state.capital
	var cur: BuildPalette.Entry = t.current()
	var sig: String = (
		"%d|%s|%d|%s|%s"
		% [
			t.bar_slot,
			t.current_type(),
			t.mode,
			_entry_sig(list, money),
			(cur.label + str(cur.unlocked)) if cur != null else ""
		]
	)
	if sig == signature:
		return
	signature = sig
	_build_banner(t)
	_build_chips(t, list, money)
	_build_detail(t)


func _entry_sig(list: Array[BuildPalette.Entry], money: float) -> String:
	var parts: PackedStringArray = []
	for e: BuildPalette.Entry in list:
		parts.append(
			"%s:%d:%d:%s:%d" % [e.type, int(e.unlocked), int(e.price <= money), e.label, e.count]
		)
	return ",".join(parts)


func _build_banner(t: BuildTool) -> void:
	_banner.visible = t.mode != BuildTool.Mode.PLACE
	if t.mode == BuildTool.Mode.DEMOLISH:
		_banner_label.text = tr("BUILD_MODE_DEMOLISH")
		_banner_glyph.glyph = BuildText.GLYPH_BAD
	elif t.mode == BuildTool.Mode.COPY:
		_banner_label.text = tr("BUILD_MODE_COPY")
		_banner_glyph.glyph = BuildText.GLYPH_BLOCK


func _clear(box: Container) -> void:
	for c: Node in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _build_chips(t: BuildTool, list: Array[BuildPalette.Entry], money: float) -> void:
	_clear(_chips)
	var picked: String = t.current_type()
	for i: int in list.size():
		var on: bool = (
			t.mode == BuildTool.Mode.PLACE and list[i].type != "" and list[i].type == picked
		)
		_chips.add_child(_chip(i, list[i], on, money, t))


## Der Platz [param i] ([param e].type leer = frei): Tastenkappe, Bild, Name, Preis.
func _chip(i: int, e: BuildPalette.Entry, on: bool, money: float, t: BuildTool) -> PanelContainer:
	var chip: PanelContainer = PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.custom_minimum_size = Vector2(CHIP_WIDTH, 0)
	var free: bool = e.type == ""
	var bg: Color = ToonTheme.COLOR_ROW_LOCKED if not e.unlocked or free else ToonTheme.COLOR_ROW
	if on:
		bg = ToonTheme.COLOR_ROW_CHOSEN if e.unlocked else ToonTheme.COLOR_ROW_LOCKED
	var st: StyleBoxFlat = ToonTheme.box(
		bg,
		ToonTheme.COLOR_INK if e.unlocked and not free else ToonTheme.COLOR_LOCKED,
		10,
		4 if on else 2
	)
	st.content_margin_left = 5.0
	st.content_margin_right = 5.0
	st.content_margin_top = 4.0
	st.content_margin_bottom = 5.0
	if on:
		st.shadow_color = Color(ToonTheme.COLOR_INK, 0.9)
		st.shadow_offset = Vector2(0, 3)
		st.shadow_size = 1
	chip.add_theme_stylebox_override("panel", st)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_child(col)
	var cap_row: HBoxContainer = HBoxContainer.new()
	cap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cap_row.add_child(ToonTheme.key_cap(str((i + 1) % 10), 12))
	col.add_child(cap_row)
	if free:
		var gap: Control = Control.new()
		gap.custom_minimum_size = Vector2(THUMB_PX, THUMB_PX + 48.0)
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(gap)
		return chip
	col.add_child(_thumb(e, t))
	var shown: String = e.label if e.label != "" else _short_name(e)
	# Zweizeiliger Umbruch statt Auslassungspunkten (R4-09); Höhe für zwei Zeilen reserviert.
	var name_label: Label = ToonTheme.label(
		12 if shown.length() <= 13 else 11,
		ToonTheme.COLOR_INK if e.unlocked else ToonTheme.COLOR_LOCKED,
		true,
		700
	)
	name_label.text = shown
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_label.max_lines_visible = 2
	name_label.custom_minimum_size = Vector2(CHIP_WIDTH - 12.0, 30.0)
	col.add_child(name_label)
	var foot: HBoxContainer = HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("separation", 4)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(foot)
	if e.is_item():
		var count: Label = ToonTheme.label(
			14, ToonTheme.COLOR_INK if e.count > 0 else ToonTheme.COLOR_LOCKED, false, 700
		)
		count.text = tr("HOTBAR_COUNT") % e.count
		foot.add_child(count)
	elif not e.unlocked:
		foot.add_child(BuildGlyph.new(BuildText.GLYPH_LOCK, ToonTheme.COLOR_LOCKED, 16.0))
	elif not e.is_blueprint():
		var affordable: bool = e.price <= money
		if not affordable:
			foot.add_child(BuildGlyph.new(BuildText.GLYPH_MONEY, ToonTheme.COLOR_BAD, 16.0))
		var price: Label = ToonTheme.label(
			13, ToonTheme.COLOR_INK if affordable else ToonTheme.COLOR_BAD, false, 600
		)
		price.text = GameManager.number_format.money(e.price) if e.price > 0.0 else tr("BUILD_FREE")
		foot.add_child(price)
	return chip


## Kurzname für die Schnellleiste: eigener Key `<NAME>_SHORT`, falls vorhanden.
func _short_name(e: BuildPalette.Entry) -> String:
	var short_key: String = e.name_key + "_SHORT"
	var short_text: String = tr(short_key)
	return short_text if short_text != short_key else tr(e.name_key)


func _thumb(e: BuildPalette.Entry, t: BuildTool) -> Control:
	var tex: Texture2D = null
	if e.is_item():
		tex = ShopArt.icon(e.item)
	elif thumbs != null:
		tex = thumbs.texture(t.session.defs.factory3, e.type)
	var holder: CenterContainer = CenterContainer.new()
	holder.custom_minimum_size = Vector2(THUMB_PX, THUMB_PX)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if tex != null:
		var r: TextureRect = TextureRect.new()
		r.texture = tex
		r.custom_minimum_size = Vector2(THUMB_PX, THUMB_PX)
		r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if not e.unlocked:
			r.modulate = Color(0.62, 0.62, 0.68, 0.85)
		holder.add_child(r)
	else:
		holder.add_child(
			BuildGlyph.new(BuildText.GLYPH_BLOCK, ToonTheme.COLOR_LOCKED, THUMB_PX * 0.4)
		)
	return holder


func _build_detail(t: BuildTool) -> void:
	detail_text = ""
	var e: BuildPalette.Entry = t.current()
	if e != null:
		if not e.unlocked:
			detail_text = BuildText.lock_hint(t.session.defs, e.unlock_id, tr)
		elif e.is_blueprint():
			detail_text = tr("BUILD_BP_PASTE_HINT")
		else:
			var desc: String = BuildText.part_desc_key(e.type)
			detail_text = tr(desc) if tr(desc) != desc else ""
	_detail.text = detail_text
	_detail.visible = detail_text != ""
