class_name ShopWindow
extends PanelContainer
## Shop-Fenster als Katalogseite „Holzhandel & Bedarf Gebr. Ast“ (M5.10, `docs/FORTSCHRITT.md` 5):
## Kopfbanner mit Logo, vier Reiter (Werkzeuge, Ausrüstung, Fahrzeuge, Verbrauch), Kacheln mit
## Bild, Name, Preis und Kauf-Knopf (Sofortkauf, kein Warenkorb); gesperrte und zu teure
## Artikel sind erkennbar. Rechts die drehbare 3D-Vorschau des gewählten Artikels
## ([ShopPreview]) und der Vergleich mit dem, was der Konzern schon hat (alt → neu).
##
## Daten nur aus [method ShopCatalog.offers]; Käufe und Verbrauch als Befehle über
## [method GameManager.submit] (`shop_buy`, `consume`). Ersetzt die provisorische Liste aus
## M5.8 (`MerchantList`). Das Gebäude in der Welt folgt später; bis dahin öffnet das Tab-Menü
## („Händler“) dieses Fenster.

## Wird ausgelöst, wenn der Spieler „Schließen“ drückt.
signal closed
## Ergebnis eines Kaufs oder Verbrauchs (die Händler-Figur reagiert darauf, M5.10 B3).
signal result(ok: bool)

const REFRESH_S: float = 0.25
const TABS: Array[String] = [
	DefsProgress.CAT_TOOL,
	DefsProgress.CAT_GEAR,
	DefsProgress.CAT_VEHICLE,
	DefsProgress.CAT_CONSUMABLE,
]
const CAT_KEYS: Dictionary[String, String] = {
	DefsProgress.CAT_TOOL: "MERCHANT_CAT_TOOL",
	DefsProgress.CAT_GEAR: "MERCHANT_CAT_GEAR",
	DefsProgress.CAT_VEHICLE: "MERCHANT_CAT_VEHICLE",
	DefsProgress.CAT_CONSUMABLE: "MERCHANT_CAT_CONSUMABLE",
}
const COLUMNS: int = 4
## Untergrenzen für schmale Fenster (Fensterbreite in Pixeln ab dem Layout 2 Spalten; 1600x900
## Inhaltsgröße liefert bei 1280x720 nur etwa 1490 Breite, bei 1024x768 deutlich weniger).
const MIN_COLUMNS: int = 2
const MIN_DETAIL_W: float = 260.0
const MIN_TAB_W: float = 112.0
const TILE_MIN_W: float = 150.0
## Breite, die neben Raster und Detailspalte für Ränder, Rahmen und Bildlaufleiste bleibt.
const GRID_PAD: float = 80.0
## Breite, die neben den Reitern für Kasse, Schließen-Knopf und Abstände bleibt.
const TABS_PAD: float = 440.0
## Tasten-Hinweise der Fußleiste, solange das Fenster offen ist (Taste, Text-Key).
const HELP: Array[Array] = [
	["LMB", "SHOP_HELP_SELECT"],
	["TREE_KEY_DRAG", "SHOP_HELP_ROTATE"],
	["Tab", "SHOP_HELP_CLOSE"],
]
const BANNER_H: float = 120.0
const DETAIL_W: float = 440.0
const TILE_ICON: float = 100.0
const CREAM: Color = Color(0.965, 0.937, 0.851, 1.0)
const NO_VALUE: String = "–"

## Gewählter Reiter (`DefsProgress.CAT_*`) und Artikel ("" = keiner).
var category: String = DefsProgress.CAT_TOOL
var selected: String = ""

var _offers: Array[ShopCatalog.Offer] = []
var _signature: String = ""
var _refresh_left: float = 0.0
var _tab_buttons: Dictionary[String, Button] = {}
var _tab_badges: Dictionary[String, Label] = {}
var _tab_badge_boxes: Dictionary[String, Control] = {}
var _title: Label
var _note: Label
var _cash: Label
var _rank: Label
var _grid: GridContainer
var _scroll: ScrollContainer
var _reveal: bool = true
var _empty: Label
var _detail: Control
var _preview: ShopPreview
var _d_name: Label
var _d_desc: Label
var _d_cmp_title: Label
var _cmp: VBoxContainer
var _d_price: Label
var _d_status: Label
var _d_buy: Button
var _d_use: Button
var _close: Button


func _init() -> void:
	name = "ShopWindow"
	add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 18))
	var page: VBoxContainer = VBoxContainer.new()
	page.add_theme_constant_override("separation", 10)
	add_child(page)
	page.add_child(_build_banner())
	page.add_child(_build_tabs())
	var body: HBoxContainer = HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	body.add_child(_build_grid())
	_detail = _build_detail()
	body.add_child(_detail)


func _ready() -> void:
	_retranslate()
	var par: Control = get_parent() as Control
	if par != null and not par.resized.is_connected(_fit):
		par.resized.connect(_fit)
	_fit()
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_retranslate()
		_signature = ""
		refresh()
	elif what == NOTIFICATION_RESIZED and is_node_ready():
		_fit()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_S
		refresh()


## Breite, die das Fenster laut Ankern und Rändern im Elternknoten bekommt (ohne Mindestgrößen:
## `size.x` wächst mit den Kindern und taugt als Maß nicht); ohne Eltern-Control `size.x`.
func _available_w() -> float:
	var par: Control = get_parent() as Control
	if par == null:
		return size.x
	return par.size.x * (anchor_right - anchor_left) + offset_right - offset_left


## Passt Reiterbreite, Detailspalte und Spaltenzahl des Rasters an die Fensterbreite an, damit
## nichts über den Rand ragt (die Mindestgröße der Kinder darf die Fensterbreite nie übersteigen).
func _fit() -> void:
	var w: float = _available_w()
	if w <= 0.0:
		return
	var detail_w: float = clampf(w * 0.3, MIN_DETAIL_W, DETAIL_W)
	_detail.custom_minimum_size.x = detail_w
	var cols: int = clampi(floori((w - detail_w - GRID_PAD) / TILE_MIN_W), MIN_COLUMNS, COLUMNS)
	var tab_w: float = clampf((w - TABS_PAD) / TABS.size(), MIN_TAB_W, 200.0)
	for cat: String in TABS:
		_tab_buttons[cat].custom_minimum_size.x = tab_w
	if cols != _grid.columns:
		_grid.columns = cols


# --- Aufbau ----------------------------------------------------------------------------------


func _build_banner() -> Control:
	var frame: PanelContainer = PanelContainer.new()
	frame.name = "Banner"
	frame.custom_minimum_size = Vector2(0, BANNER_H)
	frame.clip_contents = true
	var sb: StyleBoxFlat = ToonTheme.box(CREAM, ToonTheme.COLOR_INK, 8, 4)
	sb.set_content_margin_all(0.0)
	frame.add_theme_stylebox_override("panel", sb)
	var pic: TextureRect = TextureRect.new()
	pic.name = "Picture"
	var tex: Texture2D = load(ShopArt.BANNER) as Texture2D
	if tex != null:
		# Streifen mit Händler und Werkzeugwand (rechts) und Himmel für den Titel (links).
		var at: AtlasTexture = AtlasTexture.new()
		at.atlas = tex
		var w: float = tex.get_width()
		var h: float = minf(tex.get_height(), w * BANNER_H / 1500.0)
		at.region = Rect2(0.0, tex.get_height() * 0.27, w, h)
		pic.texture = at
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(pic)
	var over: MarginContainer = MarginContainer.new()
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_theme_constant_override("margin_left", 14)
	over.add_theme_constant_override("margin_top", 6)
	over.add_theme_constant_override("margin_bottom", 6)
	frame.add_child(over)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.add_child(row)
	var logo: TextureRect = TextureRect.new()
	logo.name = "Logo"
	logo.texture = load(ShopArt.LOGO) as Texture2D
	logo.custom_minimum_size = Vector2(BANNER_H - 8.0, 0)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(logo)
	var plaque: PanelContainer = PanelContainer.new()
	plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ps: StyleBoxFlat = ToonTheme.box(Color(ToonTheme.COLOR_INK, 0.7), Color(0, 0, 0, 0), 14, 0)
	ps.set_content_margin_all(10.0)
	ps.content_margin_left = 18.0
	ps.content_margin_right = 18.0
	plaque.add_theme_stylebox_override("panel", ps)
	row.add_child(plaque)
	var texts: VBoxContainer = VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", 0)
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plaque.add_child(texts)
	_title = ToonTheme.world_label(34, ToonTheme.COLOR_PAPER, 700)
	_title.name = "Title"
	texts.add_child(_title)
	_note = ToonTheme.world_label(20, Color(1.0, 0.93, 0.62), 600)
	_note.name = "Note"
	texts.add_child(_note)
	return frame


func _build_tabs() -> Control:
	var bar: HBoxContainer = HBoxContainer.new()
	bar.name = "Tabs"
	bar.add_theme_constant_override("separation", 10)
	var group: ButtonGroup = ButtonGroup.new()
	for cat: String in TABS:
		var b: Button = ToonTheme.buy_button(0.0, ToonTheme.COLOR_PAPER)
		b.name = "Tab_" + cat
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(200, 56)
		b.clip_text = true
		b.icon = ShopArt.category_icon(cat)
		b.expand_icon = true
		b.add_theme_constant_override("icon_max_width", 40)
		b.add_theme_constant_override("h_separation", 10)
		b.add_theme_font_size_override("font_size", 20)
		var active: StyleBoxFlat = MenuStyle.button_box(ToonTheme.COLOR_SUN, 1)
		active.content_margin_top += 4.0
		b.add_theme_stylebox_override("pressed", active)
		b.add_theme_stylebox_override("hover_pressed", active)
		b.pressed.connect(set_category.bind(cat))
		bar.add_child(b)
		_tab_buttons[cat] = b
		var badge: PanelContainer = PanelContainer.new()
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.offset_left = -26.0
		badge.offset_right = 6.0
		badge.offset_top = -9.0
		badge.offset_bottom = 19.0
		var bs: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_CORAL, ToonTheme.COLOR_INK, 14, 3)
		bs.set_content_margin_all(0.0)
		badge.add_theme_stylebox_override("panel", bs)
		var count: Label = ToonTheme.label(16, Color.WHITE, false, 700)
		count.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
		count.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
		badge.add_child(count)
		badge.name = "Badge"
		b.add_child(badge)
		_tab_badges[cat] = count
		_tab_badge_boxes[cat] = badge
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(spacer)
	var info: VBoxContainer = VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.add_theme_constant_override("separation", 0)
	bar.add_child(info)
	_cash = ToonTheme.label(24, ToonTheme.COLOR_ACCENT, false, 700)
	_cash.name = "Cash"
	_cash.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(_cash)
	_rank = ToonTheme.label(15, ToonTheme.COLOR_MUTED)
	_rank.name = "Rank"
	_rank.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_RIGHT
	info.add_child(_rank)
	_close = ToonTheme.buy_button(0.0, ToonTheme.COLOR_CORAL)
	_close.name = "ShopClose"
	_close.custom_minimum_size = Vector2(130, 48)
	_close.pressed.connect(closed.emit)
	bar.add_child(_close)
	return bar


func _build_grid() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "CatalogPanel"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.clip_contents = true
	var sb: StyleBoxFlat = ToonTheme.box(CREAM, ToonTheme.COLOR_INK, 10, 3)
	sb.set_content_margin_all(3.0)
	panel.add_theme_stylebox_override("panel", sb)
	var bg: TextureRect = TextureRect.new()
	bg.name = "Pattern"
	bg.texture = load(ShopArt.BG_TILE) as Texture2D
	bg.stretch_mode = TextureRect.STRETCH_TILE
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(bg)
	var scroll: ScrollContainer = ScrollContainer.new()
	_scroll = scroll
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)
	var bar: VScrollBar = scroll.get_v_scroll_bar()
	var track: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_PAPER_DARK, ToonTheme.COLOR_INK, 7, 2)
	track.set_content_margin_all(0.0)
	bar.add_theme_stylebox_override("scroll", track)
	for grab: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var gs: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_SUN, ToonTheme.COLOR_INK, 7, 2)
		gs.set_content_margin_all(0.0)
		bar.add_theme_stylebox_override(grab, gs)
	bar.custom_minimum_size = Vector2(14, 0)
	var pad: MarginContainer = MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "right", "top", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, 12)
	scroll.add_child(pad)
	var holder: VBoxContainer = VBoxContainer.new()
	pad.add_child(holder)
	_grid = GridContainer.new()
	_grid.name = "Grid"
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	holder.add_child(_grid)
	_empty = ToonTheme.label(20, ToonTheme.COLOR_MUTED, true, 600)
	_empty.name = "Empty"
	_empty.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(_empty)
	return panel


func _build_detail() -> Control:
	var panel: PanelContainer = PanelContainer.new()
	panel.name = "Detail"
	panel.custom_minimum_size = Vector2(DETAIL_W, 0)
	var sb: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_PAPER, ToonTheme.COLOR_INK, 10, 3)
	sb.set_content_margin_all(10.0)
	panel.add_theme_stylebox_override("panel", sb)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)
	var stage: PanelContainer = PanelContainer.new()
	stage.custom_minimum_size = Vector2(0, 150)
	stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ss: StyleBoxFlat = ToonTheme.box(CREAM, ToonTheme.COLOR_INK, 10, 3)
	ss.set_content_margin_all(3.0)
	stage.add_theme_stylebox_override("panel", ss)
	_preview = ShopPreview.new()
	_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage.add_child(_preview)
	box.add_child(stage)
	_d_name = ToonTheme.label(26, ToonTheme.COLOR_INK, true, 700)
	_d_name.name = "DName"
	box.add_child(_d_name)
	_d_desc = ToonTheme.label(16, ToonTheme.COLOR_TEXT, true)
	_d_desc.name = "DDesc"
	box.add_child(_d_desc)
	_d_cmp_title = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	_d_cmp_title.name = "DCompareTitle"
	box.add_child(_d_cmp_title)
	_cmp = VBoxContainer.new()
	_cmp.name = "Compare"
	_cmp.add_theme_constant_override("separation", 2)
	box.add_child(_cmp)
	var grow: Control = Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(grow)
	_d_status = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true)
	_d_status.name = "DStatus"
	box.add_child(_d_status)
	var buy_row: HBoxContainer = HBoxContainer.new()
	buy_row.add_theme_constant_override("separation", 10)
	box.add_child(buy_row)
	_d_price = ToonTheme.label(28, ToonTheme.COLOR_ACCENT, false, 700)
	_d_price.name = "DPrice"
	_d_price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	buy_row.add_child(_d_price)
	_d_use = ToonTheme.buy_button(110.0, ToonTheme.COLOR_PAPER)
	_d_use.name = "DUse"
	_d_use.pressed.connect(func() -> void: consume(selected))
	buy_row.add_child(_d_use)
	_d_buy = ToonTheme.buy_button(150.0, ToonTheme.COLOR_SUN)
	_d_buy.name = "DBuy"
	_d_buy.custom_minimum_size = Vector2(150, 50)
	_d_buy.pressed.connect(func() -> void: buy(selected))
	buy_row.add_child(_d_buy)
	return panel


func _retranslate() -> void:
	_title.text = tr("MERCHANT_TITLE")
	if _note.text == "":
		_note.text = tr("MERCHANT_GREETING")
	_close.text = tr("SHOP_WIN_CLOSE")
	for cat: String in TABS:
		_tab_buttons[cat].text = tr(CAT_KEYS[cat])
	_d_use.text = tr("MERCHANT_USE")
	_preview.set_hint(tr("SHOP_WIN_HINT_DRAG"))


# --- Daten -----------------------------------------------------------------------------------


## Liest Angebote, Kasse und Titel neu; baut Kacheln und Detailansicht nur bei Änderungen neu.
func refresh() -> void:
	if not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	var st: GameState = s.state
	var p: PlayerState = st.player(GameManager.local_player())
	var fmt: NumberFormat = GameManager.number_format
	_cash.text = tr("SHOP_WIN_CASH") % fmt.money(st.capital)
	_rank.text = tr("MERCHANT_RANK") % tr(Company.name_key(s.defs, Company.rank(s.defs, st)))
	var markup: float = ShopAccess.markup(s.defs, ShopAccess.mode(s.defs, st, p))
	_offers = ShopCatalog.offers(s.defs, st, p, markup)
	if markup > 0.0 and _note.text == tr("MERCHANT_GREETING"):
		_note.text = tr("MERCHANT_HOTLINE_NOTE") % roundi(markup * 100.0)
	var sig: String = category
	for o: ShopCatalog.Offer in _offers:
		sig += "|%s,%s,%s,%s,%d" % [o.id, o.owned, o.unlocked, o.affordable, o.count]
		sig += ",%s" % fmt.money(o.cost)
	sig += "|" + selected
	if sig == _signature:
		return
	_signature = sig
	_rebuild(fmt)


## Angebote des Reiters [param cat] in Katalog-Reihenfolge.
func offers_of(cat: String) -> Array[ShopCatalog.Offer]:
	var out: Array[ShopCatalog.Offer] = []
	for o: ShopCatalog.Offer in _offers:
		if o.cat == cat:
			out.append(o)
	return out


func offer(id: String) -> ShopCatalog.Offer:
	for o: ShopCatalog.Offer in _offers:
		if o.id == id:
			return o
	return null


func _rebuild(fmt: NumberFormat) -> void:
	var shown: Array[ShopCatalog.Offer] = offers_of(category)
	if offer(selected) == null or offer(selected).cat != category:
		selected = _default_pick(shown)
	for cat: String in TABS:
		_tab_buttons[cat].set_pressed_no_signal(cat == category)
		var n: int = _affordable_in(cat)
		_tab_badges[cat].text = str(n)
		_tab_badge_boxes[cat].visible = n > 0
	for c: Node in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	for o: ShopCatalog.Offer in shown:
		_grid.add_child(_tile(o, fmt))
	_empty.text = tr("SHOP_WIN_EMPTY") if shown.is_empty() else ""
	_empty.visible = shown.is_empty()
	_fill_detail(offer(selected), fmt)
	if _reveal and selected != "":
		_reveal = false
		_reveal_selected()


## Standard-Auswahl eines Reiters: der erste kaufbare, sonst der erste noch nicht gekaufte, sonst
## der erste Artikel.
func _default_pick(shown: Array[ShopCatalog.Offer]) -> String:
	for o: ShopCatalog.Offer in shown:
		if o.affordable:
			return o.id
	for o: ShopCatalog.Offer in shown:
		if o.unlocked and not o.owned:
			return o.id
	return shown[0].id if not shown.is_empty() else ""


## Scrollt die gewählte Kachel ins Bild (nach dem Layout).
func _reveal_selected() -> void:
	await get_tree().process_frame
	var tile: Control = _grid.get_node_or_null("Tile_" + selected) as Control
	if tile != null:
		_scroll.ensure_control_visible(tile)


func _affordable_in(cat: String) -> int:
	var n: int = 0
	for o: ShopCatalog.Offer in offers_of(cat):
		if o.affordable and cat != DefsProgress.CAT_CONSUMABLE:
			n += 1
		elif cat == DefsProgress.CAT_CONSUMABLE and o.unlocked and o.affordable:
			n += 1
	return n


# --- Kacheln ---------------------------------------------------------------------------------


func _tile(o: ShopCatalog.Offer, fmt: NumberFormat) -> Control:
	var tile: PanelContainer = PanelContainer.new()
	tile.name = "Tile_" + o.id
	tile.custom_minimum_size = Vector2(0, 218)
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var chosen: bool = o.id == selected
	var fill: Color = ToonTheme.COLOR_ROW_LOCKED if not o.unlocked else ToonTheme.COLOR_ROW
	if chosen:
		fill = ToonTheme.COLOR_ROW_CHOSEN
	var sb: StyleBoxFlat = ToonTheme.box(fill, ToonTheme.COLOR_INK, 12, 5 if chosen else 3)
	sb.set_content_margin_all(8.0)
	sb.shadow_color = Color(ToonTheme.COLOR_INK, 0.55)
	sb.shadow_offset = Vector2(0, 3)
	sb.shadow_size = 1
	tile.add_theme_stylebox_override("panel", sb)
	tile.gui_input.connect(_tile_input.bind(o.id))
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tile.add_child(box)
	box.add_child(_tile_icon(o))
	var nm: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, true, 700)
	nm.name = "Name"
	nm.text = tr(o.name_key)
	nm.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	nm.custom_minimum_size = Vector2(60, 40)
	nm.vertical_alignment = VerticalAlignment.VERTICAL_ALIGNMENT_CENTER
	box.add_child(nm)
	var price: Label = ToonTheme.label(20, ToonTheme.COLOR_ACCENT, false, 700)
	price.name = "Price"
	price.text = fmt.money(o.cost)
	price.horizontal_alignment = HorizontalAlignment.HORIZONTAL_ALIGNMENT_CENTER
	if o.owned:
		price.add_theme_color_override("font_color", ToonTheme.COLOR_GOOD)
		price.text = tr("SHOP_WIN_IN_USE") if _in_use(o) else tr("SHOP_WIN_OWNED")
	elif not o.unlocked:
		price.add_theme_color_override("font_color", ToonTheme.COLOR_LOCKED)
	elif not o.affordable:
		price.add_theme_color_override("font_color", ToonTheme.COLOR_BAD)
	box.add_child(price)
	var btn: Button = ToonTheme.buy_button(0.0, ToonTheme.COLOR_SUN)
	btn.name = "Buy"
	btn.text = _buy_text(o)
	btn.disabled = not o.affordable
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.custom_minimum_size = Vector2(0, 38)
	# Lange Sperrtexte („Erst: …“) umbrechen, statt die Kachel zu weiten oder abzuschneiden.
	btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	btn.tooltip_text = btn.text
	btn.add_theme_font_size_override("font_size", 17)
	btn.pressed.connect(buy.bind(o.id))
	box.add_child(btn)
	return tile


## Ist [param o] das Werkzeug, das der Konzern gerade benutzt?
func _in_use(o: ShopCatalog.Offer) -> bool:
	if o.cat != DefsProgress.CAT_TOOL or not o.owned:
		return false
	var defs: Defs = GameManager.defs
	return (
		defs.tools[clampi(GameManager.session.state.tool_level, 0, defs.tools.size() - 1)].id
		== o.id
	)


func _buy_text(o: ShopCatalog.Offer) -> String:
	if o.owned:
		return tr("SHOP_WIN_IN_USE") if _in_use(o) else tr("SHOP_WIN_OWNED")
	if not o.unlocked:
		return tr("MERCHANT_REQ") % tr(o.req_key) if o.req_key != "" else tr("SHOP_WIN_LOCKED")
	return tr("SHOP_WIN_BUY")


func _tile_icon(o: ShopCatalog.Offer) -> Control:
	var holder: Control = Control.new()
	holder.custom_minimum_size = Vector2(0, TILE_ICON)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pic: TextureRect = TextureRect.new()
	pic.name = "Icon"
	pic.texture = ShopArt.icon(o.id)
	pic.set_anchors_preset(Control.PRESET_FULL_RECT)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not o.unlocked:
		pic.modulate = Color(0.55, 0.57, 0.66, 0.8)
	elif o.owned:
		pic.modulate = Color(1, 1, 1, 0.6)
	holder.add_child(pic)
	if not o.unlocked:
		var lock: TextureRect = TextureRect.new()
		lock.name = "Lock"
		lock.texture = ToonTheme.ICON_LOCK
		lock.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		lock.offset_left = -34.0
		lock.offset_bottom = 34.0
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(lock)
	if o.cat == DefsProgress.CAT_CONSUMABLE and o.max_count > 0:
		var badge: PanelContainer = PanelContainer.new()
		badge.name = "StockBadge"
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE)
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		badge.offset_right = -2.0
		badge.offset_top = 2.0
		var bs: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_PAPER, ToonTheme.COLOR_INK, 10, 2)
		bs.content_margin_left = 8.0
		bs.content_margin_right = 8.0
		bs.content_margin_top = 1.0
		bs.content_margin_bottom = 2.0
		badge.add_theme_stylebox_override("panel", bs)
		var stock: Label = ToonTheme.label(14, ToonTheme.COLOR_INK, false, 700)
		stock.name = "Stock"
		stock.text = "%d/%d" % [o.count, o.max_count]
		badge.add_child(stock)
		holder.add_child(badge)
	return holder


func _tile_input(event: InputEvent, id: String) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		select(id)


# --- Auswahl und Detail ------------------------------------------------------------------------


## Wechselt den Reiter auf [param cat] und wählt den ersten Artikel.
func set_category(cat: String) -> void:
	if not TABS.has(cat):
		return
	category = cat
	selected = ""
	_reveal = true
	_signature = ""
	refresh()


## Wählt den Artikel [param id] (Vorschau und Vergleich wechseln); ein zu teurer Artikel
## bekommt den Spruch des Händlers.
func select(id: String) -> void:
	var o: ShopCatalog.Offer = offer(id)
	if o == null:
		return
	if o.cat != category:
		category = o.cat
	selected = id
	_signature = ""
	if o.unlocked and not o.owned and not o.affordable and o.cat != DefsProgress.CAT_CONSUMABLE:
		_note.text = tr("MERCHANT_BROKE")
	refresh()


func preview() -> ShopPreview:
	return _preview


func _fill_detail(o: ShopCatalog.Offer, fmt: NumberFormat) -> void:
	_detail.visible = o != null
	if o == null:
		return
	_preview.show_item(o.id)
	_d_name.text = tr(o.name_key)
	_d_desc.text = tr(o.desc_key) if o.desc_key != "" else ""
	_d_price.text = fmt.money(o.cost)
	var price_color: Color = ToonTheme.COLOR_ACCENT
	if not o.unlocked:
		price_color = ToonTheme.COLOR_LOCKED
	elif not o.affordable and not o.owned:
		price_color = ToonTheme.COLOR_BAD
	_d_price.add_theme_color_override("font_color", price_color)
	if o.owned:
		_d_price.add_theme_color_override("font_color", ToonTheme.COLOR_GOOD)
		_d_price.text = tr("SHOP_WIN_OWNED")
	_d_buy.text = tr("SHOP_WIN_LOCKED") if not o.unlocked else _buy_text(o)
	_d_buy.disabled = not o.affordable
	var single: DefsProgress.ConsumableDef = GameManager.defs.progress.consumable(o.id)
	_d_use.visible = single != null and single.bundle_item == ""
	_d_use.disabled = o.count <= 0
	var status: String = ""
	if not o.unlocked and o.req_key != "":
		status = tr("MERCHANT_REQ") % tr(o.req_key)
	elif o.cat == DefsProgress.CAT_CONSUMABLE and o.max_count > 0:
		status = tr("MERCHANT_STOCK") % [o.count, o.max_count]
	elif o.unlocked and not o.owned and not o.affordable:
		status = tr("SHOP_WIN_MISSING") % fmt.money(o.cost - GameManager.session.state.capital)
	_d_status.text = status
	_d_status.visible = status != ""
	_fill_compare(o, fmt)


func _fill_compare(o: ShopCatalog.Offer, fmt: NumberFormat) -> void:
	for c: Node in _cmp.get_children():
		_cmp.remove_child(c)
		c.queue_free()
	var defs: Defs = GameManager.defs
	var st: GameState = GameManager.session.state
	match o.cat:
		DefsProgress.CAT_TOOL:
			_d_cmp_title.text = tr("SHOP_WIN_CMP_TOOL")
			var now: Defs.ToolDef = defs.tools[clampi(st.tool_level, 0, defs.tools.size() - 1)]
			var next: Defs.ToolDef = null
			for t: Defs.ToolDef in defs.tools:
				if t.id == o.id:
					next = t
			if next != null:
				_cmp_row("SHOP_CMP_MODEL", tr(now.name_key), tr(next.name_key), 0)
				_cmp_row(
					"SHOP_CMP_TREES",
					_dec(now.trees_per_click, fmt),
					_dec(next.trees_per_click, fmt),
					1,
					now.trees_per_click,
					next.trees_per_click
				)
				_cmp_row(
					"SHOP_CMP_SP",
					_dec(now.sp_cost, fmt),
					_dec(next.sp_cost, fmt),
					-1,
					now.sp_cost,
					next.sp_cost
				)
		DefsProgress.CAT_VEHICLE:
			_d_cmp_title.text = tr("SHOP_WIN_CMP_VEHICLE")
			var nv: DefsVehicles.VehicleDef = defs.get_vehicle(o.id)
			var cur: DefsVehicles.VehicleDef = null
			for v: DefsVehicles.VehicleDef in defs.vehicles:
				if Fleet.owns(st, v.id):
					cur = v
			if nv != null:
				_cmp_row(
					"SHOP_CMP_MODEL",
					tr(cur.name_key) if cur != null else NO_VALUE,
					tr(nv.name_key),
					0
				)
				_cmp_row(
					"SHOP_CMP_SPEED",
					_unit(cur.speed_ground if cur != null else -1.0, "m/s", fmt),
					_unit(nv.speed_ground, "m/s", fmt),
					1,
					cur.speed_ground if cur != null else -1.0,
					nv.speed_ground
				)
				_cmp_row(
					"SHOP_CMP_CEILING",
					_ceiling(cur, fmt),
					_ceiling(nv, fmt),
					1,
					cur.ceiling if cur != null else -1.0,
					nv.ceiling
				)
				if nv.tool_trees > 0.0 or (cur != null and cur.tool_trees > 0.0):
					_cmp_row(
						"SHOP_CMP_TOOL_TREES",
						(
							_dec(cur.tool_trees, fmt)
							if cur != null and cur.tool_trees > 0.0
							else NO_VALUE
						),
						_dec(nv.tool_trees, fmt) if nv.tool_trees > 0.0 else NO_VALUE,
						1,
						cur.tool_trees if cur != null and cur.tool_trees > 0.0 else -1.0,
						nv.tool_trees
					)
		DefsProgress.CAT_GEAR:
			_d_cmp_title.text = tr("SHOP_WIN_CMP_GEAR")
			var item: DefsProgress.ShopItemDef = defs.progress.shop_item(o.id)
			if item != null:
				for fx: Defs.EffectDef in item.effects:
					var line: ShopModel.EffectLine = GameManager.session.shop.describe_effect(
						fx, fmt
					)
					var text: String = tr(line.key)
					_cmp_text(text % line.value_text if text.contains("%s") else text)
		_:
			_d_cmp_title.text = ""
	_d_cmp_title.visible = _d_cmp_title.text != ""


func _ceiling(v: DefsVehicles.VehicleDef, fmt: NumberFormat) -> String:
	if v == null:
		return NO_VALUE
	return _unit(v.ceiling, "m", fmt) if v.ceiling > 0.0 else tr("SHOP_CMP_GROUND")


## Eine Vergleichszeile: Beschriftung, alt → neu; [param dir] 1 = größer ist besser, −1 =
## kleiner ist besser, 0 = neutral (Name).
func _cmp_row(
	label_key: String,
	old_text: String,
	new_text: String,
	dir: int,
	old_v: float = -1.0,
	new_v: float = -1.0
) -> void:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Row_" + label_key
	row.add_theme_constant_override("separation", 6)
	var l: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false)
	l.text = tr(label_key)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.clip_text = true
	row.add_child(l)
	var a: Label = ToonTheme.label(16, ToonTheme.COLOR_MUTED, false, 600)
	a.name = "Old"
	a.text = old_text
	row.add_child(a)
	var arrow: Label = ToonTheme.label(16, ToonTheme.COLOR_INK, false, 700)
	arrow.text = "→"
	row.add_child(arrow)
	var n: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, false, 700)
	n.name = "New"
	n.text = new_text
	if dir != 0:
		var gain: float = (new_v - old_v) * dir
		var col: Color = ToonTheme.COLOR_INK
		if old_v < 0.0 or gain > 0.0:
			col = ToonTheme.COLOR_GOOD
		elif gain < 0.0:
			col = ToonTheme.COLOR_BAD
		n.add_theme_color_override("font_color", col)
	row.add_child(n)
	_cmp.add_child(row)


func _cmp_text(text: String) -> void:
	var l: Label = ToonTheme.label(16, ToonTheme.COLOR_GOOD, true, 700)
	l.name = "Effect"
	l.text = text
	_cmp.add_child(l)


## Zahl mit sinnvoll vielen Nachkommastellen (0,0045 / 0,35 / 1,4 / 120), Dezimalzeichen je Sprache.
func _dec(v: float, fmt: NumberFormat) -> String:
	var digits: int = 0
	if v < 0.01:
		digits = 4
	elif v < 0.1:
		digits = 3
	elif v < 1.0:
		digits = 2
	elif v < 10.0:
		digits = 2
	var text: String = String.num(v, digits)
	if text.contains("."):
		text = text.rstrip("0").rstrip(".")
	return text.replace(".", ",") if fmt.is_german() else text


func _unit(v: float, unit: String, fmt: NumberFormat) -> String:
	if v < 0.0:
		return NO_VALUE
	return _dec(v, fmt) + NumberFormat.NBSP + unit


# --- Aktionen --------------------------------------------------------------------------------


## Kauft ein Stück von [param id] (Befehl `shop_buy`). true bei Erfolg.
func buy(id: String) -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.shop_buy(id))
	var fail: String = (
		"MERCHANT_NO_ACCESS" if r.reason == ShopAccess.NO_ACCESS else "MERCHANT_BROKE"
	)
	_note.text = tr("MERCHANT_BUY_OK" if r.ok else fail)
	result.emit(r.ok)
	_signature = ""
	refresh()
	return r.ok


## Nimmt ein Verbrauchsgut ein (Befehl `consume`). true bei Erfolg.
func consume(id: String) -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.consume(id))
	_note.text = tr("MERCHANT_USE_OK" if r.ok else "MERCHANT_USE_FAIL")
	_signature = ""
	refresh()
	return r.ok


## Kacheln des gewählten Reiters (Test und Screenshot).
func tile_ids() -> PackedStringArray:
	var out: PackedStringArray = []
	for c: Node in _grid.get_children():
		out.append(String(c.name).trim_prefix("Tile_"))
	return out


func note_text() -> String:
	return _note.text


## Zeilen der Vergleichsliste (Test).
func compare_rows() -> int:
	return _cmp.get_child_count()
