class_name SkillTreeView
extends Control
## Wachstumsstrategie (M5.5 Teil 5, Konzept 7.1/7.3): Vollbild-Ansicht der Käufe als Spielbrett
## mit vier farbigen Pfaden ab der Konzernzentrale. Ersetzt die Beschaffungs-Leiste.
##
## - Tab (Aktion „toggle_tree“) öffnet und schließt; offen ist die Maus frei, die Welt ruht
##   (die Partie läuft weiter, im Flug hält der Autopilot).
## - Ziehen mit der linken Maustaste oder WASD verschiebt, das Mausrad zoomt (0,5–2,0) auf den
##   Zeiger, die Leertaste springt zum empfohlenen Knoten; Klick auf einen Knoten kauft dessen
##   nächsten Schritt. Beim Öffnen steht die Ansicht auf der aktuellen Stufe.
## - Gezeichnet wird alles in einer Fläche per [method _draw] (eine Control statt hundert
##   Knöpfe): Hintergrundbild, Pfadlinien, Knoten, Rang-Pillen, Preis-Fähnchen, Schilder.
##
## Inhalt und Käufe kommen aus [member GameSession.tree] ([SkillTree]); Positionen aus
## [SkillTreeLayout]. Käufe laufen als Befehl `buy_node` über [method GameManager.submit]
## (Kaufmodus als Argument).

## Ansicht geöffnet oder geschlossen.
signal toggled(open: bool)

const ACTION_TOGGLE: String = "toggle_tree"
const ZOOM_MIN: float = 0.5
const ZOOM_MAX: float = 2.0
const ZOOM_STEP: float = 1.12
## Verschieben per Tastatur (Bildpunkte pro Sekunde).
const PAN_SPEED: float = 900.0
## Ab so viel Bewegung (px) ist ein Klick ein Ziehen.
const DRAG_THRESHOLD: float = 6.0
## Platz für Kopf- und Fußzeile (px) beim Einpassen.
const HEADER_H: float = 78.0
const FOOTER_H: float = 58.0
## Seitenabstand des Shop-Fensters über dem Baum.
const SHOP_MARGIN: float = 44.0
const BG_PATH: String = "res://assets/ui/backgrounds/skill_paths_bg.jpg"
const SIGN_PATH: String = "res://assets/ui/hud/signboard.png"
const POP_S: float = 0.35
const COIN_S: float = 0.65
const COLOR_DIM: Color = Color(0.06, 0.08, 0.18, 0.56)
const COLOR_GREY: Color = Color(0.74, 0.74, 0.78)
## Breite eines Pfad-Schilds bei Zoom 1 (px).
const SIGN_W: float = 230.0
## Halbe Breite der Etiketten unter einem Knoten bei Zoom 1 (für den Leistenrand).
const LABEL_HALF: float = 46.0

## true = geöffnet.
var is_open: bool = false
## Darf die Ansicht aufgehen? (Hauptszene: nicht über Dialogen.) Schließen geht immer.
var can_open: Callable = Callable()
var zoom: float = 1.0
## Baum-Punkt in der Bildmitte.
var pan: Vector2 = Vector2.ZERO
## Knoten unter dem Mauszeiger ("" = keiner).
var hovered: String = ""

var _layout: SkillTreeLayout = null
var _layout_aspect: float = 0.0
var _status: Dictionary[String, SkillTree.Status] = {}
var _recommended: String = ""
var _pop: Dictionary[String, float] = {}
## Fliegende Münzen: [start, ende, alter].
var _coins: Array[Array] = []
var _time: float = 0.0
var _pressed: bool = false
var _dragging: bool = false
var _press_pos: Vector2 = Vector2.ZERO
var _pan_from: Vector2 = Vector2.ZERO
var _refresh_left: float = 0.0
var _mode_buttons: Dictionary[int, Button] = {}
## Pfad unter der Maus in der Schilderleiste ("" = keiner).
var _rail_hover: String = ""

var _card: SkillNodeCard
## Shop-Fenster (M5.10, über dem Baum, Knopf „Händler“ in der Kopfzeile).
var _merchant: ShopWindow
var _capital: Label
var _capital_icon: TextureRect
var _title: Label
var _help: HBoxContainer


func _init() -> void:
	name = "SkillTreeView"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	_build_header()
	_build_footer()
	_card = SkillNodeCard.new()
	_card.visible = false
	add_child(_card)
	_merchant = ShopWindow.new()
	_merchant.visible = false
	_merchant.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_merchant.offset_left = SHOP_MARGIN
	_merchant.offset_right = -SHOP_MARGIN
	_merchant.offset_top = HEADER_H + 8.0
	_merchant.offset_bottom = -FOOTER_H - 8.0
	_merchant.closed.connect(set_merchant_open.bind(false))
	add_child(_merchant)


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = ToonTheme.theme()
	_retranslate()
	GameManager.session_started.connect(_on_session_started)
	GameManager.ticked.connect(_on_ticked)
	GameManager.purchased.connect(_on_purchased)
	_apply_open()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_retranslate()
		refresh()
	elif what == NOTIFICATION_RESIZED and is_open:
		_ensure_layout()


func _unhandled_key_input(event: InputEvent) -> void:
	if not InputMap.has_action(ACTION_TOGGLE):
		return
	if event.is_action_pressed(ACTION_TOGGLE, false, true):
		if is_open or not can_open.is_valid() or can_open.call():
			toggle()
			get_viewport().set_input_as_handled()
		return
	if not is_open:
		return
	if event.is_action_pressed("jump", false, true):
		focus_recommended()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("toggle_menu", false, true):
		set_open(false)
		get_viewport().set_input_as_handled()


## Öffnen oder schließen.
func set_open(open: bool) -> void:
	if open == is_open:
		return
	is_open = open
	if open:
		refresh()
		_ensure_layout()
		reset_view()
	_apply_open()
	toggled.emit(is_open)


func toggle() -> void:
	set_open(not is_open)


## Shop-Fenster ein- bzw. ausblenden (bis zum Händler-Gebäude in der Welt über das Tab-Menü).
func set_merchant_open(open: bool) -> void:
	_merchant.visible = open
	_retranslate()
	if open:
		_merchant.refresh()
	var mb: Button = find_child("Merchant", true, false) as Button
	if mb != null:
		mb.set_pressed_no_signal(open)


func merchant() -> ShopWindow:
	return _merchant


func _apply_open() -> void:
	visible = is_open
	mouse_filter = Control.MOUSE_FILTER_STOP if is_open else Control.MOUSE_FILTER_IGNORE
	_card.visible = false
	hovered = ""
	_pressed = false
	_dragging = false
	queue_redraw()


## Zustände neu lesen (alle 0,25 s beim Takt, sofort nach Käufen).
func refresh() -> void:
	var t: SkillTree = _tree()
	if t == null:
		return
	var fmt: NumberFormat = GameManager.number_format
	_status = t.statuses(fmt, false)
	_recommended = t.recommended(fmt)
	_capital.text = fmt.money(GameManager.session.state.capital)
	for mode: int in _mode_buttons:
		_mode_buttons[mode].set_pressed_no_signal(mode == GameManager.session.shop.buy_mode)
	if hovered != "":
		_show_card(hovered)
	queue_redraw()


## Ansicht auf die aktuelle Stufe stellen (Zoom passend zur Fensterhöhe).
func reset_view() -> void:
	var t: SkillTree = _tree()
	if t == null or _layout == null:
		return
	zoom = fit_zoom()
	var f: int = t.frontier_tier()
	var c: Vector2 = _layout.tier_center(f)
	if _layout.portrait:
		pan = Vector2(0.0, c.y - size.y * 0.1 / zoom)
	else:
		pan = Vector2(c.x - size.x * 0.2 / zoom, 0.0)
	_clamp_pan()
	_clear_rail_edge()
	queue_redraw()


## Zoom, bei dem alle vier Pfade (Querformat: die Höhe) ins Bild passen.
func fit_zoom() -> float:
	if _layout == null:
		return 1.0
	var b: Rect2 = _layout.bounds
	var avail: Vector2 = Vector2(size.x, size.y - HEADER_H - FOOTER_H)
	var span: float = b.size.y + 120.0 if not _layout.portrait else b.size.x + 120.0
	var room: float = avail.y if not _layout.portrait else avail.x
	return clampf(room / maxf(span, 1.0), ZOOM_MIN, 1.0)


## Springt zum empfohlenen Knoten (Leertaste).
func focus_recommended() -> void:
	if _recommended != "":
		focus_node(_recommended)


## Zentriert die Ansicht auf den Knoten [param id].
func focus_node(id: String) -> void:
	if _layout == null or not _layout.positions.has(id):
		return
	var p: Vector2 = _layout.positions[id]
	# Passen alle Pfade ins Bild, wird nur entlang der Pfade verschoben.
	if zoom <= fit_zoom() + 1e-3:
		pan = Vector2(p.x, pan.y) if not _layout.portrait else Vector2(pan.x, p.y)
	else:
		pan = p
	_clamp_pan()
	_clear_rail_edge()
	queue_redraw()


## Kauft den nächsten Schritt des Knotens [param id] (wie ein Klick). true bei Erfolg.
func buy_node(id: String) -> bool:
	var t: SkillTree = _tree()
	if t == null:
		return false
	var mode: int = GameManager.session.shop.buy_mode
	if not GameManager.submit(GameCommand.buy_node(id, mode)).ok:
		return false
	_pop[id] = POP_S
	if _layout != null and _layout.positions.has(id):
		var from: Vector2 = to_screen(_layout.positions[id])
		var to: Vector2 = _capital_icon.get_global_rect().get_center() - get_global_position()
		for i: int in 5:
			_coins.append(
				[from + Vector2(randf_range(-14, 14), randf_range(-14, 14)), to, -0.06 * i]
			)
	return true


## Empfohlener Knoten ("" = keiner).
func recommended_node() -> String:
	return _recommended


## Status eines Knotens aus dem letzten [method refresh] (Tests) oder null.
func node_status(id: String) -> SkillTree.Status:
	return _status.get(id, null)


## Bildschirm-Mittelpunkt eines Knotens (Tests, Screenshots).
func node_screen_position(id: String) -> Vector2:
	if _layout == null or not _layout.positions.has(id):
		return Vector2(NAN, NAN)
	return to_screen(_layout.positions[id])


## Zeigt die Tooltip-Karte für [param id] (Maus darüber; auch für Screenshots).
func hover_node(id: String) -> void:
	hovered = id
	_show_card(id)
	queue_redraw()


func layout() -> SkillTreeLayout:
	return _layout


func to_screen(p: Vector2) -> Vector2:
	return size * 0.5 + Vector2(0.0, (HEADER_H - FOOTER_H) * 0.5) + (p - pan) * zoom


func to_tree(s: Vector2) -> Vector2:
	return pan + (s - size * 0.5 - Vector2(0.0, (HEADER_H - FOOTER_H) * 0.5)) / zoom


func _tree() -> SkillTree:
	return GameManager.session.tree if GameManager.is_running() else null


func _ensure_layout() -> void:
	var t: SkillTree = _tree()
	if t == null:
		return
	var aspect: float = size.x / maxf(size.y, 1.0) if size.y > 0.0 else 16.0 / 9.0
	if _layout == null or (aspect < 1.0) != (_layout_aspect < 1.0):
		_layout = SkillTreeLayout.compute(t, aspect)
		_layout_aspect = aspect


func _clamp_pan() -> void:
	if _layout == null:
		return
	var b: Rect2 = _layout.bounds.grow(160.0)
	for p: Vector2 in _layout.sign_positions.values():
		b = b.expand(p - Vector2(140, 0))
	pan = pan.clamp(b.position, b.end)


## true, wenn die Pfad-Schilder links angeschnitten wären: dann steht die feste
## Schilderleiste am Rand (nur Querformat; Paket Q, M5).
func rail_active() -> bool:
	if _layout == null or _layout.portrait or _layout.sign_positions.is_empty():
		return false
	var sx: float = to_screen(_layout.sign_positions[SkillTree.PATHS[0]]).x
	return sx - SIGN_W * 0.5 * zoom < SkillTreeRail.WIDTH + 4.0


func _rail_lanes() -> Dictionary[String, float]:
	var lanes: Dictionary[String, float] = {}
	for p: String in SkillTree.PATHS:
		lanes[p] = to_screen(_layout.sign_positions[p]).y
	return lanes


## Rückt die Ansicht so, dass kein Knoten halb unter der Schilderleiste steckt.
func _clear_rail_edge() -> void:
	if not rail_active():
		return
	var lefts: PackedFloat32Array = []
	var rights: PackedFloat32Array = []
	for id: String in _layout.positions:
		if not _visible(id):
			continue
		var x: float = to_screen(_layout.positions[id]).x
		var half: float = maxf(_layout.radii[id], LABEL_HALF) * zoom
		lefts.append(x - half)
		rights.append(x + half)
	var shift: float = SkillTreeLayout.edge_clear_shift(
		lefts, rights, SkillTreeRail.WIDTH, 6.0, SkillTreeLayout.COLUMN_STEP * 0.6 * zoom
	)
	pan.x -= shift / zoom
	_clamp_pan()


## Knoten unter der Schilderleiste (Tests): Knoten, die teils unter ihr liegen.
func nodes_cut_by_rail() -> PackedStringArray:
	var out: PackedStringArray = []
	if not rail_active():
		return out
	for id: String in _layout.positions:
		if not _visible(id):
			continue
		var x: float = to_screen(_layout.positions[id]).x
		var r: float = _layout.radii[id] * zoom
		if x - r < SkillTreeRail.WIDTH and x + r > SkillTreeRail.WIDTH:
			out.append(id)
	return out


# --- Eingabe -----------------------------------------------------------------------------


func _gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null:
		_mouse_button(mb)
		accept_event()
		return
	var mm: InputEventMouseMotion = event as InputEventMouseMotion
	if mm != null:
		if _pressed and (_dragging or mm.position.distance_to(_press_pos) > DRAG_THRESHOLD):
			_dragging = true
			pan = _pan_from - (mm.position - _press_pos) / zoom
			_clamp_pan()
			queue_redraw()
		_update_hover(mm.position)
		accept_event()


func _mouse_button(mb: InputEventMouseButton) -> void:
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP:
			if mb.pressed:
				zoom_at(mb.position, ZOOM_STEP)
		MOUSE_BUTTON_WHEEL_DOWN:
			if mb.pressed:
				zoom_at(mb.position, 1.0 / ZOOM_STEP)
		MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressed = true
				_dragging = false
				_press_pos = mb.position
				_pan_from = pan
			else:
				if _pressed and not _dragging and not _in_rail(mb.position):
					var id: String = _hit(mb.position)
					if id != "":
						buy_node(id)
				_pressed = false
				_dragging = false


## Zoomt um [param factor] auf den Bildpunkt [param at] (der Punkt bleibt stehen).
func zoom_at(at: Vector2, factor: float) -> void:
	var before: Vector2 = to_tree(at)
	zoom = clampf(zoom * factor, ZOOM_MIN, ZOOM_MAX)
	pan += before - to_tree(at)
	_clamp_pan()
	queue_redraw()


func _hit(screen: Vector2) -> String:
	if _layout == null:
		return ""
	var vis: Dictionary = {}
	for id: String in _status:
		vis[id] = _status[id].state != SkillTree.State.HIDDEN
	return _layout.hit(to_tree(screen), vis)


func _in_rail(screen: Vector2) -> bool:
	return rail_active() and screen.x <= SkillTreeRail.WIDTH


func _update_hover(screen: Vector2) -> void:
	var rail_path: String = SkillTreeRail.hit(_rail_lanes(), screen) if _in_rail(screen) else ""
	if rail_path != _rail_hover:
		_rail_hover = rail_path
		queue_redraw()
	var id: String = "" if _in_rail(screen) else _hit(screen)
	if id == hovered:
		return
	hovered = id
	if id == "":
		_card.visible = false
	else:
		_show_card(id)
	queue_redraw()


func _show_card(id: String) -> void:
	var t: SkillTree = _tree()
	if t == null or _layout == null or not t.has_node(id):
		_card.visible = false
		return
	var fmt: NumberFormat = GameManager.number_format
	var s: SkillTree.Status = t.status(id, fmt)
	if s.state == SkillTree.State.HIDDEN:
		_card.visible = false
		return
	_card.show_node(t.node(id), s, fmt, id == _recommended)
	_card.visible = true
	_place_card()


## Karte neben den Knoten unter der Maus (rechts, sonst links), im Bild gehalten.
func _place_card() -> void:
	if hovered == "" or _layout == null or not _layout.positions.has(hovered):
		return
	var id: String = hovered
	_card.reset_size()
	var p: Vector2 = to_screen(_layout.positions[id])
	var r: float = _layout.radii[id] * zoom
	var cs: Vector2 = _card.get_combined_minimum_size()
	var x: float = p.x + r + 18.0
	if x + cs.x > size.x - 10.0:
		x = p.x - r - 18.0 - cs.x
	var y: float = clampf(p.y - cs.y * 0.5, HEADER_H, size.y - FOOTER_H - cs.y)
	_card.position = Vector2(maxf(x, 10.0), y)
	_card.size = cs


func _process(delta: float) -> void:
	if not is_open:
		return
	_time += delta
	var move: Vector2 = Vector2(
		Input.get_axis("move_left", "move_right"), Input.get_axis("move_forward", "move_back")
	)
	if move != Vector2.ZERO:
		pan += move * PAN_SPEED * delta / zoom
		_clamp_pan()
	if _card.visible:
		_place_card()
	for id: String in _pop.keys():
		_pop[id] -= delta
		if _pop[id] <= 0.0:
			_pop.erase(id)
	var i: int = 0
	while i < _coins.size():
		_coins[i][2] = (_coins[i][2] as float) + delta
		if (_coins[i][2] as float) >= COIN_S:
			_coins.remove_at(i)
		else:
			i += 1
	queue_redraw()


func _on_ticked() -> void:
	if not is_open:
		return
	_refresh_left -= Simulation.TICK_DT
	if _refresh_left <= 0.0:
		_refresh_left = 0.25
		refresh()


func _on_purchased() -> void:
	if is_open:
		refresh()


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	_layout = null
	_status.clear()
	if is_open:
		refresh()
		_ensure_layout()
		reset_view()


# --- Kopf- und Fußzeile -------------------------------------------------------------------


func _build_header() -> void:
	var bar: HBoxContainer = HBoxContainer.new()
	bar.name = "Header"
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 16.0
	bar.offset_right = -16.0
	bar.offset_top = 12.0
	bar.add_theme_constant_override("separation", 14)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bar)
	var title_box: PanelContainer = PanelContainer.new()
	title_box.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_SUN, 16))
	title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_row: HBoxContainer = HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hq: TextureRect = _icon_rect(SkillIcons.named("growth"), 34)
	title_row.add_child(hq)
	_title = ToonTheme.label(26, ToonTheme.COLOR_INK, false, 700)
	title_row.add_child(_title)
	title_box.add_child(title_row)
	bar.add_child(title_box)
	var cap_box: PanelContainer = PanelContainer.new()
	cap_box.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 16))
	cap_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cap_row: HBoxContainer = HBoxContainer.new()
	cap_row.add_theme_constant_override("separation", 8)
	cap_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_capital_icon = _icon_rect(SkillIcons.hud("capital"), 34)
	cap_row.add_child(_capital_icon)
	_capital = ToonTheme.label(26, ToonTheme.COLOR_ACCENT, false, 700)
	_capital.name = "Capital"
	cap_row.add_child(_capital)
	cap_box.add_child(cap_row)
	bar.add_child(cap_box)
	var spacer: Control = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(spacer)
	var group: ButtonGroup = ButtonGroup.new()
	for mode: int in ShopModel.BUY_MODES:
		var b: Button = ToonTheme.buy_button(62.0, ToonTheme.COLOR_PAPER)
		b.toggle_mode = true
		b.button_group = group
		b.name = "Mode_%d" % mode if mode > 0 else "Mode_max"
		var active: StyleBoxFlat = MenuStyle.button_box(ToonTheme.COLOR_SUN, 1)
		active.content_margin_top += 4.0
		b.add_theme_stylebox_override("pressed", active)
		b.add_theme_stylebox_override("hover_pressed", active)
		b.pressed.connect(_set_buy_mode.bind(mode))
		bar.add_child(b)
		_mode_buttons[mode] = b
	var mbtn: Button = ToonTheme.buy_button(0.0, ToonTheme.COLOR_PAPER)
	mbtn.name = "Merchant"
	mbtn.toggle_mode = true
	mbtn.toggled.connect(set_merchant_open)
	bar.add_child(mbtn)
	var close: Button = ToonTheme.buy_button(0.0, ToonTheme.COLOR_CORAL)
	close.name = "Close"
	close.pressed.connect(set_open.bind(false))
	bar.add_child(close)
	_retranslate()


func _build_footer() -> void:
	var holder: CenterContainer = CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	holder.offset_top = -FOOTER_H + 4.0
	holder.offset_bottom = -10.0
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	var panel: PanelContainer = PanelContainer.new()
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	style.content_margin_top = 6.0
	style.content_margin_bottom = 7.0
	panel.add_theme_stylebox_override("panel", style)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(panel)
	_help = HBoxContainer.new()
	_help.name = "Help"
	_help.add_theme_constant_override("separation", 8)
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(_help)


func _retranslate() -> void:
	if _title == null:
		return
	_title.text = tr("TREE_TITLE")
	for mode: int in _mode_buttons:
		_mode_buttons[mode].text = tr(ShopModel.buy_mode_key(mode))
		_mode_buttons[mode].tooltip_text = tr("SHOP_MODE_TOOLTIP")
	var mb: Button = find_child("Merchant", true, false) as Button
	if mb != null:
		mb.text = tr("MERCHANT_TOGGLE")
	var close: Button = find_child("Close", true, false) as Button
	if close != null:
		close.text = tr("TREE_CLOSE")
	if _help == null:
		return
	for c: Node in _help.get_children():
		_help.remove_child(c)
		c.queue_free()
	var items: Array[PackedStringArray] = [
		PackedStringArray(["LMB", "TREE_HELP_BUY"]),
		PackedStringArray(["TREE_KEY_DRAG", "TREE_HELP_PAN"]),
		PackedStringArray(["TREE_KEY_WHEEL", "TREE_HELP_ZOOM"]),
		PackedStringArray(["TREE_KEY_SPACE", "TREE_HELP_RECOMMENDED"]),
		PackedStringArray(["Q", "TREE_HELP_QUICK_BUY"]),
	]
	if _merchant != null and _merchant.visible:
		items = []
		for h: Array in ShopWindow.HELP:
			items.append(PackedStringArray(h))
	for it: PackedStringArray in items:
		var cap: String = it[0] if it[0].length() <= 3 else tr(it[0])
		_help.add_child(ToonTheme.key_cap(tr("KEY_LMB") if cap == "LMB" else cap, 15))
		var l: Label = ToonTheme.label(16, ToonTheme.COLOR_INK)
		l.text = tr(it[1])
		_help.add_child(l)


func _set_buy_mode(mode: int) -> void:
	if GameManager.is_running():
		GameManager.session.shop.set_buy_mode(mode)
	refresh()


func _icon_rect(tex: Texture2D, px: float) -> TextureRect:
	var r: TextureRect = TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


# --- Zeichnen ----------------------------------------------------------------------------


func _draw() -> void:
	if not is_open:
		return
	_draw_background()
	var t: SkillTree = _tree()
	if t == null or _layout == null or _status.is_empty():
		return
	for n: SkillTree.SkillNode in t.nodes():
		if n.parent_id != "":
			_draw_link(n)
	var rail: bool = rail_active()
	var tabs: PackedStringArray = []
	for p: String in SkillTree.PATHS:
		if rail or not _draw_sign(t, p):
			tabs.append(p)
	for n: SkillTree.SkillNode in t.nodes():
		_draw_node(n)
	if rail:
		SkillTreeRail.draw(
			self, t, _rail_lanes(), HEADER_H - 6.0, size.y - FOOTER_H + 2.0, _rail_hover
		)
	else:
		for p: String in tabs:
			SkillTreeRail.draw_tab(self, t, p, to_screen(_layout.sign_positions[p]).y, -14.0)
	_draw_coins()


func _draw_background() -> void:
	var bg: Texture2D = ToonTheme.ui_texture(BG_PATH)
	if bg != null:
		var ts: Vector2 = bg.get_size()
		var s: float = maxf(size.x / ts.x, size.y / ts.y)
		var d: Vector2 = ts * s
		draw_texture_rect(bg, Rect2((size - d) * 0.5, d), false)
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.42, 0.66, 0.4))
	draw_rect(Rect2(Vector2.ZERO, size), COLOR_DIM)


func _visible(id: String) -> bool:
	var s: SkillTree.Status = _status.get(id, null)
	return s != null and s.state != SkillTree.State.HIDDEN


## Pfadlinie vom Eltern-Knoten: erreicht = dicker farbiger Weg mit Kontur, kommend = dünn,
## gestrichelt, grau.
func _draw_link(n: SkillTree.SkillNode) -> void:
	if not _visible(n.id) or not _visible(n.parent_id):
		return
	var a: Vector2 = to_screen(_layout.positions[n.parent_id])
	var b: Vector2 = to_screen(_layout.positions[n.id])
	var pts: PackedVector2Array = _curve(a, b, n.main != _layout.portrait)
	var s: SkillTree.Status = _status[n.id]
	var col: Color = ToonTheme.path_color(n.path)
	if s.has_progress():
		draw_polyline(pts, ToonTheme.COLOR_INK, 22.0 * zoom, true)
		draw_polyline(pts, col, 14.0 * zoom, true)
		draw_polyline(pts, col.lightened(0.35), 4.0 * zoom, true)
	elif s.state == SkillTree.State.AVAILABLE or s.state == SkillTree.State.AFFORDABLE:
		draw_polyline(pts, ToonTheme.COLOR_INK, 12.0 * zoom, true)
		draw_polyline(pts, ToonTheme.COLOR_PAPER, 6.0 * zoom, true)
		_dashed(pts, col, 6.0 * zoom)
	else:
		_dashed(pts, Color(ToonTheme.COLOR_PAPER, 0.8), 5.0 * zoom)


## Weiche Kurve von [param a] nach [param b]; [param horizontal] = Tangenten waagerecht.
func _curve(a: Vector2, b: Vector2, horizontal: bool) -> PackedVector2Array:
	var pts: PackedVector2Array = []
	var d: Vector2 = b - a
	var c1: Vector2 = a + (Vector2(d.x * 0.5, 0.0) if horizontal else Vector2(0.0, d.y * 0.5))
	var c2: Vector2 = b - (Vector2(d.x * 0.5, 0.0) if horizontal else Vector2(0.0, d.y * 0.5))
	for i: int in 17:
		var t: float = i / 16.0
		pts.append(a.bezier_interpolate(c1, c2, b, t))
	return pts


func _dashed(pts: PackedVector2Array, col: Color, width: float) -> void:
	var dash: float = 14.0 * zoom
	var on: bool = true
	var left: float = dash
	for i: int in range(1, pts.size()):
		var p: Vector2 = pts[i - 1]
		var q: Vector2 = pts[i]
		var seg: float = p.distance_to(q)
		var pos: float = 0.0
		while pos < seg:
			var step: float = minf(left, seg - pos)
			var s: Vector2 = p.lerp(q, pos / seg)
			var e: Vector2 = p.lerp(q, (pos + step) / seg)
			if on:
				draw_line(s, e, col, width, true)
			pos += step
			left -= step
			if left <= 0.0:
				on = not on
				left = dash


## Schild am Anfang des Pfads; false, wenn es links aus dem Bild ist (dann ein Etikett).
func _draw_sign(t: SkillTree, path: String) -> bool:
	var p: Vector2 = to_screen(_layout.sign_positions[path])
	var tex: Texture2D = ToonTheme.ui_texture(SIGN_PATH)
	var w: float = SIGN_W * zoom
	var h: float = 122.0 * zoom
	var r: Rect2 = Rect2(p - Vector2(w * 0.5, h * 0.62), Vector2(w, h))
	if r.end.x < 6.0:
		return false
	if tex != null:
		draw_texture_rect(tex, r, false)
	else:
		draw_style_box(ToonTheme.card(Color(0.85, 0.62, 0.36)), r)
	var col: Color = ToonTheme.path_color(path)
	var icon: Texture2D = SkillIcons.named(path_icon(path))
	var ip: Vector2 = Vector2(r.position.x + 4.0 * zoom, r.position.y + h * 0.36)
	if icon != null:
		draw_texture_rect(icon, Rect2(ip, Vector2(44, 44) * zoom), false)
	var text: String = tr(SkillTree.PATH_KEYS[path]).to_upper()
	var tx: Vector2 = Vector2(r.position.x + 54.0 * zoom, r.position.y + h * 0.6)
	var room: float = w - 66.0 * zoom
	var f: Font = ToonTheme.font(700)
	var fs: int = maxi(10, roundi(20.0 * zoom))
	while fs > 9 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	_text_left(tx, text, fs, ToonTheme.COLOR_INK, 0)
	var num: String = str(t.invested(path))
	_text_left(
		tx + Vector2(0.0, 27.0 * zoom), num, maxi(13, roundi(26.0 * zoom)), col, roundi(7 * zoom)
	)
	return true


## Icon-Name des Pfad-Symbols (auch für [SkillTreeRail]).
static func path_icon(path: String) -> String:
	match path:
		SkillTree.PATH_WORKFORCE:
			return "path_workforce"
		SkillTree.PATH_EFFICIENCY:
			return "path_efficiency"
		SkillTree.PATH_LOGISTICS:
			return "path_fleet"
		SkillTree.PATH_FORESTRY:
			return "path_choice"
		SkillTree.PATH_CHARACTER:
			return "path_character"
	return "path_factory"


func _draw_node(n: SkillTree.SkillNode) -> void:
	var s: SkillTree.Status = _status.get(n.id, null)
	if s == null or s.state == SkillTree.State.HIDDEN:
		return
	var c: Vector2 = to_screen(_layout.positions[n.id])
	var r: float = _layout.radii[n.id] * zoom * _pop_scale(n.id)
	var col: Color = ToonTheme.path_color(n.path)
	if s.state == SkillTree.State.AFFORDABLE:
		r *= 1.0 + 0.05 * sin(_time * 5.0 + c.x * 0.01)
	if s.state == SkillTree.State.TEASER:
		_dashed(_circle_points(c, r), Color(ToonTheme.COLOR_PAPER, 0.9), 4.0 * zoom)
		_draw_lock(c, r * 0.55)
		return
	var full: bool = s.state == SkillTree.State.OWNED and n.kind != SkillTree.KIND_PRODUCER
	var fill: Color = ToonTheme.COLOR_PAPER
	var ring: Color = ToonTheme.COLOR_INK
	var ring_w: float = 5.0 * zoom
	match s.state:
		SkillTree.State.OWNED:
			fill = col if full else col.lightened(0.45)
		SkillTree.State.AFFORDABLE:
			fill = ToonTheme.COLOR_PAPER
			ring = col
			ring_w = 8.0 * zoom
		SkillTree.State.AVAILABLE:
			fill = ToonTheme.COLOR_PAPER if s.level == 0 else col.lightened(0.45)
			ring = col.darkened(0.15)
			ring_w = 6.0 * zoom
		SkillTree.State.LOCKED:
			fill = COLOR_GREY if s.level == 0 else col.lightened(0.5)
	if s.state == SkillTree.State.AFFORDABLE:
		draw_circle(c, r + 12.0 * zoom, Color(col, 0.35 + 0.15 * sin(_time * 5.0)))
	draw_circle(c + Vector2(0, 6.0 * zoom), r + 3.0 * zoom, ToonTheme.COLOR_INK)
	draw_circle(c, r + 3.0 * zoom, ToonTheme.COLOR_INK)
	draw_circle(c, r, fill)
	if ring != ToonTheme.COLOR_INK:
		draw_arc(c, r - ring_w * 0.5, 0.0, TAU, 48, ring, ring_w, true)
	var tex: Texture2D = SkillIcons.texture(n)
	if tex != null:
		var k: float = r * (1.5 if n.kind != SkillTree.KIND_HQ else 1.6)
		var mod: Color = Color.WHITE
		if s.state == SkillTree.State.LOCKED:
			mod = Color(0.6, 0.6, 0.66, 0.9)
		draw_texture_rect(tex, Rect2(c - Vector2(k, k) * 0.5, Vector2(k, k)), false, mod)
	if s.state == SkillTree.State.LOCKED:
		_draw_lock(c + Vector2(r * 0.7, r * 0.62), maxf(r * 0.34, 9.0))
	if full:
		_draw_check(c + Vector2(r * 0.72, -r * 0.68), maxf(r * 0.34, 9.0))
	if n.id == _recommended:
		var badge: Texture2D = SkillIcons.named("badge_recommended")
		var bs: float = maxf(r * 0.8, 20.0)
		var wob: float = sin(_time * 6.0) * 0.12
		draw_set_transform(c + Vector2(-r * 0.78, -r * 0.7), wob, Vector2.ONE)
		if badge != null:
			draw_texture_rect(badge, Rect2(Vector2(-bs, -bs) * 0.5, Vector2(bs, bs)), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_draw_labels(n, s, c, r)


func _draw_labels(n: SkillTree.SkillNode, s: SkillTree.Status, c: Vector2, r: float) -> void:
	var fmt: NumberFormat = GameManager.number_format
	var y: float = c.y + r + 6.0 * zoom
	var pill: String = ""
	match n.kind:
		SkillTree.KIND_PRODUCER:
			pill = "×" + fmt.compact(s.level) if s.level > 0 else ""
		SkillTree.KIND_RANK, SkillTree.KIND_HIRE:
			pill = "%d/%d" % [s.level, s.max_level]
		SkillTree.KIND_HQ:
			pill = tr("TREE_HQ_NAME")
	var fs: int = maxi(13, roundi(17.0 * zoom))
	if pill != "":
		y += _pill(Vector2(c.x, y), pill, fs, ToonTheme.COLOR_PAPER, ToonTheme.COLOR_INK) + 3.0
	var buyable: bool = (
		s.state == SkillTree.State.AVAILABLE or s.state == SkillTree.State.AFFORDABLE
	)
	if buyable and s.cost > 0.0:
		var afford: bool = s.state == SkillTree.State.AFFORDABLE
		_pill(
			Vector2(c.x, y),
			fmt.money(s.cost),
			fs,
			ToonTheme.COLOR_SUN if afford else Color(0.97, 0.93, 0.85),
			ToonTheme.COLOR_INK if afford else ToonTheme.COLOR_MUTED
		)


## Abgerundetes Etikett mit Kontur, oben mittig an [param top]. Gibt die Höhe zurück.
func _pill(top: Vector2, text: String, fs: int, bg: Color, fg: Color) -> float:
	var f: Font = ToonTheme.font(700)
	var ts: Vector2 = f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pad: Vector2 = Vector2(8.0, 2.0) * maxf(zoom, 0.7)
	var rect: Rect2 = Rect2(
		Vector2(top.x - ts.x * 0.5 - pad.x, top.y), Vector2(ts.x + pad.x * 2.0, ts.y + pad.y * 2.0)
	)
	var sb: StyleBoxFlat = ToonTheme.box(bg, ToonTheme.COLOR_INK, 10, 2)
	sb.shadow_color = ToonTheme.COLOR_INK
	sb.shadow_offset = Vector2(0, 2)
	sb.shadow_size = 1
	draw_style_box(sb, rect)
	draw_string(
		f,
		Vector2(rect.position.x + pad.x, rect.position.y + pad.y + f.get_ascent(fs)),
		text,
		HORIZONTAL_ALIGNMENT_LEFT,
		-1,
		fs,
		fg
	)
	return rect.size.y


func _text_left(pos: Vector2, text: String, fs: int, col: Color, outline: int) -> void:
	var f: Font = ToonTheme.font(700)
	if outline > 0:
		draw_string_outline(
			f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, ToonTheme.COLOR_INK
		)
	draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _circle_points(c: Vector2, r: float) -> PackedVector2Array:
	var pts: PackedVector2Array = []
	for i: int in 41:
		pts.append(c + Vector2.from_angle(TAU * i / 40.0) * r)
	return pts


func _draw_lock(c: Vector2, r: float) -> void:
	draw_circle(c, r + 2.0, ToonTheme.COLOR_INK)
	draw_circle(c, r, Color(0.96, 0.82, 0.36))
	draw_arc(c + Vector2(0, -r * 0.15), r * 0.38, PI, TAU, 12, ToonTheme.COLOR_INK, r * 0.18, true)
	draw_rect(
		Rect2(c + Vector2(-r * 0.42, -r * 0.12), Vector2(r * 0.84, r * 0.62)), ToonTheme.COLOR_INK
	)


func _draw_check(c: Vector2, r: float) -> void:
	draw_circle(c + Vector2(0, 2), r + 2.0, ToonTheme.COLOR_INK)
	draw_circle(c, r + 2.0, ToonTheme.COLOR_INK)
	draw_circle(c, r, Color(0.36, 0.78, 0.3))
	var pts: PackedVector2Array = [
		c + Vector2(-r * 0.48, 0.0), c + Vector2(-r * 0.1, r * 0.4), c + Vector2(r * 0.5, -r * 0.38)
	]
	draw_polyline(pts, Color.WHITE, maxf(r * 0.26, 2.0), true)


func _pop_scale(id: String) -> float:
	if not _pop.has(id):
		return 1.0
	var k: float = 1.0 - _pop[id] / POP_S
	return 1.0 + 0.25 * sin(k * PI)


func _draw_coins() -> void:
	var tex: Texture2D = SkillIcons.hud("capital")
	for c: Array in _coins:
		var age: float = c[2]
		if age < 0.0:
			continue
		var k: float = clampf(age / COIN_S, 0.0, 1.0)
		var a: Vector2 = c[0]
		var b: Vector2 = c[1]
		var p: Vector2 = a.lerp(b, k * k) + Vector2(0.0, -sin(k * PI) * 90.0)
		var sz: float = 30.0 * (1.0 - 0.4 * k)
		if tex != null:
			draw_texture_rect(tex, Rect2(p - Vector2(sz, sz) * 0.5, Vector2(sz, sz)), false)
		else:
			draw_circle(p, sz * 0.5, ToonTheme.COLOR_SUN)
