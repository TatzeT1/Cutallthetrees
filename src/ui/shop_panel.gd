class_name ShopPanel
extends Control
## Einklappbares Shop-Seitenpanel (Plan 2.6, M2 Schritt 2) am rechten Rand.
##
## - Reiter: Kapazitäten (Produzenten), Optimierungen (Upgrades, Werkzeug, Veredelung),
##   Weichenstellungen (Entweder-oder-Karten), Fuhrpark (Fahrzeuge, M5.5 Teil 3); jede Liste
##   scrollt für sich.
## - Kaufmenge ×1 / ×10 / ×Max für Produzenten.
## - Eingeklappt bleibt nur ein kleiner Reiter mit der Zahl der bezahlbaren Angebote.
## - Taste Tab (Aktion „toggle_tree“, M5.5) klappt ein und aus; aufgeklappt ist die Maus frei
##   und die Welt ruht (die Hauptszene startet eingeklappt). Teil 5 ersetzt die Leiste durch
##   den Skill-Tree „Wachstumsstrategie“ auf derselben Taste.
##
## Alle Inhalte und Käufe laufen über [member GameSession.shop] ([ShopModel]); das Panel
## rechnet selbst nichts. Nach einem Kauf meldet es [method GameManager.notify_purchased].

## Panel auf- oder zugeklappt.
signal toggled(open: bool)

const ACTION_TOGGLE: String = "toggle_tree"
const TAB_PRODUCERS: int = 0
const TAB_UPGRADES: int = 1
const TAB_CHOICES: int = 2
const TAB_FLEET: int = 3
const TAB_KEYS: PackedStringArray = [
	"SHOP_TAB_PRODUCERS", "SHOP_TAB_UPGRADES", "SHOP_TAB_CHOICES", "SHOP_TAB_FLEET"
]

## true = aufgeklappt.
var is_open: bool = true

var _mode_buttons: Dictionary[int, Button] = {}
var _producer_views: Dictionary[String, ShopProducerRow] = {}
var _upgrade_views: Dictionary[String, ShopUpgradeRow] = {}
var _choice_views: Dictionary[String, ShopChoiceCard] = {}
var _fleet_views: Dictionary[String, ShopUpgradeRow] = {}

@onready var _panel: PanelContainer = %ShopBody
@onready var _tab_button: Button = %ShopTab
@onready var _collapse_button: Button = %CollapseButton
@onready var _tabs: TabContainer = %Tabs
@onready var _producer_list: VBoxContainer = %ProducerList
@onready var _upgrade_list: VBoxContainer = %UpgradeList
@onready var _choice_list: VBoxContainer = %ChoiceList
@onready var _upgrades_empty: Label = %UpgradesEmpty
@onready var _choices_empty: Label = %ChoicesEmpty
@onready var _fleet_list: VBoxContainer = %FleetList
@onready var _fleet_empty: Label = %FleetEmpty
@onready var _mode_row: HBoxContainer = %ModeRow


func _ready() -> void:
	var group: ButtonGroup = ButtonGroup.new()
	for mode: int in ShopModel.BUY_MODES:
		var b: Button = Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(64, 30)
		ShopStyle.style_button(b)
		# Der aktive Modus soll hervorstechen, die anderen ruhig wirken.
		b.add_theme_stylebox_override(
			"normal", ShopStyle.box(ShopStyle.COLOR_ROW, ShopStyle.COLOR_BORDER, 5)
		)
		b.text = ShopModel.buy_mode_key(mode)
		b.tooltip_text = "SHOP_MODE_TOOLTIP"
		b.name = "Mode_%d" % mode if mode > 0 else "Mode_max"
		b.pressed.connect(set_buy_mode.bind(mode))
		_mode_row.add_child(b)
		_mode_buttons[mode] = b
	_collapse_button.pressed.connect(set_open.bind(false))
	_tab_button.pressed.connect(set_open.bind(true))
	_tabs.tab_changed.connect(func(_i: int) -> void: refresh())
	GameManager.session_started.connect(_on_session_started)
	GameManager.ticked.connect(refresh)
	GameManager.purchased.connect(refresh)
	GameManager.clicked.connect(func(_t: float) -> void: refresh())
	_apply_open()
	_update_tab_titles([0, 0, 0, 0])
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_clear_views()
		refresh()


func _unhandled_key_input(event: InputEvent) -> void:
	if InputMap.has_action(ACTION_TOGGLE) and event.is_action_pressed(ACTION_TOGGLE, false, true):
		toggle()
		get_viewport().set_input_as_handled()


## Auf- oder zuklappen.
func set_open(open: bool) -> void:
	if open == is_open:
		return
	is_open = open
	_apply_open()
	refresh()
	toggled.emit(is_open)


## Zustand umschalten.
func toggle() -> void:
	set_open(not is_open)


## Reiter wählen (TAB_PRODUCERS, TAB_UPGRADES, TAB_CHOICES, TAB_FLEET).
func show_tab(index: int) -> void:
	_tabs.current_tab = clampi(index, 0, _tabs.get_tab_count() - 1)
	refresh()


## Kaufmenge setzen (1, 10 oder Economy.BUY_MAX).
func set_buy_mode(mode: int) -> void:
	var shop: ShopModel = _shop()
	if shop != null:
		shop.set_buy_mode(mode)
	refresh()


## Alles aus dem aktuellen Zustand neu setzen.
func refresh() -> void:
	var shop: ShopModel = _shop()
	if shop == null:
		return
	var fmt: NumberFormat = GameManager.number_format
	for mode: int in _mode_buttons:
		_mode_buttons[mode].set_pressed_no_signal(mode == shop.buy_mode)
	var total: int = shop.affordable_count(fmt)
	_tab_button.text = tr("SHOP_TOGGLE") + (" (%d)" % total if total > 0 else "")
	if not is_open:
		return
	var counts: Array[int] = [0, 0, 0, 0]
	counts[TAB_PRODUCERS] = _refresh_producers(shop, fmt)
	counts[TAB_UPGRADES] = _refresh_upgrades(shop, fmt)
	counts[TAB_CHOICES] = _refresh_choices(shop, fmt)
	counts[TAB_FLEET] = _refresh_fleet(shop, fmt)
	_update_tab_titles(counts)


## Zeile eines Produzenten (für Tests und Smoke-Test) oder null.
func producer_view(producer_id: String) -> ShopProducerRow:
	return _producer_views.get(producer_id, null)


## Zeile eines Upgrades (für Tests) oder null.
func upgrade_view(kind: String, id: String) -> ShopUpgradeRow:
	return _upgrade_views.get(ShopUpgradeRow.key_of(kind, id), null)


## Fahrzeug-Zeile (für Tests und Smoke-Test) oder null.
func vehicle_view(id: String) -> ShopUpgradeRow:
	return _fleet_views.get(ShopUpgradeRow.key_of(ShopModel.KIND_VEHICLE, id), null)


## Entweder-oder-Karte (für Tests und Screenshots) oder null.
func choice_view(choice_id: String) -> ShopChoiceCard:
	return _choice_views.get(choice_id, null)


# --- Listen ------------------------------------------------------------------------------


func _refresh_producers(shop: ShopModel, fmt: NumberFormat) -> int:
	var rows: Array[ShopModel.ProducerRow] = shop.producer_rows()
	var ids: PackedStringArray = []
	for r: ShopModel.ProducerRow in rows:
		ids.append(r.id)
	if ids != PackedStringArray(_producer_views.keys()):
		_clear(_producer_list, _producer_views)
		for r: ShopModel.ProducerRow in rows:
			var v: ShopProducerRow = ShopProducerRow.new(r.id)
			v.buy_pressed.connect(_on_buy_producer)
			_producer_list.add_child(v)
			_producer_views[r.id] = v
	var affordable: int = 0
	for r: ShopModel.ProducerRow in rows:
		_producer_views[r.id].apply(r, fmt)
		if r.affordable:
			affordable += 1
	return affordable


func _refresh_upgrades(shop: ShopModel, fmt: NumberFormat) -> int:
	var rows: Array[ShopModel.UpgradeRow] = shop.upgrade_rows(fmt)
	var keys: PackedStringArray = []
	for r: ShopModel.UpgradeRow in rows:
		keys.append(ShopUpgradeRow.key_of(r.kind, r.id))
	if keys != PackedStringArray(_upgrade_views.keys()):
		_clear(_upgrade_list, _upgrade_views)
		for r: ShopModel.UpgradeRow in rows:
			var v: ShopUpgradeRow = ShopUpgradeRow.new(r.kind, r.id)
			v.buy_pressed.connect(_on_buy_upgrade)
			_upgrade_list.add_child(v)
			_upgrade_views[ShopUpgradeRow.key_of(r.kind, r.id)] = v
	var affordable: int = 0
	for r: ShopModel.UpgradeRow in rows:
		_upgrade_views[ShopUpgradeRow.key_of(r.kind, r.id)].apply(r, fmt)
		if r.affordable:
			affordable += 1
	_upgrades_empty.visible = rows.is_empty()
	return affordable


func _refresh_fleet(shop: ShopModel, fmt: NumberFormat) -> int:
	var rows: Array[ShopModel.UpgradeRow] = shop.vehicle_rows(fmt)
	var keys: PackedStringArray = []
	for r: ShopModel.UpgradeRow in rows:
		keys.append(ShopUpgradeRow.key_of(r.kind, r.id))
	if keys != PackedStringArray(_fleet_views.keys()):
		_clear(_fleet_list, _fleet_views)
		for r: ShopModel.UpgradeRow in rows:
			var v: ShopUpgradeRow = ShopUpgradeRow.new(r.kind, r.id)
			v.buy_pressed.connect(_on_buy_upgrade)
			_fleet_list.add_child(v)
			_fleet_views[ShopUpgradeRow.key_of(r.kind, r.id)] = v
	var affordable: int = 0
	for r: ShopModel.UpgradeRow in rows:
		_fleet_views[ShopUpgradeRow.key_of(r.kind, r.id)].apply(r, fmt)
		if r.affordable:
			affordable += 1
	_fleet_empty.visible = rows.is_empty()
	return affordable


func _refresh_choices(shop: ShopModel, fmt: NumberFormat) -> int:
	var cards: Array[ShopModel.ChoiceCard] = shop.choice_cards(fmt)
	var ids: PackedStringArray = []
	for c: ShopModel.ChoiceCard in cards:
		ids.append(c.id)
	if ids != PackedStringArray(_choice_views.keys()):
		_clear(_choice_list, _choice_views)
		for c: ShopModel.ChoiceCard in cards:
			var v: ShopChoiceCard = ShopChoiceCard.new(c.id)
			v.choose_pressed.connect(_on_choose)
			_choice_list.add_child(v)
			_choice_views[c.id] = v
	var affordable: int = 0
	for c: ShopModel.ChoiceCard in cards:
		var v: ShopChoiceCard = _choice_views[c.id]
		v.apply(c, fmt)
		for o: ShopModel.ChoiceOption in c.options:
			if o.affordable:
				affordable += 1
				break
	_choices_empty.visible = cards.is_empty()
	return affordable


func _update_tab_titles(counts: Array[int]) -> void:
	for i: int in TAB_KEYS.size():
		var title: String = tr(TAB_KEYS[i])
		if counts[i] > 0:
			title += " (%d)" % counts[i]
		_tabs.set_tab_title(i, title)


func _clear(list: VBoxContainer, views: Dictionary) -> void:
	for v: Node in views.values():
		list.remove_child(v)
		v.queue_free()
	views.clear()


func _clear_views() -> void:
	_clear(_producer_list, _producer_views)
	_clear(_upgrade_list, _upgrade_views)
	_clear(_choice_list, _choice_views)
	_clear(_fleet_list, _fleet_views)


func _apply_open() -> void:
	_panel.visible = is_open
	_tab_button.visible = not is_open


func _shop() -> ShopModel:
	return GameManager.session.shop if GameManager.is_running() else null


# --- Käufe -------------------------------------------------------------------------------


func _on_buy_producer(producer_id: String) -> void:
	var shop: ShopModel = _shop()
	if shop == null:
		return
	var n: int = shop.buy_producer(producer_id)
	if n > 0:
		GameManager.notify_purchased("producer:" + producer_id, n)


func _on_buy_upgrade(kind: String, id: String) -> void:
	var shop: ShopModel = _shop()
	if shop != null and shop.buy_upgrade_row(kind, id):
		GameManager.notify_purchased(kind + ":" + id)


func _on_choose(choice_id: String, option_id: String) -> void:
	var shop: ShopModel = _shop()
	if shop != null and shop.choose(choice_id, option_id):
		GameManager.notify_purchased("choice:%s=%s" % [choice_id, option_id])


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	_clear_views()
	refresh()
