extends Node
## Smoke-Test des Bau-Modus (M5.9 Paket UI, `docs/HOLZWIRTSCHAFT.md` 7): startet die Hauptszene
## headless und bedient sie mit echten Eingabe-Ereignissen: B schaltet den Bau-Modus ein, 2 wählt
## den Platz „Annahme“ der Schnellleiste, ein Linksklick setzt die Annahme (gratis) und das
## Sägewerk (Taste 3, per Ghost), Q öffnet das Bau-Menü (die Welt ruht, Q schließt), der
## Mittelklick ist die Pipette, ein Band geht mit Klick → Klick, Strg+Z macht es rückgängig, E am
## Teil öffnet die Werks-Karte (die Welt ruht, Esc schließt), Rechtsklick wechselt in den Abriss
## und reißt ab, B beendet den Bau-Modus. Das Fadenkreuz-Ziel wird über
## [member BuildMode.forced_aim] gesetzt
## (ohne Fenster gibt es keinen Blick auf das Gelände). Ausgabezeilen "SMOKE BAU: ...", Fehler
## "SMOKE FEHLER Bau: ...", Exit-Code 1 bei einem Fehler.
##
## Aufruf: godot --headless --audio-driver Dummy res://tools/smoke_build.tscn

const MAIN_SCENE: String = "res://scenes/main.tscn"
## Felder im Betriebsgelände (immer Bauland).
const CX: int = 60
const CZ: int = -38

var _fails: int = 0
var _main: Node = null
var _world: GameWorld = null
var _build: BuildMode = null
var _ui: BuildUi = null


func _ready() -> void:
	AudioManager.enabled = false
	await _run()
	print("SMOKE BAU: %s, %d Fehler" % ["bestanden" if _fails == 0 else "FEHLGESCHLAGEN", _fails])
	AudioManager.quit_tree(0 if _fails == 0 else 1)


func _fail(text: String) -> void:
	_fails += 1
	print("SMOKE FEHLER Bau: %s" % text)


func _check(cond: bool, what: String) -> bool:
	if not cond:
		_fail(what)
	return cond


func _frames(n: int = 3) -> void:
	for _i: int in n:
		await get_tree().process_frame


func _run() -> void:
	GameManager.start_new(false)
	var st: GameState = GameManager.session.state
	st.capital = 5.0e4
	st.refinement_level = 1
	st.upgrades["blueprints"] = true
	GameManager.start_with_state(st, false)
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	await _frames(8)
	_world = _main.find_child("World", true, false) as GameWorld
	_build = _world.get_node_or_null("BuildMode") as BuildMode
	_ui = _main.find_child("BuildUi", true, false) as BuildUi
	if not _check(_build != null and _ui != null, "Bau-Modus und Oberfläche in der Hauptszene"):
		return
	_build.require_captured_mouse = false
	_world.teleport(110.0, 75.0, -PI / 2.0)
	_world.rig.set_look(-PI / 2.0, -0.3)
	_world.renderer.flush()
	await _frames()
	await _step_toggle()
	await _step_place()
	await _step_belt()
	await _step_card()
	await _step_demolish()
	await _step_foundation()
	await _step_exit()


func _works() -> FactoryWorks:
	return FactoryWorks.ensure(GameManager.defs, GameManager.session.state)


func _key(code: Key, ctrl: bool = false, shift: bool = false) -> void:
	for pressed: bool in [true, false]:
		var ev: InputEventKey = InputEventKey.new()
		ev.physical_keycode = code
		ev.keycode = code
		ev.ctrl_pressed = ctrl
		ev.shift_pressed = shift
		ev.pressed = pressed
		get_viewport().push_input(ev)
	await _frames(2)


func _mouse(button: MouseButton, pressed: bool) -> void:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = get_viewport().get_visible_rect().size * 0.5
	get_viewport().push_input(ev)
	await _frames(2)


func _aim(cx: int, cz: int) -> void:
	_build.forced_aim = Vector2i(cx, cz)
	await _frames(3)


func _step_toggle() -> void:
	_check(not _build.active, "Bau-Modus startet aus")
	await _key(KEY_B)
	_check(_build.active, "B schaltet den Bau-Modus ein")
	_check(_ui.visible and _ui.hotbar.is_visible_in_tree(), "Hotbar sichtbar")
	_check(_ui.panel.is_visible_in_tree(), "Bau-HUD sichtbar")
	_check(_build.rings != null and _build.rings.is_inside_tree(), "Versorgungskreise bereit")
	_check(_world.rig.tool_covered, "Werkzeug weggesteckt")
	await _key(KEY_2)
	_check(
		_build.tool.bar_slot == 1 and _build.tool.current_type() == "intake",
		"Taste 2: Platz Annahme"
	)
	await _key(KEY_0)
	_check(
		_build.tool.bar_slot == 9 and _build.tool.current_type() == "stairs", "Taste 0: Platz 10"
	)
	await _key(KEY_2)
	await _aim(CX, CZ)
	_check(_build.ghost.visible and _build.ghost.boxes_shown >= 1, "Ghost sichtbar")
	_check(_build.tool.preview.ok, "Ghost gültig: %s" % _build.tool.preview.reason)
	print(
		"SMOKE BAU: Bau-Modus mit B, Hotbar, Ghost sichtbar (%d Quader)" % _build.ghost.boxes_shown
	)


func _click() -> void:
	await _mouse(MOUSE_BUTTON_LEFT, true)
	await _mouse(MOUSE_BUTTON_LEFT, false)


func _step_place() -> void:
	_check(_main.call("wants_captured_mouse") as bool, "Maus gefangen im Bau-Modus")
	var money: float = GameManager.session.state.capital
	await _click()
	_check(_works().map.count_type("intake") == 1, "Linksklick setzt die Annahme")
	_check(is_equal_approx(GameManager.session.state.capital, money), "erste Annahme gratis")
	await _key(KEY_3)
	_check(_build.tool.current_type() == "sawmill", "Taste 3: Sägewerk")
	await _aim(CX, CZ + 2)
	var pv: BuildPreview.Result = _build.tool.preview
	_check(pv.ok and not pv.links.is_empty(), "Sägewerk rastet an der Annahme ein")
	await _click()
	var saw: FactoryMap.Part = _works().map.part_at(CX, CZ + 2)
	_check(saw != null and saw.type == "sawmill", "Sägewerk per Ghost gesetzt")
	# Das gebaute Teil muss in der Welt gezeichnet werden (Werksansicht an, Instanzen vorhanden).
	await _frames(4)
	var view: FactoryWorld = _world.works_link.view
	var shown: int = view.stats()["instances"] as int
	_check(view.visible and view.map != null, "Werksansicht in der Partie sichtbar")
	_check(shown >= 2, "Gebaute Teile werden gezeichnet (%d Instanzen)" % shown)
	_check(GameManager.session.state.capital < money, "Sägewerk kostet Geld")
	_check(_ui.flash_text != "", "Meldung nach dem Setzen: %s" % _ui.flash_text)
	# Q öffnet im Bau-Modus das Menü (kein Schnellkauf), der Mittelklick ist die Pipette.
	var bought_before: int = GameManager.session.state.upgrades.size()
	await _key(KEY_Q)
	_check(_ui.menu.is_open, "Q öffnet das Bau-Menü")
	_check(_ui.blocks_world() and not _world.input_enabled, "Menü legt die Welt still")
	_check(_ui.menu.cards.size() > 0, "Menü zeigt Karten")
	_ui.menu.hover_type = "sawmill"
	_ui.menu.mouse_over_card = true
	await _key(KEY_8)
	_check(_build.tool.slots[7] == "sawmill", "Zahl über einer Karte belegt den Platz")
	await _key(KEY_Q)
	_check(not _ui.menu.is_open, "Q schließt das Menü")
	_check(_world.input_enabled, "Welt läuft wieder")
	_check(GameManager.session.state.upgrades.size() == bought_before, "Q kauft nichts")
	await _key(KEY_1)
	_check(_build.tool.current_type() == "belt", "Taste 1: Band")
	await _aim(CX, CZ + 2)
	await _mouse(MOUSE_BUTTON_MIDDLE, true)
	_check(_build.tool.current_type() == "sawmill", "Mittelklick: Pipette")
	print("SMOKE BAU: Annahme und Sägewerk per Ghost gesetzt, Menü, Pipette")


func _step_belt() -> void:
	await _key(KEY_1)
	_check(_build.tool.bar_slot == 0 and _build.tool.current_type() == "belt", "Taste 1: Band")
	var before: int = _works().map.count()
	await _aim(CX + 6, CZ)
	_check(_build.tool.preview.kind == BuildPreview.KIND_BELT_START, "Schild: Klick, Band ab hier")
	await _click()
	_check(_build.tool.belt_armed, "erster Klick setzt den Anfang (ohne Halten)")
	await _aim(CX + 10, CZ + 3)
	_check(_build.tool.preview.kind == BuildPreview.KIND_BELT, "Vorschau: Band")
	var n: int = _build.tool.preview.parts.size()
	_check(_build.tool.preview.ok and n == 8, "L-Pfad mit 8 Teilen (%d)" % n)
	await _click()
	_check(_works().map.count() == before + n, "zweiter Klick setzt das Band")
	await _key(KEY_Z, true)
	_check(_works().map.count() == before, "Strg+Z nimmt das Band zurück")
	print("SMOKE BAU: Band mit Klick → Klick gesetzt (%d Teile) und mit Strg+Z zurückgenommen" % n)


func _step_card() -> void:
	await _aim(CX, CZ + 2)
	_check(_build.hover_id > 0, "Sägewerk im Fadenkreuz")
	await _key(KEY_E)
	_check(_ui.card.is_open, "E öffnet die Werks-Karte")
	_check(not _world.input_enabled, "Karte legt die Welt still")
	_check(_ui.card.model != null and _ui.card.model.type == "sawmill", "Karte zeigt das Sägewerk")
	await _key(KEY_ESCAPE)
	_check(not _ui.card.is_open, "Esc schließt die Karte")
	_check(_world.input_enabled, "Welt läuft wieder")
	print("SMOKE BAU: Werks-Karte geöffnet und geschlossen")


func _step_demolish() -> void:
	var before: int = _works().map.count_type("sawmill")
	await _mouse(MOUSE_BUTTON_RIGHT, true)
	_check(_build.tool.mode == BuildTool.Mode.DEMOLISH, "Rechtsklick: Abriss-Modus")
	await _aim(CX, CZ + 2)
	await _click()
	_check(_works().map.count_type("sawmill") == before - 1, "Klick reißt das Sägewerk ab")
	await _key(KEY_Z, true)
	_check(_works().map.count_type("sawmill") == before, "Strg+Z stellt es wieder her")
	await _key(KEY_X)
	_check(_build.tool.mode == BuildTool.Mode.PLACE, "X schaltet zurück")
	print("SMOKE BAU: Abriss und Undo")


## Der Zielstrahl trifft die Oberkante einer Platte: die Ebene folgt ihr ohne Umschalt+Rad, das
## Sägewerk-Ghost steht gültig auf der Platte (Playtest 2026-12-02, Befund 5).
func _step_foundation() -> void:
	GameManager.session.state.upgrades["foundations"] = true
	GameManager.session.state.capital = 5.0e4
	var slab: Vector2i = Vector2i(CX + 16, CZ + 10)
	for dz: int in [0, 2]:
		for dx: int in [0, 2]:
			var res: CommandResult = GameManager.submit(
				GameCommand.f3_place("foundation", slab.x + dx, slab.y + dz, 0, "", 1, 1)
			)
			_check(res.ok, "Platte setzen: %s" % res.reason)
	var mid: Vector2 = FactoryWorks.cell_world(slab.x + 1, slab.y + 1)
	_world.teleport(mid.x - 7.0, mid.y, -PI / 2.0)
	_world.rig.set_height(1.7)
	_world.rig.set_look(-PI / 2.0, -0.17)
	_world.renderer.flush()
	_build.forced_aim = null
	await _key(KEY_8)
	await _frames(6)
	_check(_build.tool.current_type() == "sawmill", "Sägewerk gewählt")
	_check(_build.tool.lvl == 1, "Ebene folgt dem Fundament (lvl %d)" % _build.tool.lvl)
	_check(_build.tool.has_aim, "Zielfeld auf der Platte")
	_check(_build.tool.preview.ok, "Ghost auf der Platte gültig: %s" % _build.tool.preview.reason)
	_check(_build.tool.lvl_auto, "Auto-Ebene ist an")
	print("SMOKE BAU: Zielstrahl auf Fundament, Ebene automatisch (Ebene %d)" % _build.tool.lvl)


func _step_exit() -> void:
	await _key(KEY_B)
	_check(not _build.active, "B beendet den Bau-Modus")
	_check(not _ui.visible, "Oberfläche weg")
	_check(not _build.ghost.visible, "Ghost weg")
