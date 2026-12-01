class_name MerchantList
extends PanelContainer
## Provisorische Händler-Liste im Tab-Menü (M5.8 Teil B1, `docs/FORTSCHRITT.md` 5 und 15):
## alle Angebote aus [ShopCatalog] in vier Abschnitten (Werkzeuge, Ausrüstung, Fahrzeuge,
## Verbrauch) mit Preis, fehlendem Vorgänger und Kauf-Knopf; Verbrauchsgüter zusätzlich mit
## Bestand und „Einnehmen“. Darüber Titel (Konzernstufe) und Charakter-Werte. Alle Aktionen
## laufen als Befehle über [method GameManager.submit] (`shop_buy`, `consume`). Die Händler-Bude
## mit Figur und Shop-Fenster in der Welt folgt in M5.10 (Teil B3); bis dahin kauft diese Liste
## aus der Ferne.

const WIDTH: float = 430.0
const REFRESH_S: float = 0.25
const CAT_KEYS: Dictionary[String, String] = {
	DefsProgress.CAT_TOOL: "MERCHANT_CAT_TOOL",
	DefsProgress.CAT_GEAR: "MERCHANT_CAT_GEAR",
	DefsProgress.CAT_VEHICLE: "MERCHANT_CAT_VEHICLE",
	DefsProgress.CAT_CONSUMABLE: "MERCHANT_CAT_CONSUMABLE",
}

var _title: Label
var _rank: Label
var _stats: Label
var _note: Label
var _rows: VBoxContainer
var _refresh_left: float = 0.0
## Zuletzt gebaute Liste (Kennung je Zeile), damit nur bei Änderungen neu gebaut wird.
var _signature: String = ""


func _init() -> void:
	name = "MerchantList"
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 16))
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	add_child(box)
	_title = ToonTheme.label(22, ToonTheme.COLOR_INK, true, 700)
	box.add_child(_title)
	_rank = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, true, 700)
	_rank.name = "Rank"
	box.add_child(_rank)
	_stats = ToonTheme.label(15, ToonTheme.COLOR_TEXT, true)
	_stats.name = "Stats"
	box.add_child(_stats)
	_note = ToonTheme.label(15, ToonTheme.COLOR_TEXT, true)
	_note.name = "Note"
	box.add_child(_note)
	var scroll: ScrollContainer = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.name = "Rows"
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	scroll.add_child(_rows)


func _ready() -> void:
	_note.text = tr("MERCHANT_GREETING")
	refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		_signature = ""
		refresh()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = REFRESH_S
		refresh()


## Liest Angebote, Titel und Charakter neu (baut die Zeilen nur bei Änderungen neu).
func refresh() -> void:
	if not GameManager.is_running():
		return
	var s: GameSession = GameManager.session
	var defs: Defs = s.defs
	var st: GameState = s.state
	var p: PlayerState = st.player(GameManager.local_player())
	var fmt: NumberFormat = GameManager.number_format
	_title.text = tr("MERCHANT_TITLE")
	_rank.text = tr("MERCHANT_RANK") % tr(Company.name_key(defs, Company.rank(defs, st)))
	if p != null and defs.progress.enabled:
		var m: Character.Mods = Character.mods(defs, st, p)
		_stats.text = (
			tr("MERCHANT_CHAR")
			% [
				fmt.number(floorf(Character.sp(defs, p, m))),
				fmt.number(floorf(Character.sp_max(defs, p, m))),
				Character.level(defs, p, DefsProgress.STAT_STR, m),
				Character.level(defs, p, DefsProgress.STAT_STA, m),
				Character.level(defs, p, DefsProgress.STAT_SPD, m),
			]
		)
	var offers: Array[ShopCatalog.Offer] = ShopCatalog.offers(defs, st, p)
	var sig: String = ""
	for o: ShopCatalog.Offer in offers:
		sig += "%s|%s|%s|%s|%d;" % [o.id, o.owned, o.unlocked, o.affordable, o.count]
	sig += fmt.money(Company.price_index(defs, st))
	if sig == _signature:
		return
	_signature = sig
	_rebuild(offers, fmt)


func _rebuild(offers: Array[ShopCatalog.Offer], fmt: NumberFormat) -> void:
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	var cat: String = ""
	for o: ShopCatalog.Offer in offers:
		if o.owned and o.cat != DefsProgress.CAT_TOOL:
			continue
		if o.cat != cat:
			cat = o.cat
			var head: Label = ToonTheme.label(18, ToonTheme.COLOR_INK, false, 700)
			head.text = tr(CAT_KEYS.get(cat, "") as String)
			_rows.add_child(head)
		_rows.add_child(_row(o, fmt))


func _row(o: ShopCatalog.Offer, fmt: NumberFormat) -> Control:
	var row: HBoxContainer = HBoxContainer.new()
	row.name = "Offer_" + o.id
	row.add_theme_constant_override("separation", 6)
	var text: Label = ToonTheme.label(15, ToonTheme.COLOR_TEXT, true)
	var line: String = tr(o.name_key)
	if o.desc_key != "":
		line += "\n" + tr(o.desc_key)
	if not o.unlocked and o.req_key != "":
		line += "\n" + tr("MERCHANT_REQ") % tr(o.req_key)
	if o.cat == DefsProgress.CAT_CONSUMABLE and o.max_count > 0:
		line += "\n" + tr("MERCHANT_STOCK") % [o.count, o.max_count]
	text.text = line
	text.tooltip_text = line
	row.add_child(text)
	var btn: Button = ToonTheme.buy_button(118.0, ToonTheme.COLOR_SUN)
	btn.name = "Buy"
	btn.text = fmt.money(o.cost)
	btn.disabled = not o.affordable and not (o.cat == DefsProgress.CAT_CONSUMABLE and o.unlocked)
	btn.pressed.connect(_buy.bind(o.id))
	row.add_child(btn)
	var single: DefsProgress.ConsumableDef = GameManager.defs.progress.consumable(o.id)
	if single != null and single.bundle_item == "":
		var use: Button = ToonTheme.buy_button(90.0, ToonTheme.COLOR_PAPER)
		use.name = "Use"
		use.text = tr("MERCHANT_USE")
		use.disabled = o.count <= 0
		use.pressed.connect(_consume.bind(o.id))
		row.add_child(use)
	return row


## Kauft ein Stück von [param id] (Befehl `shop_buy`). true bei Erfolg.
func buy(id: String) -> bool:
	return _buy(id)


func _buy(id: String) -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.shop_buy(id))
	_note.text = tr("MERCHANT_BUY_OK" if r.ok else "MERCHANT_BROKE")
	_signature = ""
	refresh()
	return r.ok


func _consume(id: String) -> bool:
	var r: CommandResult = GameManager.submit(GameCommand.consume(id))
	_note.text = tr("MERCHANT_USE_OK" if r.ok else "MERCHANT_USE_FAIL")
	_signature = ""
	refresh()
	return r.ok
