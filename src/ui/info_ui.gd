class_name InfoUi
extends Control
## Fenster und Leisten, die nicht zum Bau-Modus gehören (Playtest W4 und W6), gekapselt aus der
## Hauptszene: Inventar (I), Werkzeug-Rad (Taste halten, [ToolWheel]), Rezeptbuch (U, auch aus dem
## Q-Menü) und die Gegenstands-Leiste, deren Tasten 1 bis 0 Gegenstände benutzen (z. B. Bier auf
## Platz 3). Im Bau-Modus benutzt [BuildMode] die Tasten selbst. Die Fenster legen die
## Welt still, solange sie offen sind ([method blocks_world]); die Hauptszene fragt das beim
## Schließen. Hängt sich mit [method attach] ein.

## Ein Fenster ging auf oder zu (die Hauptszene rechnet Maus und Welt neu).
signal blocking_changed

## Platz (px) von der Unterkante bis über die Leiste (Rand 14 plus Luft), den der Hinweis braucht.
const HINT_CLEARANCE: float = 24.0

var inventory: InventoryWindow = null
var recipes: RecipeBookWindow = null
var tool_wheel: ToolWheel = null
var bar: ItemBar = null

var _main: Node = null
var _world: GameWorld = null
var _build: BuildUi = null


## Baut die Oberfläche in der Hauptszene [param main] (Welt [param world], Bau-Oberfläche
## [param build_ui]). Gibt sie zurück.
static func attach(main: Node, world: GameWorld, build_ui: BuildUi) -> InfoUi:
	var ui: InfoUi = InfoUi.new()
	main.get_node("UI").add_child(ui)
	ui.setup(main, world, build_ui)
	return ui


func _init() -> void:
	name = "InfoUi"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(main: Node, world: GameWorld, build_ui: BuildUi) -> void:
	_main = main
	_world = world
	_build = build_ui
	theme = ToonTheme.theme()
	bar = ItemBar.new()
	var bottom: MarginContainer = MarginContainer.new()
	bottom.name = "Bottom"
	bottom.set_anchors_preset(Control.PRESET_FULL_RECT)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_theme_constant_override("margin_bottom", 14)
	add_child(bottom)
	var column: VBoxContainer = VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_END
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom.add_child(column)
	bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(bar)
	inventory = InventoryWindow.new()
	recipes = RecipeBookWindow.new()
	if build_ui != null:
		inventory.thumbs = build_ui.thumbs
		recipes.thumbs = build_ui.thumbs
		build_ui.menu.recipes_requested.connect(open_recipes)
	add_child(inventory)
	add_child(recipes)
	tool_wheel = ToolWheel.new()
	tool_wheel.can_open = _tool_wheel_allowed
	tool_wheel.chosen.connect(_on_tool_chosen)
	add_child(tool_wheel)
	for w: Control in [inventory, recipes, tool_wheel]:
		w.connect("opened", _on_window_changed)
		w.connect("closed", _on_window_changed)


## true, solange das Inventar, das Rezeptbuch oder das Werkzeug-Rad die Welt stilllegt.
func blocks_world() -> bool:
	return (
		(inventory != null and inventory.is_open)
		or (recipes != null and recipes.is_open)
		or (tool_wheel != null and tool_wheel.is_open())
	)


func _process(_delta: float) -> void:
	if bar == null:
		return
	var want: bool = (
		GameManager.is_running()
		and not (_build != null and _build.active())
		and not blocks_world()
		and bar.refresh(GameManager.session.defs, GameManager.session.state, _player())
	)
	if bar.visible != want:
		bar.visible = want
	# Die Pille „B Bau-Modus …“ steht über der Gegenstands-Leiste, nicht dahinter.
	var hud: Node = _main.get("hud") as Node if _main != null else null
	if hud != null and hud.has_method("set_hint_lift"):
		var lift: float = 0.0
		if bar.visible:
			lift = maxf(bar.size.y + HINT_CLEARANCE - KeyHint.BASE_LIFT, 0.0)
		hud.call("set_hint_lift", lift)


func _player() -> PlayerState:
	var st: GameState = GameManager.session.state
	return st.player(st.host_player)


## I und U öffnen die Fenster, die Zahlen 1 bis 0 benutzen einen Gegenstand der Leiste.
func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or key.ctrl_pressed or key.alt_pressed:
		return
	if not GameManager.is_running() or GameManager.session.is_finished():
		return
	var code: Key = key.keycode if key.keycode != KEY_NONE else key.physical_keycode
	if code == KEY_I and open_inventory():
		get_viewport().set_input_as_handled()
	elif code == KEY_U and open_recipes(_machine_in_focus()):
		get_viewport().set_input_as_handled()
	elif BuildKeys.slot_of(code) >= 0 and _world.input_enabled and not _build_active():
		if use_slot(BuildKeys.slot_of(code)):
			get_viewport().set_input_as_handled()


## Maschine im Bau-Modus: das Teil im Fadenkreuz, sonst das gewählte Bauteil (leer, wenn keins).
func _machine_in_focus() -> String:
	if not _build_active() or _build.build.tool.session == null:
		return ""
	var tool: BuildTool = _build.build.tool
	var types: Array[String] = []
	var part: FactoryMap.Part = (
		tool.works().map.part(_build.build.hover_id) if _build.build.hover_id >= 0 else null
	)
	if part != null:
		types.append(part.type)
	types.append(tool.current_type())
	for t: String in types:
		var def: DefsFactory3.PartDef = _world_defs().factory3.part(t) if t != "" else null
		if def != null and def.is_machine():
			return t
	return ""


func _world_defs() -> Defs:
	return GameManager.session.defs


func _build_active() -> bool:
	return _build != null and _build.active()


## Die Welt nimmt Eingaben an und kein anderes Fenster ist offen.
func _free_to_open() -> bool:
	return _world.input_enabled and not blocks_world()


func open_inventory() -> bool:
	if inventory.is_open or recipes.is_open or not _free_to_open():
		return false
	return inventory.open()


## Rezeptbuch öffnen; geht auch bei offenem Q-Menü (das Buch liegt darüber).
func open_recipes(machine: String = "") -> bool:
	if recipes.is_open or inventory.is_open:
		return false
	if not _free_to_open() and not (_build != null and _build.menu.is_open):
		return false
	return recipes.open(machine)


## Das Werkzeug-Rad geht nur zu Fuß in der Welt: nicht in der Basis, nicht im Bau-Modus, nicht im
## Fahrzeug, nicht über einem anderen Fenster.
func _tool_wheel_allowed() -> bool:
	if not GameManager.is_running() or GameManager.session.is_finished() or _build_active():
		return false
	if (
		_main != null
		and _main.has_method("_fleet_ui_allowed")
		and not _main.call("_fleet_ui_allowed")
	):
		return false
	var st: GameState = GameManager.session.state
	return _free_to_open() and st.player(GameManager.local_player()).vehicle == ""


func _on_tool_chosen(id: String) -> void:
	GameManager.submit(GameCommand.tool_equip(id))


## Taste auf Platz [param slot] (0 bis 9) der Leiste: den Gegenstand dort einnehmen. false, wenn
## dort kein Gegenstand liegt.
func use_slot(slot: int) -> bool:
	var layout: PackedStringArray = HotbarSlots.layout(_player())
	var id: String = HotbarSlots.item_id(layout[slot]) if slot < layout.size() else ""
	if id == "":
		return false
	var r: CommandResult = GameManager.submit(GameCommand.consume(id))
	if not r.ok:
		var hud: Node = _main.get("hud") as Node
		if hud != null and hud.has_method("flash_hint"):
			hud.call("flash_hint", "MERCHANT_USE_FAIL")
	return true


func _on_window_changed() -> void:
	blocking_changed.emit()
	# Maus und Welt folgen `world.input_enabled`; die Hauptszene rechnet es neu.
	if _main != null and _main.has_method("_on_dialog_closed"):
		_main.call("_on_dialog_closed")
	if blocks_world():
		_world.input_enabled = false
