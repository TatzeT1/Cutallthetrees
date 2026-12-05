class_name WorksCard
extends Control
## Werks-Karte (E am Bauteil im Bau-Modus; M5.9 Paket UI, `docs/HOLZWIRTSCHAFT.md` 7.2): Name,
## Status, Rezept, Schichtmodell, Bandstufe, Sortierfilter, Route der Verladestation, Inhalt,
## Strom und die Raten Ist (letzte 60 s) gegen Soll (Planungsrechner), dazu der Abriss. Offen
## ist die Maus frei und die Welt ruht (wie das Klemmbrett); Esc, E oder „Schließen“ geht zurück.
## Einstellungen gehen als Befehle über [method GameManager.submit] ([GameCommand.f3_config],
## [GameCommand.station_route], [GameCommand.f3_remove]); Daten liefert [WorksCardModel]. Die
## Bedienelemente werden beim Öffnen und nach einer Änderung neu gebaut, Status und Raten
## ticken jede halbe Sekunde, ohne die Auswahlfenster zu schließen.

signal opened
signal closed

const WIDTH: float = 640.0
const REFRESH_S: float = 0.5
const MAX_TRUCKS: int = 8
const FILTER_NONE: String = ""
const FILTER_REST: String = "*"
const FILTER_OVERFLOW: String = "!"

var is_open: bool = false
var part_id: int = -1
## Letztes Modell (Tests).
var model: WorksCardModel = null
## Gerechneter Plan ohne Strom-Engpass ([method BuildHudModel.capacity_for]).
var plan_source: Callable = Callable()
## Text der Statuszeile und der Raten (Tests).
var status_text: String = ""
var rates_text: String = ""
## Stillstandsgrund mit Anweisung (Paket B), leer = keiner.
var why_text: String = ""
## Zeile „braucht → liefert“ (Paket B).
var spec_text: String = ""
## Zulauf-/Verkaufszeilen der Karte (Tests).
var feed_text: String = ""

var _card: PanelContainer
var _body: VBoxContainer
var _dynamic: VBoxContainer
var _status: Label
var _status_glyph: BuildGlyph
var _rates: GridContainer
var _contents: Label
var _why: Label
var _clock: float = 0.0


func _init() -> void:
	name = "WorksCard"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var dim: ColorRect = ColorRect.new()
	dim.color = Color(ToonTheme.COLOR_INK, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center: CenterContainer = CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	_card = PanelContainer.new()
	_card.custom_minimum_size = Vector2(WIDTH, 0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 18))
	center.add_child(_card)
	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 9)
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(_body)


func _ready() -> void:
	theme = ToonTheme.theme()


func _process(delta: float) -> void:
	if not is_open:
		return
	_clock += delta
	if _clock >= REFRESH_S:
		_clock = 0.0
		_update_dynamic()


func _input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey):
		return
	var key: InputEventKey = event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code: Key = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	if code == KEY_ESCAPE or code == KEY_E:
		close()
		get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		# Klick neben die Karte schließt (die Karte selbst fängt ihre Klicks).
		close()
		accept_event()


## Öffnet die Karte für Teil [param id]; false, wenn es das Teil nicht gibt.
func open(id: int) -> bool:
	if not GameManager.is_running():
		return false
	part_id = id
	# Prüffelder zurücksetzen: sonst behielten Annahme und Lager den Text des zuletzt geöffneten
	# Sägewerks (Paket B, Befund 9.6).
	status_text = ""
	rates_text = ""
	why_text = ""
	if not _rebuild():
		return false
	is_open = true
	visible = true
	_clock = 0.0
	opened.emit()
	return true


func close() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	part_id = -1
	closed.emit()


# --- Aufbau ----------------------------------------------------------------------------------


func _session() -> GameSession:
	return GameManager.session


func _works() -> FactoryWorks:
	return FactoryWorks.ensure(_session().defs, _session().state)


func _plan() -> FactoryPlan.Result:
	if plan_source.is_valid():
		return plan_source.call()
	return null


func _rebuild() -> bool:
	var s: GameSession = _session()
	model = WorksCardModel.build(s, _works(), part_id, _plan())
	if not model.found:
		return false
	for c: Node in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	_build_head()
	if model.machine:
		_build_recipe()
		_build_shift()
	if model.belt:
		_build_belt()
	if model.sorter:
		_build_filters()
	if model.station:
		_build_station()
	_dynamic = VBoxContainer.new()
	_dynamic.add_theme_constant_override("separation", 6)
	_dynamic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.add_child(_dynamic)
	_build_dynamic()
	_build_foot()
	return true


func _row(caption_key: String) -> HBoxContainer:
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = ToonTheme.label(17, ToonTheme.COLOR_MUTED, false, 600)
	l.text = tr(caption_key)
	l.custom_minimum_size = Vector2(150, 0)
	row.add_child(l)
	_body.add_child(row)
	return row


func _build_head() -> void:
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title: Label = ToonTheme.label(28, ToonTheme.COLOR_INK, false, 700)
	title.text = tr(BuildText.part_key(model.type))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var no: Label = ToonTheme.label(18, ToonTheme.COLOR_MUTED, false, 600)
	no.text = tr("CARD_PART_NO") % FactoryTasks.ordinal(_works(), model.id)
	head.add_child(no)
	_body.add_child(head)
	var desc_key: String = BuildText.part_desc_key(model.type)
	if tr(desc_key) != desc_key:
		var d: Label = ToonTheme.label(16, ToonTheme.COLOR_MUTED, true, 500)
		d.text = tr(desc_key)
		_body.add_child(d)
	spec_text = _spec_text()
	if spec_text != "":
		var sp: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, true, 700)
		sp.text = spec_text
		_body.add_child(sp)
	_build_feed()
	var sr: HBoxContainer = HBoxContainer.new()
	sr.add_theme_constant_override("separation", 8)
	sr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status_glyph = BuildGlyph.new(BuildText.GLYPH_OK, ToonTheme.COLOR_GOOD, 20.0)
	sr.add_child(_status_glyph)
	_status = ToonTheme.label(18, ToonTheme.COLOR_INK, false, 700)
	sr.add_child(_status)
	_body.add_child(sr)
	sr.visible = model.machine


## Annahme: woher die Stämme kommen (Abholer, von Hand, Hinweis); Verkaufsstelle: was sie verkauft.
func _build_feed() -> void:
	var fmt: NumberFormat = GameManager.number_format
	feed_text = ""
	var lines: PackedStringArray = []
	for ln: Array in model.feed_lines:
		var key: String = ln[0]
		var args: Array = ln[1]
		match key:
			"CARD_FEED_HAUL":
				var per: String = fmt.number(args[0] as float)
				lines.append(tr(key) % [per, fmt.duration(args[1] as float)])
			"CARD_FEED_WHO":
				var who: String = tr("STAFF_KIND_" + (args[0] as String).to_upper())
				var nums: String = fmt.number(args[3] as float)
				var auto_s: String = fmt.number(args[2] as float)
				lines.append(tr(key) % [who, args[1] as int, auto_s, nums])
			"CARD_FEED_HAND":
				lines.append(tr(key) % fmt.integer(float(args[0] as int)))
			_:
				lines.append(tr(key))
	if model.sell_point:
		lines.append(tr("CARD_SELL_ACCEPTS"))
		if model.sell_goods_min >= 0.0:
			var goods_s: String = fmt.number(model.sell_goods_min)
			lines.append(tr("CARD_SELL_RATE") % [goods_s, fmt.money(model.sell_money_min)])
		if model.sell_last_ago_s >= 0.0:
			lines.append(
				(
					tr("CARD_SELL_LAST")
					% [
						fmt.money(model.sell_last_money),
						fmt.integer(float(model.sell_last_qty)),
						fmt.duration(model.sell_last_ago_s)
					]
				)
			)
		else:
			lines.append(tr("CARD_SELL_NONE"))
	for i: int in lines.size():
		var tone: Color = ToonTheme.COLOR_INK if i == 0 else ToonTheme.COLOR_MUTED
		var l: Label = ToonTheme.label(16, tone, true, 600)
		l.text = lines[i]
		_body.add_child(l)
	feed_text = "\n".join(lines)


## „Braucht: … → Liefert: …“ aus dem Standardrezept (Maschine) bzw. der Kurzbeschreibung des Teils.
func _spec_text() -> String:
	var fmt: NumberFormat = GameManager.number_format
	if model.io_key != "":
		return (
			tr(model.io_key) % model.io_args if not model.io_args.is_empty() else tr(model.io_key)
		)
	if model.spec_in.is_empty() and model.spec_out.is_empty():
		return ""
	var ins: PackedStringArray = []
	for r: WorksCardModel.Rate in model.spec_in:
		ins.append(
			"%s %s" % [tr(BuildText.item_key(r.good)), tr("CARD_PER_MIN") % fmt.number(r.soll)]
		)
	var outs: PackedStringArray = []
	for r: WorksCardModel.Rate in model.spec_out:
		outs.append(
			"%s %s" % [tr(BuildText.item_key(r.good)), tr("CARD_PER_MIN") % fmt.number(r.soll)]
		)
	return tr("CARD_SPEC") % [", ".join(ins), ", ".join(outs)]


func _build_recipe() -> void:
	var row: HBoxContainer = _row("CARD_RECIPE")
	var opt: OptionButton = OptionButton.new()
	opt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	opt.focus_mode = Control.FOCUS_NONE
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", 17)
	var s: GameSession = _session()
	for i: int in model.recipes.size():
		var ch: WorksCardModel.Choice = model.recipes[i]
		var text: String = tr(BuildText.recipe_key(ch.id))
		if not ch.open:
			text += "  (%s)" % tr("CARD_LOCKED")
		opt.add_item(text, i)
		opt.set_item_disabled(i, not ch.open)
		if ch.current:
			opt.select(i)
		if not ch.open:
			opt.set_item_tooltip(i, BuildText.lock_hint(s.defs, ch.unlock_id, tr))
	opt.item_selected.connect(_on_recipe_selected)
	row.add_child(opt)


func _build_shift() -> void:
	var row: HBoxContainer = _row("CARD_SHIFT")
	var s: GameSession = _session()
	for ch: WorksCardModel.Choice in model.shifts:
		var b: Button = _choice_button("%d %%" % ch.value, ch)
		if not ch.open:
			b.tooltip_text = BuildText.lock_hint(s.defs, ch.unlock_id, tr)
		b.pressed.connect(_on_config.bind("shift", ch.value))
		row.add_child(b)
	var kw: Label = ToonTheme.label(16, ToonTheme.COLOR_MUTED, false, 600)
	kw.text = tr("CARD_POWER_KW") % GameManager.number_format.integer(model.power_kw)
	row.add_child(kw)


func _build_belt() -> void:
	var row: HBoxContainer = _row("CARD_BELT_MK")
	var s: GameSession = _session()
	for ch: WorksCardModel.Choice in model.belts:
		var b: Button = _choice_button(tr("CARD_MK") % ch.value, ch)
		if not ch.open:
			b.tooltip_text = BuildText.lock_hint(s.defs, ch.unlock_id, tr)
		b.pressed.connect(_on_config.bind("mk", ch.value))
		row.add_child(b)


func _choice_button(text: String, ch: WorksCardModel.Choice) -> Button:
	var b: Button = ToonTheme.buy_button(
		64, ToonTheme.COLOR_SUN if ch.current else ToonTheme.COLOR_ROW
	)
	b.text = text if ch.open else "%s  [%s]" % [text, tr("CARD_LOCKED")]
	b.disabled = not ch.open
	b.custom_minimum_size = Vector2(70, 38)
	return b


func _build_filters() -> void:
	var goods: PackedStringArray = WorksCardModel.filter_goods(_session().defs.factory3)
	var captions: PackedStringArray = [
		"CARD_FILTER_LEFT", "CARD_FILTER_FORWARD", "CARD_FILTER_RIGHT"
	]
	for i: int in 3:
		var row: HBoxContainer = _row(captions[i])
		var opt: OptionButton = OptionButton.new()
		opt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		opt.focus_mode = Control.FOCUS_NONE
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var values: PackedStringArray = [FILTER_NONE, FILTER_REST, FILTER_OVERFLOW]
		var texts: PackedStringArray = [
			tr("CARD_FILTER_NONE"), tr("CARD_FILTER_REST"), tr("CARD_FILTER_OVERFLOW")
		]
		for g: String in goods:
			values.append(g)
			texts.append(tr(BuildText.item_key(g)))
		var cur: String = model.filters[i] if i < model.filters.size() else FILTER_REST
		for k: int in values.size():
			opt.add_item(texts[k], k)
			if values[k] == cur:
				opt.select(k)
		opt.item_selected.connect(_on_filter_selected.bind(i, values))
		row.add_child(opt)


func _build_station() -> void:
	var row: HBoxContainer = _row("CARD_ROUTE")
	var opt: OptionButton = OptionButton.new()
	opt.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	opt.focus_mode = Control.FOCUS_NONE
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.add_item(tr("CARD_ROUTE_NONE"), 0)
	var ids: PackedStringArray = [""]
	for ch: WorksCardModel.Choice in model.markets:
		var text: String = tr("CARD_MARKET_" + ch.id.to_upper())
		if not ch.open:
			text += "  (%s)" % tr("CARD_LOCKED")
		opt.add_item(text, ids.size())
		opt.set_item_disabled(ids.size(), not ch.open)
		ids.append(ch.id)
		if ch.current:
			opt.select(ids.size() - 1)
	opt.item_selected.connect(_on_market_selected.bind(ids))
	row.add_child(opt)
	var trucks: Label = ToonTheme.label(17, ToonTheme.COLOR_INK, false, 700)
	trucks.text = tr("CARD_TRUCKS") % model.trucks
	row.add_child(trucks)
	var minus: Button = ToonTheme.buy_button(44, ToonTheme.COLOR_ROW)
	minus.text = "−"
	minus.custom_minimum_size = Vector2(44, 38)
	minus.disabled = model.market == "" or model.trucks <= 1
	minus.pressed.connect(_on_trucks.bind(-1))
	row.add_child(minus)
	var plus: Button = ToonTheme.buy_button(44, ToonTheme.COLOR_ROW)
	plus.text = "+"
	plus.custom_minimum_size = Vector2(44, 38)
	plus.disabled = model.market == "" or model.trucks >= MAX_TRUCKS
	plus.pressed.connect(_on_trucks.bind(1))
	row.add_child(plus)


func _build_dynamic() -> void:
	for c: Node in _dynamic.get_children():
		_dynamic.remove_child(c)
		c.queue_free()
	_why = ToonTheme.label(17, ToonTheme.COLOR_ACCENT, true, 700)
	_dynamic.add_child(_why)
	_rates = GridContainer.new()
	_rates.columns = 3
	_rates.add_theme_constant_override("h_separation", 18)
	_rates.add_theme_constant_override("v_separation", 3)
	_rates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dynamic.add_child(_rates)
	_contents = ToonTheme.label(16, ToonTheme.COLOR_MUTED, true, 600)
	_dynamic.add_child(_contents)
	_update_dynamic()


func _build_foot() -> void:
	var foot: HBoxContainer = HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.alignment = BoxContainer.ALIGNMENT_END
	var demolish: Button = ToonTheme.buy_button(250, ToonTheme.COLOR_CORAL)
	demolish.text = (
		tr("CARD_DEMOLISH") % GameManager.number_format.money(model.refund)
		if model.refund > 0.0
		else tr("CARD_DEMOLISH_FREE")
	)
	demolish.pressed.connect(_on_demolish)
	foot.add_child(demolish)
	var close_button: Button = ToonTheme.buy_button(140, ToonTheme.COLOR_SUN)
	close_button.text = tr("CARD_CLOSE")
	close_button.pressed.connect(close)
	foot.add_child(close_button)
	_body.add_child(foot)


## Status, Raten und Inhalt neu schreiben (die Bedienelemente bleiben).
func _update_dynamic() -> void:
	if not is_open and model == null:
		return
	var s: GameSession = _session()
	var w: FactoryWorks = _works()
	if w.map.part(part_id) == null:
		close()
		return
	var fresh: WorksCardModel = WorksCardModel.build(s, w, part_id, _plan())
	if not fresh.found:
		return
	model = fresh
	var fmt: NumberFormat = GameManager.number_format
	if model.machine:
		var key: String = BuildText.status_key(model.status)
		status_text = tr(key) if key != "" else ""
		_status.text = status_text
		var running: bool = model.status == "running"
		_status_glyph.glyph = BuildText.GLYPH_OK if running else BuildText.GLYPH_BAD
		_status_glyph.color = ToonTheme.COLOR_GOOD if running else ToonTheme.COLOR_ACCENT
	why_text = _why_text()
	_why.text = why_text
	_why.visible = why_text != ""
	_fill_rates(fmt)
	_contents.text = _contents_text()
	_contents.visible = _contents.text != ""


## Stillstandsgrund mit Handlungsanweisung (Paket B); leer, wenn nichts zu sagen ist.
func _why_text() -> String:
	if model.why_key == "":
		return ""
	var args: Array = model.why_args.duplicate()
	if model.why_key == "CARD_WHY_WAIT_GOOD" and not args.is_empty():
		args[0] = tr(BuildText.item_key(str(args[0])))
	return tr(model.why_key) % args if not args.is_empty() else tr(model.why_key)


func _rate_cell(text: String, color: Color = ToonTheme.COLOR_INK, grow: bool = false) -> Label:
	var l: Label = ToonTheme.label(17, color, false, 700)
	l.text = text
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL if grow else 0
	_rates.add_child(l)
	return l


func _section(caption_key: String) -> void:
	var h: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
	h.text = "%s · %s" % [tr(caption_key), tr("CARD_RATE_GOOD")]
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rates.add_child(h)
	for head_key: String in ["CARD_RATE_IST", "CARD_RATE_SOLL"]:
		var c: Label = ToonTheme.label(15, ToonTheme.COLOR_MUTED, false, 600)
		c.text = tr(head_key)
		_rates.add_child(c)


## Ein Block „Eingang“ bzw. „Ausgang“: je Gut Ist (− = unbekannt) gegen Soll.
func _rate_block(caption_key: String, rows: Array[WorksCardModel.Rate], fmt: NumberFormat) -> void:
	if rows.is_empty():
		return
	_section(caption_key)
	for r: WorksCardModel.Rate in rows:
		_rate_cell(tr(BuildText.item_key(r.good)), ToonTheme.COLOR_INK, true)
		_rate_cell(tr("CARD_PER_MIN") % fmt.number(r.ist) if r.ist >= 0.0 else "–")
		var low: bool = r.soll > 1e-9 and r.ist >= 0.0 and r.ist < r.soll * 0.9
		_rate_cell(
			tr("CARD_PER_MIN") % fmt.number(r.soll),
			ToonTheme.COLOR_ACCENT if low else ToonTheme.COLOR_INK
		)


func _fill_rates(fmt: NumberFormat) -> void:
	for c: Node in _rates.get_children():
		_rates.remove_child(c)
		c.queue_free()
	_rate_block("CARD_RATE_IN", model.inputs, fmt)
	var outs: Array[WorksCardModel.Rate] = model.rates if model.machine else model.outputs
	_rate_block("CARD_RATE_OUT", outs, fmt)
	_rates.visible = _rates.get_child_count() > 0
	var lines: PackedStringArray = []
	for r: WorksCardModel.Rate in outs:
		lines.append("%s %s/%s" % [r.good, fmt.number(r.ist), fmt.number(r.soll)])
	rates_text = "; ".join(lines)


func _contents_text() -> String:
	var parts: PackedStringArray = []
	var fmt: NumberFormat = GameManager.number_format
	for good: String in model.contents:
		var qty: float = model.contents[good]
		parts.append("%s × %s" % [fmt.integer(qty), tr(BuildText.item_key(good))])
	var list: String = ", ".join(parts)
	if model.buffer_cap > 0:
		var head: String = (
			tr("CARD_BUFFER") % [fmt.integer(model.buffer_used), fmt.integer(model.buffer_cap)]
		)
		return head + (" (%s)" % list if list != "" else "")
	return tr("CARD_CONTENTS") % list if list != "" else ""


# --- Befehle ---------------------------------------------------------------------------------


func _send(cmd: Dictionary) -> CommandResult:
	var res: CommandResult = GameManager.submit(cmd)
	_rebuild()
	return res


func _on_recipe_selected(index: int) -> void:
	if index < 0 or index >= model.recipes.size():
		return
	_send(model.config_command("recipe", model.recipes[index].id))


func _on_config(key: String, value: int) -> void:
	_send(model.config_command(key, value))


func _on_filter_selected(index: int, filter_no: int, values: PackedStringArray) -> void:
	var list: PackedStringArray = model.filters.duplicate()
	while list.size() < 3:
		list.append(FILTER_REST)
	list[filter_no] = values[index]
	_send(model.config_command("filters", list))


func _on_market_selected(index: int, ids: PackedStringArray) -> void:
	_send(model.route_command(ids[index], maxi(model.trucks, 1)))


func _on_trucks(delta: int) -> void:
	_send(model.route_command(model.market, clampi(model.trucks + delta, 1, MAX_TRUCKS)))


func _on_demolish() -> void:
	var cmd: Dictionary = model.remove_command()
	var res: CommandResult = GameManager.submit(cmd)
	if res.ok:
		close()
	else:
		_rebuild()
