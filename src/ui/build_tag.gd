class_name BuildTag
extends PanelContainer
## Schild am Ghost (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.3): neben dem Fadenkreuz steht,
## was ein Klick bewirkt: Name und Preis („56 $ – Säge Nr. 7“), bei Bändern, Reihen und Flächen
## die Zahl der Teile, beim Abriss die Erstattung, bei einer Ablehnung der Grund als Satz mit
## Symbol und Zelle, dazu die Teile, mit denen das Teil verbinden würde. Die Farbe (grün oder
## koralle) verstärkt nur, was Symbol und Text schon sagen. Fabrik-Umbau Paket A: Liegt im
## Setzen-Modus ein Teil im Fadenkreuz und ist kein Band gewählt, nennt das Schild dieses Teil
## („Sägewerk Nr. 2“, Status, „braucht … → liefert …“, „E: Werks-Karte“) statt des gewählten; beim
## Band steht vor dem ersten Klick „Klick: Band ab hier“, danach die Umbauten am Bestand (Kurve,
## Zusammenführung, Verteiler) und der Preis minus Erstattung.

## Texte der Umbauten am Bestand ([constant BuildBeltLink.NOTE_CONTINUE] …), wörtlich als Keys.
const NOTE_KEYS: Dictionary[String, String] = {
	"continue": "BUILD_TAG_NOTE_CONTINUE",
	"join": "BUILD_TAG_NOTE_JOIN",
	"merge": "BUILD_TAG_NOTE_MERGE",
	"split": "BUILD_TAG_NOTE_SPLIT",
}

## Titelzeile, Preiszeile, Grund und Verbindungen (Tests).
var title_text: String = ""
var price_text: String = ""
var reason_text: String = ""
var links_text: String = ""
var extra_text: String = ""
## Hinweiszeile „E: Werks-Karte“ (nur beim anvisierten Teil, Tests).
var hint_text: String = ""
## true, solange das Schild das anvisierte Teil beschreibt (Tests).
var shows_part: bool = false

var _glyph: BuildGlyph
var _title: Label
var _price: Label
var _reason: HBoxContainer
var _reason_glyph: BuildGlyph
var _reason_label: Label
var _links: Label
var _extra: Label
var _hint: Label
var _num_key: String = ""
var _num: int = 1


func _init() -> void:
	name = "BuildTag"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	style.content_margin_left = 12.0
	style.content_margin_right = 14.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 9.0
	add_theme_stylebox_override("panel", style)
	custom_minimum_size = Vector2(280, 0)
	var col: VBoxContainer = VBoxContainer.new()
	col.add_theme_constant_override("separation", 3)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(head)
	_glyph = BuildGlyph.new(BuildText.GLYPH_OK, ToonTheme.COLOR_GOOD, 24.0)
	head.add_child(_glyph)
	_title = ToonTheme.label(20, ToonTheme.COLOR_INK, false, 700)
	head.add_child(_title)
	_price = ToonTheme.label(18, ToonTheme.COLOR_INK, false, 600)
	col.add_child(_price)
	_reason = HBoxContainer.new()
	_reason.add_theme_constant_override("separation", 8)
	_reason.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(_reason)
	_reason_glyph = BuildGlyph.new(BuildText.GLYPH_BAD, ToonTheme.COLOR_BAD, 20.0)
	_reason_glyph.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_reason.add_child(_reason_glyph)
	_reason_label = ToonTheme.label(17, ToonTheme.COLOR_BAD, true, 700)
	_reason_label.custom_minimum_size = Vector2(250, 0)
	_reason.add_child(_reason_label)
	_links = ToonTheme.label(16, ToonTheme.COLOR_GOOD, true, 600)
	col.add_child(_links)
	_extra = ToonTheme.label(15, ToonTheme.COLOR_MUTED, true, 600)
	_extra.custom_minimum_size = Vector2(250, 0)
	col.add_child(_extra)
	_hint = ToonTheme.label(15, ToonTheme.COLOR_ACCENT, false, 700)
	col.add_child(_hint)
	visible = false


## Zeigt die Vorschau [param pv] des Werkzeugs [param t]; verbirgt das Schild ohne Vorschau.
## Liegt ein Teil im Fadenkreuz (und ist kein Band gewählt), beschreibt es dieses Teil.
func show_preview(pv: BuildPreview.Result, t: BuildTool) -> void:
	if t.session == null:
		visible = false
		return
	var part: FactoryMap.Part = _hovered(t)
	if part != null:
		_show_part(part, t)
		return
	shows_part = false
	hint_text = ""
	if pv == null or pv.kind == BuildPreview.KIND_NONE:
		visible = false
		return
	var fmt: NumberFormat = GameManager.number_format
	var w: FactoryWorks = t.works()
	title_text = _title_of(pv)
	price_text = _price_of(pv, w, fmt)
	reason_text = _reason_of(pv)
	links_text = _links_of(pv)
	extra_text = _extra_of(pv, t)
	_apply(pv.ok, pv.reason)


## Teil im Fadenkreuz, wenn das Schild es nennen soll: nur im Setzen-Modus, ohne gewähltes Band
## und ohne Blaupause oder Boden-Werkzeug (die zielen auf das Gelände).
func _hovered(t: BuildTool) -> FactoryMap.Part:
	if t.hover_id < 0 or t.mode != BuildTool.Mode.PLACE or t.dragging:
		return null
	var def: DefsFactory3.PartDef = t.session.defs.factory3.part(t.current_type())
	if def == null or def.is_belt():
		return null
	return t.works().map.part(t.hover_id)


func _apply(ok: bool, reason: String) -> void:
	_title.text = title_text
	_price.text = price_text
	_price.visible = price_text != ""
	_reason.visible = reason_text != ""
	_reason_label.text = reason_text
	_reason_glyph.glyph = BuildText.glyph_of(reason)
	_links.text = links_text
	_links.visible = links_text != ""
	_extra.text = extra_text
	_extra.visible = extra_text != ""
	_hint.text = hint_text
	_hint.visible = hint_text != ""
	_glyph.glyph = BuildText.GLYPH_OK if ok else BuildText.glyph_of(reason)
	_glyph.color = ToonTheme.COLOR_GOOD if ok else ToonTheme.COLOR_BAD
	visible = true
	# Ohne neue Größe bliebe das Schild nach einer langen Meldung so hoch wie diese.
	reset_size()


## Das anvisierte Teil: „Sägewerk Nr. 2“, Status der Maschine, „braucht … → liefert …“ und der
## Hinweis auf die Werks-Karte.
func _show_part(p: FactoryMap.Part, t: BuildTool) -> void:
	var s: GameSession = t.session
	var w: FactoryWorks = t.works()
	var def: DefsFactory3.PartDef = s.defs.factory3.part(p.type)
	shows_part = true
	title_text = tr("BUILD_TAG_HOVER") % [_part_name(p.type), _number_of(w, p)]
	price_text = ""
	reason_text = ""
	links_text = ""
	extra_text = ""
	if def != null and def.is_machine():
		var key: String = BuildText.status_key(w.sim.status_of(p.id))
		price_text = tr(key) if key != "" else ""
		extra_text = _flow_text(BuildMenuModel.flow_of(s.defs, s.state, def, p.recipe))
		var recipes: String = _recipes_text(s, def, p.recipe)
		if recipes != "":
			extra_text = extra_text + "\n" + recipes if extra_text != "" else recipes
	hint_text = tr("BUILD_TAG_CARD")
	_apply(true, "")


## „Rezepte: Bretter sägen (aktiv) · Rundholz sägen (gesperrt)“: alle Rezepte der Maschine, wenn
## sie mehr als eines hat (leer sonst); [param active] ist das eingestellte Rezept der Maschine.
func _recipes_text(s: GameSession, def: DefsFactory3.PartDef, active: String) -> String:
	var list: Array[RecipeBook.Entry] = RecipeBook.for_machine(s.defs, s.state, def.id)
	if list.size() < 2:
		return ""
	if active == "":
		active = BuildMenuModel.standard_recipe(s.defs, s.state, def).id
	var names: PackedStringArray = []
	for r: RecipeBook.Entry in list:
		var shown: String = tr(r.name_key())
		if r.id == active:
			shown = tr("BUILD_TAG_RECIPE_ACTIVE") % shown
		elif not r.unlocked:
			shown = "%s (%s)" % [shown, tr("RECIPES_LOCKED")]
		names.append(shown)
	return tr("BUILD_TAG_RECIPES") % " · ".join(names)


## „braucht Stamm … → liefert Brett …“ (leer ohne Rezept).
func _flow_text(c: BuildMenuModel.Card) -> String:
	if not c.has_flow():
		return ""
	return tr("BUILD_TAG_FLOW") % [_rates_text(c.needs), _rates_text(c.gives)]


func _rates_text(rows: Array[BuildMenuModel.Rate]) -> String:
	if rows.is_empty():
		return tr("BUILD_TAG_FLOW_NONE")
	var names: PackedStringArray = []
	var fmt: NumberFormat = GameManager.number_format
	for r: BuildMenuModel.Rate in rows:
		var good: String = tr(BuildText.item_key(r.item))
		names.append(tr("BUILD_MENU_RATE") % [good, fmt.compact(r.per_min)])
	return ", ".join(names)


## Laufende Nummer des Teils unter den Teilen seiner Art (nach ID), gemerkt je Teil und Bestand.
func _number_of(w: FactoryWorks, p: FactoryMap.Part) -> int:
	var key: String = "%d|%d" % [p.id, w.map.rev]
	if key == _num_key:
		return _num
	var n: int = 0
	for id: int in w.map.ids():
		if w.map.part(id).type == p.type:
			n += 1
		if id == p.id:
			break
	_num_key = key
	_num = n
	return n


func _part_name(type: String) -> String:
	return tr(BuildText.part_key(type))


func _title_of(pv: BuildPreview.Result) -> String:
	var n: int = pv.parts.size()
	var text: String = _part_name(pv.type)
	match pv.kind:
		BuildPreview.KIND_BELT:
			text = tr("BUILD_TAG_BELT") % [n, _belt_mk(pv)]
		BuildPreview.KIND_BELT_START:
			text = tr("BUILD_TAG_BELT_START")
		BuildPreview.KIND_ROW, BuildPreview.KIND_AREA:
			text = tr("BUILD_TAG_ROW") % [text, n]
		BuildPreview.KIND_DEMOLISH:
			text = tr("BUILD_TAG_DEMOLISH") % pv.victims.size()
		BuildPreview.KIND_COPY:
			text = tr("BUILD_TAG_COPY") % n
		BuildPreview.KIND_PASTE:
			text = tr("BUILD_TAG_PASTE") % [pv.label, n]
		BuildPreviewGround.KIND_LEVEL:
			text = tr("BUILD_TAG_LEVEL") % [pv.rect.size.x * pv.rect.size.y, pv.height_cm * 0.01]
		BuildPreviewGround.KIND_CLEAR:
			text = tr("BUILD_TAG_CLEAR") % (pv.rect.size.x * pv.rect.size.y)
	return text


func _belt_mk(pv: BuildPreview.Result) -> int:
	return pv.parts[0].mk if not pv.parts.is_empty() else 1


func _price_of(pv: BuildPreview.Result, w: FactoryWorks, fmt: NumberFormat) -> String:
	match pv.kind:
		BuildPreview.KIND_DEMOLISH:
			return tr("BUILD_TAG_REFUND") % fmt.money(pv.refund) if pv.ok else ""
		BuildPreview.KIND_COPY:
			return tr("BUILD_TAG_SLOT") % (pv.slot + 1) if pv.slot >= 0 else ""
		BuildPreview.KIND_BELT_START:
			return ""
	var money: String = fmt.money(pv.price) if pv.price > 0.0 else tr("BUILD_FREE")
	if pv.kind == BuildPreview.KIND_BELT and pv.refund > 0.0:
		return tr("BUILD_TAG_NET") % [money, fmt.money(pv.refund)]
	if pv.kind == BuildPreview.KIND_PLACE:
		return tr("BUILD_TAG_PRICE") % [money, _part_name(pv.type), w.map.count_type(pv.type) + 1]
	return money


func _reason_of(pv: BuildPreview.Result) -> String:
	if pv.ok or pv.reason == "":
		return ""
	var key: String = BuildText.reason_key(pv.reason)
	return "%s (%d, %d)" % [tr(key), pv.cell.x, pv.cell.y]


func _links_of(pv: BuildPreview.Result) -> String:
	if pv.links.is_empty():
		return ""
	var names: PackedStringArray = []
	for l: FactoryBuild.Link in pv.links:
		var n: String = _part_name(l.type)
		if not names.has(n):
			names.append(n)
	return tr("BUILD_TAG_LINKS") % ", ".join(names)


func _extra_of(pv: BuildPreview.Result, t: BuildTool) -> String:
	var lines: PackedStringArray = []
	if pv.kind == BuildPreview.KIND_PLACE and pv.parts.size() == 1:
		var p: FactoryMap.Part = pv.parts[0]
		if p.recipe != "":
			lines.append(tr("BUILD_TAG_RECIPE") % tr(BuildText.recipe_key(p.recipe)))
	if pv.kind == BuildPreview.KIND_BELT:
		for note: String in pv.notes:
			var note_key: String = NOTE_KEYS.get(note, "BUILD_TAG_NOTE_CONTINUE")
			lines.append(tr(note_key))
		if t.dragging:
			lines.append(tr("BUILD_TAG_BELT_END"))
			var corner_hint: String = (
				"BUILD_TAG_BELT_AUTO"
				if t.corner == FactoryBuild.CORNER_AUTO
				else "BUILD_TAG_BELT_CORNER"
			)
			lines.append(tr(corner_hint))
			if t.belt_armed:
				lines.append(tr("BUILD_TAG_BELT_ARMED"))
	return "\n".join(lines)
