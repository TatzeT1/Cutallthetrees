class_name Hud
extends Control
## Cartoon-HUD (M5.5 Teil 5, Konzept 8.1/8.2): klein, comichaft, wenige Plaketten mit Icon und
## hochzählender Zahl. Dauerhaft sichtbar sind höchstens sechs Elemente ([HudModel.PERMANENT]):
## - oben links die Kapital-Plakette mit den Chips Bäume/s und $/Baum,
## - oben Mitte die Kompass-Leiste (im Fahrzeug mit Höhenmesser),
## - oben rechts die Stamm-Leiste mit nächstem Wahrzeichen und Prozent-Gag,
## - das Fadenkreuz,
## - unten rechts der Baum-Knopf (Tab, Zahl der bezahlbaren Knoten, Q mit empfohlenem Kauf),
##   daneben Karte (M), Klemmbrett (O) und Einstellungen (Esc),
## - darüber die Minimap ([Minimap], M6 Teil 4; ausblendbar in den Einstellungen).
## Bei Anlass: Tasten-Hinweis neben dem Fadenkreuz ([InteractPrompt], Playtest-Runde 2),
## Kontext-Hinweis unten Mitte, Maßstab ab 250 m. Ticker-Blase, Ereignis-Karten und
## Toasts sind eigene Knoten der Hauptszene. Alles Weitere steht im Klemmbrett (O).
## Liest den Zustand über den GameManager; Zahlen aus dem Core.

## Klick auf den Baum-Knopf, das Klemmbrett oder das Zahnrad (bei freier Maus).
signal tree_pressed
signal overview_pressed
## Klick auf den Karten-Knopf (große Karte, Taste M; M6 Teil 4).
signal map_pressed
## Klick auf den Endlos-Knopf (nur im Endlos-Modus sichtbar).
signal endless_pressed
signal settings_pressed

## Baum-Knopf: Zahl und Empfehlung höchstens so oft neu rechnen (s).
const TREE_REFRESH_S: float = 0.5
const MARGIN: float = 14.0
## Minimap unten rechts: Abstand zum Rand und Höhe der Knopfleiste darunter (M6 Teil 4).
const MINIMAP_LIFT: float = 88.0

var _endless_button: Button
var _minimap: Minimap
var _capital: HudBadge
var _rate: HudBadge
var _price: HudBadge
## Trage-Anzeige (M5.7 Teil 2): Stämme auf Trage/Pritsche und ihr Wert beim Händler.
var _carry: PanelContainer
var _carry_label: Label
## Plantage-Zeile (FORTSCHRITT 7.5, [PlantationHud]) und Endlos-Titel; Neuberechnung höchstens
## einmal je Sekunde.
var _plant: PanelContainer
var _plant_label: Label
var _plant_left: float = 0.0
var _compass: CompassBar
var _stump: StumpBar
var _crosshair: Crosshair
## Tasten-Hinweis neben dem Fadenkreuz (Playtest-Runde 2, Paket A).
var _interact: InteractPrompt
## Satz-Anzeige und XP-Leisten während des Trainings (M5.10 Teil B4).
var _gym: GymPanel
## Körper-Anzeige (Stufe, Titel, Ausdauer, Kosten) und Erschöpfungs-Rand (M5.10 B3).
var _body: BodyHud
var _growth_btn: Button
var _tree_seen: bool = false
var _tree_seen_ready: bool = false
var _hint: KeyHint
var _scale_bar: ScaleBar
var _tree_button: PanelContainer
var _tree_count: Label
var _count_badge: PanelContainer
var _rec_icon: TextureRect
var _rec_price: Label
var _rec_box: HBoxContainer
var _readout: String = ""
var _tree_left: float = 0.0
var _last_rec: String = "?"
## Letzte Maßstabswerte (für die Neuübersetzung bei Sprachwechsel).
var _scale_shown: bool = false
var _scale_mpp: float = 0.0
var _scale_tile: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	theme = ToonTheme.theme()
	_build()
	GameManager.session_started.connect(_on_session_started)
	GameManager.ticked.connect(refresh)
	GameManager.clicked.connect(_on_clicked)
	GameManager.purchased.connect(_on_purchased)
	refresh(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and is_node_ready():
		# Das Zahlenformat folgt der Sprache; der GameManager bekommt dieselbe Meldung.
		GameManager.number_format.set_locale(TranslationServer.get_locale())
		_capital.reformat()
		_rate.reformat()
		_price.reformat()
		_last_rec = "?"
		refresh(true)
		show_scale(_scale_shown, _scale_mpp, _scale_tile)


# --- Aufbau ------------------------------------------------------------------------------


func _build() -> void:
	_crosshair = Crosshair.new()
	_crosshair.name = "Crosshair"
	_crosshair.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_crosshair)
	_interact = InteractPrompt.new()
	_interact.money_format = func(v: float) -> String: return GameManager.number_format.money(v)
	add_child(_interact)
	_gym = GymPanel.new()
	add_child(_gym)
	var fmt_money: Callable = func(v: float) -> String: return GameManager.number_format.money(v)
	var top_left: VBoxContainer = VBoxContainer.new()
	top_left.name = "CapitalBadge"
	top_left.position = Vector2(MARGIN, 10.0)
	top_left.add_theme_constant_override("separation", 6)
	top_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_left)
	_capital = HudBadge.new(SkillIcons.hud("capital"), 40.0, 30, ToonTheme.COLOR_SUN)
	_capital.name = "Capital"
	_capital.formatter = fmt_money
	top_left.add_child(_capital)
	_unique(_capital.value_label, "CapitalValue")
	var chips: HBoxContainer = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	chips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_left.add_child(chips)
	_rate = HudBadge.new(SkillIcons.hud("trees_per_second"), 24.0, 17)
	_rate.name = "Rate"
	_rate.formatter = func(v: float) -> String:
		return tr("HUD_PER_SECOND") % GameManager.number_format.number(v)
	chips.add_child(_rate)
	_unique(_rate.value_label, "RateValue")
	_price = HudBadge.new(SkillIcons.hud("price_tag"), 24.0, 17)
	_price.name = "Price"
	_price.formatter = fmt_money
	chips.add_child(_price)
	_unique(_price.value_label, "PriceValue")
	_build_carry(top_left)
	_body = BodyHud.new()
	top_left.add_child(_body)
	add_child(_body.vignette)
	move_child(_body.vignette, 0)
	add_child(_body.fx)
	move_child(_body.fx, 0)
	_build_plant(top_left)
	_compass = CompassBar.new()
	add_child(_compass)
	_compass.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_compass.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 10
	)
	_stump = StumpBar.new()
	add_child(_stump)
	_stump.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_stump.set_anchors_and_offsets_preset(
		Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN)
	)
	_unique(_stump, "StumpBar")
	_unique(_stump.landmark_label, "LandmarkLabel")
	_unique(_stump.percent_label, "PercentLabel")
	_hint = KeyHint.new()
	add_child(_hint)
	_hint.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.set_anchors_and_offsets_preset(
		Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, int(KeyHint.BASE_LIFT)
	)
	_scale_bar = ScaleBar.new()
	_scale_bar.name = "ScaleBar"
	_scale_bar.visible = false
	_scale_bar.position = Vector2(MARGIN, 120.0)
	_scale_bar.add_theme_stylebox_override("panel", ToonTheme.card(ToonTheme.COLOR_PAPER, 14))
	add_child(_scale_bar)
	_build_tree_button()
	_build_minimap()


## Minimap (M6 Teil 4) unten rechts über der Knopfleiste; Inhalt liefert [MapUi].
func _build_minimap() -> void:
	_minimap = Minimap.new()
	add_child(_minimap)
	_minimap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_minimap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_minimap.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN)
	)
	_minimap.offset_top -= MINIMAP_LIFT
	_minimap.offset_bottom -= MINIMAP_LIFT


func minimap() -> Minimap:
	return _minimap


## Trage-Chip unter den Chips (Teil der Kapital-Plakette, kein weiteres Dauer-Element).
func _build_carry(parent: Control) -> void:
	_carry = PanelContainer.new()
	_carry.name = "CarryChip"
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	style.content_margin_left = 8.0
	style.content_margin_right = 10.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 3.0
	_carry.add_theme_stylebox_override("panel", style)
	_carry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_carry.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_carry.visible = false
	parent.add_child(_carry)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_carry.add_child(row)
	var icon: TextureRect = TextureRect.new()
	icon.texture = SkillIcons.named("ref_firewood")
	icon.custom_minimum_size = Vector2(24, 24)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon)
	_carry_label = ToonTheme.label(17, ToonTheme.COLOR_INK, false, 700)
	row.add_child(_carry_label)
	_unique(_carry_label, "CarryValue")


## Plantage-Zeile unter den Chips: nur sichtbar, solange die Plantage Bestand oder Personal hat.
func _build_plant(parent: Control) -> void:
	_plant = PanelContainer.new()
	_plant.name = "PlantChip"
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 14)
	style.content_margin_left = 8.0
	style.content_margin_right = 10.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 3.0
	_plant.add_theme_stylebox_override("panel", style)
	_plant.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plant.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_plant.visible = false
	parent.add_child(_plant)
	_plant_label = ToonTheme.label(15, ToonTheme.COLOR_INK, false, 700)
	_plant.add_child(_plant_label)
	_unique(_plant_label, "PlantValue")


## Plantage- und Endlos-Zeile aus dem Spielstand (Text aus [PlantationHud]).
func refresh_plant() -> void:
	if _plant == null or not GameManager.is_running():
		return
	var session: GameSession = GameManager.session
	var fmt: NumberFormat = GameManager.number_format
	var f: DefsProgress.ForestryDef = session.sim.haul.forestry_def(
		session.eco.modifiers(session.state)
	)
	var ln: PlantationHud.Line = PlantationHud.line(session.state, f, session.concession())
	var parts: PackedStringArray = []
	if ln.visible:
		var soil: String = "%d %%" % roundi(ln.quality * 100.0)
		match ln.key:
			"HUD_PLANT_EMPTY":
				parts.append(tr(ln.key))
			"HUD_PLANT_RIPE":
				parts.append(tr(ln.key) % [fmt.compact(float(ln.stock)), soil])
			_:
				parts.append(
					tr(ln.key) % [fmt.compact(float(ln.stock)), fmt.duration(ln.ripe_in_s), soil]
				)
		if ln.warn:
			parts.append(tr("HUD_PLANT_WARN"))
	_plant.visible = not parts.is_empty()
	_plant_label.text = " · ".join(parts)


## Trage-Anzeige aus dem Spielstand: „Trage 2/3 · Pritsche 5/20 · ≈ 120 $ beim Händler“.
func refresh_carry() -> void:
	if _carry == null or not GameManager.is_running():
		return
	var session: GameSession = GameManager.session
	var me: PlayerState = session.state.player(GameManager.local_player())
	if me == null or not session.defs.hand_logs.enabled:
		_carry.visible = false
		return
	var m: Economy.Modifiers = session.eco.modifiers(session.state)
	var cap: int = HandLogCommands.capacity(session.defs, m)
	var parts: PackedStringArray = HudModel.carry_parts(
		me.logs.size(), cap, me.truck_logs.size(), session.defs.hand_logs.truck_bed
	)
	var goods: Dictionary = FactoryCarry.worth(session.defs, session.eco, session.state, me)
	_carry.visible = not parts.is_empty() or (goods["count"] as int) > 0
	if not _carry.visible:
		return
	var words: PackedStringArray = []
	if not me.logs.is_empty():
		words.append(tr("HUD_CARRY_LOGS") % parts[0])
	if not me.truck_logs.is_empty():
		words.append(tr("HUD_CARRY_TRUCK") % parts[parts.size() - 1])
	if (goods["count"] as int) > 0:
		words.append(tr("HUD_CARRY_GOODS") % FactoryCarry.line(me, tr))
	var conc: Concession = session.concession()
	var u: float = HandLogCommands.unit(session.eco, conc, session.state, m)
	var codes: PackedInt32Array = me.logs + me.truck_logs
	var worth: float = HandLogs.value_of(conc, codes, u, session.defs.hand_logs.hand_delivery_mult)
	worth += goods["money"] as float
	words.append(tr("HUD_CARRY_WORTH") % GameManager.number_format.money(worth))
	_carry_label.text = " · ".join(words)


## Text der Trage-Anzeige ("" = ausgeblendet; Tests).
func carry_text() -> String:
	return _carry_label.text if _carry != null and _carry.visible else ""


func _unique(n: Node, unique: String) -> void:
	n.name = unique
	n.owner = self
	n.unique_name_in_owner = true


func _build_tree_button() -> void:
	_tree_button = PanelContainer.new()
	_tree_button.name = "TreeButton"
	var style: StyleBoxFlat = ToonTheme.card(ToonTheme.COLOR_PAPER, 18)
	style.content_margin_left = 8.0
	style.content_margin_right = 8.0
	style.content_margin_top = 5.0
	style.content_margin_bottom = 6.0
	_tree_button.add_theme_stylebox_override("panel", style)
	_tree_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tree_button)
	var row: HBoxContainer = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tree_button.add_child(row)
	row.add_child(_icon_button("OverviewButton", SkillIcons.hud("overview_clipboard"), "O", 34.0))
	(row.get_node("OverviewButton") as Button).pressed.connect(overview_pressed.emit)
	var map_btn: Button = _icon_button(
		"MapButton", ToonTheme.ui_texture("res://assets/icons/map.svg"), "M", 34.0
	)
	map_btn.pressed.connect(map_pressed.emit)
	row.add_child(map_btn)
	_endless_button = _icon_button(
		"EndlessButton", ToonTheme.ui_texture("res://assets/icons/achievement.svg"), "L", 34.0
	)
	_endless_button.visible = false
	_endless_button.pressed.connect(endless_pressed.emit)
	row.add_child(_endless_button)
	var tree_btn: Button = _icon_button("GrowthButton", SkillIcons.named("growth"), "Tab", 46.0)
	tree_btn.pressed.connect(tree_pressed.emit)
	_growth_btn = tree_btn
	row.add_child(tree_btn)
	_count_badge = PanelContainer.new()
	_count_badge.name = "CountBadge"
	var cb: StyleBoxFlat = ToonTheme.box(ToonTheme.COLOR_CORAL, ToonTheme.COLOR_INK, 14, 3)
	cb.content_margin_left = 7.0
	cb.content_margin_right = 7.0
	cb.content_margin_top = 0.0
	cb.content_margin_bottom = 2.0
	_count_badge.add_theme_stylebox_override("panel", cb)
	_count_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tree_count = ToonTheme.label(17, Color.WHITE, false, 700)
	_tree_count.name = "TreeCount"
	_tree_count.add_theme_color_override("font_outline_color", ToonTheme.COLOR_INK)
	_tree_count.add_theme_constant_override("outline_size", 5)
	_count_badge.add_child(_tree_count)
	_count_badge.position = Vector2(30, -6)
	tree_btn.add_child(_count_badge)
	_rec_box = HBoxContainer.new()
	_rec_box.name = "QuickBuy"
	_rec_box.add_theme_constant_override("separation", 5)
	_rec_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_rec_box)
	var q: PanelContainer = ToonTheme.key_cap("Q", 16)
	q.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_rec_box.add_child(q)
	_rec_icon = TextureRect.new()
	_rec_icon.custom_minimum_size = Vector2(38, 38)
	_rec_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rec_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_rec_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rec_box.add_child(_rec_icon)
	_rec_price = ToonTheme.label(16, ToonTheme.COLOR_ACCENT, false, 700)
	_rec_price.name = "QuickBuyPrice"
	_rec_price.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_rec_box.add_child(_rec_price)
	var gear: Button = _icon_button("SettingsButton", SkillIcons.hud("settings"), "Esc", 30.0)
	gear.pressed.connect(settings_pressed.emit)
	row.add_child(gear)
	_tree_button.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_tree_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_tree_button.set_anchors_and_offsets_preset(
		Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, int(MARGIN)
	)


## Flacher Knopf mit Icon und kleiner Tasten-Kappe unten rechts.
func _icon_button(id: String, tex: Texture2D, cap: String, px: float) -> Button:
	var b: Button = Button.new()
	b.name = id
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.icon = tex
	b.expand_icon = true
	b.custom_minimum_size = Vector2(px + 10.0, px + 6.0)
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	for s: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	var k: PanelContainer = ToonTheme.key_cap(cap, 12)
	k.position = Vector2(px - 14.0, px - 10.0)
	b.add_child(k)
	return b


# --- Öffentliche Schnittstelle ------------------------------------------------------------


## Alle Anzeigen aus dem aktuellen Zustand setzen ([param instant] ohne Hochzählen).
func refresh(instant: bool = false) -> void:
	if not GameManager.is_running() or _capital == null:
		return
	var session: GameSession = GameManager.session
	var st: GameSession.Stats = session.stats()
	_capital.show_value(st.capital, instant)
	_rate.show_value(st.trees_per_second, instant)
	_price.show_value(st.price_per_tree, instant)
	var fmt: NumberFormat = GameManager.number_format
	var v: ProgressTrack.View = ProgressTrack.compute(st.felled, st.target, session.defs.landmarks)
	var next_trees: float = -1.0
	if v.next_index >= 0:
		next_trees = session.defs.landmarks[v.next_index].trees
		_stump.landmark_label.text = (
			tr("HUD_NEXT_LANDMARK_SHORT")
			% [tr(v.next_name_key), fmt.compact(ceilf(v.trees_to_next))]
		)
	else:
		_stump.landmark_label.text = tr("HUD_ALL_LANDMARKS")
	_stump.percent_label.text = tr("HUD_FOREST_LEFT") % fmt.percent_remaining(st.felled, st.target)
	_refresh_endless(session, fmt)
	_stump.set_progress(v.log_fraction, next_trees, st.target)
	if instant:
		_tree_left = 0.0
	refresh_carry()
	refresh_body()
	_apply_tree_lock(session.state.progress.tree_unlocked)
	_refresh_tree_button(fmt)


## Körper-Anzeige aus dem Spielstand (nur zu Fuß).
func refresh_body() -> void:
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.player(GameManager.local_player())
	_body.fx.set_look(ConsumeFx.look(me, s.state.sim_tick, BodyFxSetting.strength()))
	if me == null or me.vehicle != "" or not s.defs.progress.enabled:
		_body.show_readout(null)
		return
	_body.show_readout(BodyReadout.of(s.defs, s.state, me, me.run))


func body_hud() -> BodyHud:
	return _body


## Tab-Knopf und Schnellkauf erst, wenn der Skilltree freigeschaltet ist (M5.10 B3); beim
## Freischalten kommt eine kurze Konzern-Meldung.
func _apply_tree_lock(unlocked: bool) -> void:
	_growth_btn.visible = unlocked
	if not unlocked:
		_rec_box.visible = false
	if unlocked and not _tree_seen:
		if _tree_seen_ready:
			flash_hint("HINT_TREE_UNLOCKED")
	_tree_seen = unlocked
	_tree_seen_ready = true


## Endlos-Modus: Der Zähler läuft über das Ziel hinaus (Anzahl und Vielfaches), darunter der
## aktuelle Titel statt der Regenwald-Prozente; der Endlos-Knopf (L) erscheint.
func _refresh_endless(session: GameSession, fmt: NumberFormat) -> void:
	var on: bool = session.state.progress.endless
	_endless_button.visible = on
	if not on:
		return
	var st: GameState = session.state
	var mult: float = snappedf(Endless.multiple(session.defs, st), 0.01)
	_stump.landmark_label.text = tr("ENDLESS_HUD_COUNT") % [fmt.number(st.felled), fmt.number(mult)]
	var title: String = Endless.title_key(session.defs, st)
	_stump.percent_label.text = tr("ENDLESS_HUD_TITLE") % tr(title) if title != "" else ""


func _refresh_tree_button(fmt: NumberFormat) -> void:
	if _tree_left > 0.0:
		return
	_tree_left = TREE_REFRESH_S
	var tree: SkillTree = GameManager.session.tree
	var n: int = tree.affordable_count(fmt)
	_tree_count.text = str(n)
	_count_badge.visible = n > 0
	var rec: String = tree.recommended(fmt)
	_rec_box.visible = rec != "" and _tree_seen
	if rec == "":
		return
	if rec != _last_rec:
		_last_rec = rec
		_rec_icon.texture = SkillIcons.texture(tree.node(rec))
	var s: SkillTree.Status = tree.status(rec, fmt, false)
	_rec_price.text = fmt.money(s.cost)
	_rec_price.add_theme_color_override(
		"font_color",
		ToonTheme.COLOR_ACCENT if s.state == SkillTree.State.AFFORDABLE else ToonTheme.COLOR_MUTED
	)


func _process(delta: float) -> void:
	if _tree_left > 0.0:
		_tree_left -= delta
	_plant_left -= delta
	if _plant_left <= 0.0:
		_plant_left = 1.0
		refresh_plant()


## Kompass: Blickrichtung, Spieler und Ziele (Welt-x/z), Front-Entfernung, Fahrzeug-Icon.
func update_compass(
	heading: float,
	player: Vector2,
	targets: Dictionary[String, Vector2],
	front_distance: float,
	vehicle_icon: String = "vehicle_pickup"
) -> void:
	_compass.vehicle_icon = vehicle_icon
	_compass.update_view(
		heading, HudModel.compass_markers(player, heading, targets, front_distance), _readout
	)


func compass() -> CompassBar:
	return _compass


## Kontext-Hinweis (Tasten-Kappe + Text) aus [HudModel.context_hint].
func set_context(h: HudModel.Hint) -> void:
	_hint.set_hint(h)


## Tasten-Hinweis neben dem Fadenkreuz ([Interaction], Playtest-Runde 2).
func set_interaction(p: Interaction.Prompt) -> void:
	_interact.set_prompt(p)
	_crosshair.interact_active = p != null and p.uses_e()


## Anzeige des Gym-Trainings (Tests, Smoke-Test).
func gym_panel() -> GymPanel:
	return _gym


## Text des Hinweises neben dem Fadenkreuz (Tests, Smoke-Test; leer = keiner).
func interaction_text() -> String:
	return _interact.current_text()


## Blendet den Kontext-Hinweis sofort aus (Gym-Minispiel).
func hide_hint_now() -> void:
	_hint.hide_now()


## Zeigt [param key] kurz als Meldung (z. B. Schlag ins Leere).
func flash_hint(key: String) -> void:
	_hint.flash(key, HudModel.HINT_SECONDS)


## Hebt den Hinweis um [param px] an (steht die Gegenstands-Leiste darunter).
func set_hint_lift(px: float) -> void:
	_hint.lift = px


## Aktueller Hinweis (Meldung als Key, sonst der übersetzte Kontext-Hinweis; Tests).
func hint_key() -> String:
	return _hint.current_text()


## Höhe über Grund und Tempo im Fahrzeug ("" blendet aus), unter dem Kompass.
func set_vehicle_readout(text: String) -> void:
	if text == _readout:
		return
	_readout = text
	_compass.update_view(_compass.heading, _compass.markers, _readout)


func vehicle_readout() -> String:
	return _readout


## Maßstabsangabe aus der Höhe (Plan 3.4): [param m_per_px] Meter je Bildpunkt in der
## Bildmitte, [param tile_m] Kachelgröße (0 = je Bildpunkt). [param shown] = false blendet
## sie aus (in Bodennähe, unter 250 m Augenhöhe).
func show_scale(shown: bool, m_per_px: float = 0.0, tile_m: float = 0.0) -> void:
	_scale_shown = shown
	_scale_mpp = m_per_px
	_scale_tile = tile_m
	if not shown or m_per_px <= 0.0:
		_scale_bar.visible = false
		return
	_scale_bar.visible = true
	_scale_bar.update_scale(m_per_px, tile_m, GameManager.number_format)


func is_scale_shown() -> bool:
	return _scale_bar.visible


## Zielhilfe hervorheben, wenn ein Baum in Reichweite im Fadenkreuz liegt.
func set_target_active(active: bool) -> void:
	_crosshair.target_active = active


## Anteil bis zum Fall des bearbeiteten Baums (Ring am Fadenkreuz, Konzept 3.2b).
func set_chop_progress(p: float) -> void:
	_crosshair.progress = p


## Treffer: Fadenkreuz pulsiert kurz.
func pulse_crosshair() -> void:
	_crosshair.pulse()


## Namen der dauerhaft sichtbaren Elemente (Test „höchstens sechs“).
func permanent_elements() -> PackedStringArray:
	var out: PackedStringArray = []
	for c: Node in get_children():
		var ctl: Control = c as Control
		if (
			ctl != null
			and ctl.visible
			and ctl != _hint
			and ctl != _scale_bar
			and ctl != _body.vignette
			and ctl != _body.fx
		):
			out.append(ctl.name)
	return out


## Liste der freigeschalteten Erfolge (steht im Klemmbrett).
func achievements_text() -> String:
	return ClipboardView.achievements_text()


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	_last_rec = "?"
	_tree_seen_ready = false
	refresh(true)


func _on_clicked(_trees: float) -> void:
	refresh()


func _on_purchased() -> void:
	_tree_left = 0.0
	refresh()
