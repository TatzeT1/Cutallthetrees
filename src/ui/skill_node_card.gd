class_name SkillNodeCard
extends PanelContainer
## Tooltip-Karte eines Knotens der Wachstumsstrategie (M5.5 Teil 5, Konzept 7.3): Icon und
## Name, Rang, eine Zeile Witz (die vorhandenen Beschreibungen), Wirkung, Preis und
## Voraussetzung, darunter was ein Klick tut. Nur Darstellung; die Werte kommen aus
## [method SkillTree.status].
##
## Produzenten (Fabrik-Umbau Paket C): Zeile „12/20 Plätze“ und „Entlassen“ (Rechtsklick auf den
## Knoten, solange die Karte steht; Umschalt = 10 Stück) mit 50 % Abfindung; die Karte nimmt
## die Taste selbst ([method _input]), weil die Baumansicht Mausknöpfe nur zum Kaufen kennt.

const WIDTH: float = 340.0

var node_id: String = ""

var _icon: TextureRect
var _title: Label
var _level: Label
var _desc: Label
var _effects: Label
var _cost: Label
var _req: Label
var _action: Label
var _dismiss: Label
## Produzent der Karte ("" = kein Produzent oder nichts zu entlassen).
var _producer_id: String = ""


func _init() -> void:
	name = "NodeCard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(WIDTH, 0)
	add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 16))
	var v: VBoxContainer = VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(head)
	_icon = TextureRect.new()
	_icon.custom_minimum_size = Vector2(52, 52)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(_icon)
	var titles: VBoxContainer = VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_child(titles)
	_title = ToonTheme.label(21, ToonTheme.COLOR_INK, true, 700)
	_title.custom_minimum_size = Vector2(WIDTH - 98.0, 0)
	titles.add_child(_title)
	_level = ToonTheme.label(15, ToonTheme.COLOR_MUTED)
	titles.add_child(_level)
	_desc = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 500)
	_desc.custom_minimum_size = Vector2(WIDTH - 36.0, 0)
	v.add_child(_desc)
	_effects = ToonTheme.label(17, ToonTheme.COLOR_GOOD, true)
	_effects.custom_minimum_size = Vector2(WIDTH - 36.0, 0)
	v.add_child(_effects)
	_cost = ToonTheme.label(19, ToonTheme.COLOR_ACCENT, false, 700)
	v.add_child(_cost)
	_req = ToonTheme.label(15, ToonTheme.COLOR_BAD, true)
	_req.custom_minimum_size = Vector2(WIDTH - 36.0, 0)
	v.add_child(_req)
	_action = ToonTheme.label(15, ToonTheme.COLOR_INK, true, 700)
	_action.custom_minimum_size = Vector2(WIDTH - 36.0, 0)
	v.add_child(_action)
	_dismiss = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 700)
	_dismiss.custom_minimum_size = Vector2(WIDTH - 36.0, 0)
	v.add_child(_dismiss)


## Füllt die Karte für den Knoten [param n] mit Zustand [param s].
func show_node(
	n: SkillTree.SkillNode, s: SkillTree.Status, fmt: NumberFormat, recommended: bool
) -> void:
	node_id = n.id
	_icon.texture = SkillIcons.texture(n)
	_icon.modulate = Color(1, 1, 1, 0.35) if s.state == SkillTree.State.TEASER else Color.WHITE
	var teaser: bool = s.state == SkillTree.State.TEASER
	_title.text = tr("TREE_TEASER_NAME") if teaser else tr(s.name_key)
	_level.text = level_text(n, s, fmt)
	_level.visible = _level.text != ""
	_desc.text = "" if teaser or s.desc_key == "" else tr(s.desc_key)
	_desc.visible = _desc.text != ""
	_effects.text = "" if teaser else ToonTheme.effects_joined(s.effects, "\n")
	_effects.visible = _effects.text != ""
	var full: bool = is_full(n, s)
	var more: bool = (
		n.kind == SkillTree.KIND_PRODUCER and s.state == SkillTree.State.OWNED and not full
	)
	var priced: bool = (
		more
		or s.state in [SkillTree.State.AVAILABLE, SkillTree.State.AFFORDABLE]
		or (s.state == SkillTree.State.LOCKED and s.cost > 0.0)
	)
	_cost.visible = priced and not teaser and not full
	if _cost.visible:
		var amount: String = "" if s.amount <= 1 else "×%d  " % s.amount
		_cost.text = tr("TREE_CARD_COST") % (amount + fmt.money(s.cost))
		_cost.add_theme_color_override(
			"font_color",
			(
				ToonTheme.COLOR_ACCENT
				if s.state == SkillTree.State.AFFORDABLE
				else ToonTheme.COLOR_MUTED
			)
		)
	_req.visible = (
		s.req_key != ""
		and s.req_have < s.req_count
		and s.state in [SkillTree.State.LOCKED, SkillTree.State.TEASER]
	)
	if _req.visible:
		_req.text = ToonTheme.req_text(fmt, s.req_key, s.req_count, s.req_have)
	_action.text = tr(
		"TREE_ACTION_FULL" if full else ("TREE_ACTION_SAVE" if more else action_key(s, recommended))
	)
	var dismissable: bool = n.kind == SkillTree.KIND_PRODUCER and s.level > 0 and not teaser
	_producer_id = n.refs[0] if dismissable else ""
	_dismiss.visible = dismissable
	if dismissable:
		_dismiss.text = tr("TREE_CARD_DISMISS") % fmt.money(s.dismiss_refund)
	reset_size()


func _input(event: InputEvent) -> void:
	if _producer_id == "" or not is_visible_in_tree():
		return
	var mb: InputEventMouseButton = event as InputEventMouseButton
	if mb == null or not mb.pressed or mb.button_index != MOUSE_BUTTON_RIGHT:
		return
	var n: int = 10 if mb.shift_pressed else 1
	GameManager.submit(GameCommand.producer_dismiss(_producer_id, n))
	get_viewport().set_input_as_handled()


## true, wenn alle Plätze der Stufe belegt sind (Produzent mit Limit).
static func is_full(n: SkillTree.SkillNode, s: SkillTree.Status) -> bool:
	return n.kind == SkillTree.KIND_PRODUCER and s.slot_limit > 0 and s.level >= s.slot_limit


## Rang-Zeile: „Rang 2/4“, „Bestand 25“, „Gewählt“ usw. ("" = keine).
static func level_text(n: SkillTree.SkillNode, s: SkillTree.Status, fmt: NumberFormat) -> String:
	match n.kind:
		SkillTree.KIND_PRODUCER:
			if s.slot_limit > 0:
				return (
					TranslationServer.translate("TREE_CARD_SLOTS")
					% [fmt.integer(s.level), fmt.integer(s.slot_limit)]
				)
			return TranslationServer.translate("TREE_CARD_OWNED") % fmt.integer(s.level)
		SkillTree.KIND_RANK:
			return TranslationServer.translate("TREE_CARD_RANK") % [s.level, s.max_level]
	return ""


## Was ein Klick gerade tut (Übersetzungs-Key).
static func action_key(s: SkillTree.Status, recommended: bool) -> String:
	if s.placeholder and s.state != SkillTree.State.OWNED:
		return "TREE_ACTION_PLACEHOLDER"
	match s.state:
		SkillTree.State.AFFORDABLE:
			return "TREE_ACTION_BUY_RECOMMENDED" if recommended else "TREE_ACTION_BUY"
		SkillTree.State.AVAILABLE:
			return "TREE_ACTION_SAVE"
		SkillTree.State.OWNED:
			return "TREE_ACTION_OWNED"
	return "TREE_ACTION_LOCKED"
