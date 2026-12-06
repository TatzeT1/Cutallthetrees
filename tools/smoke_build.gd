extends Node
## Smoke-Test des Bau-Modus in der Basis (M5.9 Paket UI, Umzug in die Basis mit B8): startet die
## Hauptszene headless in der Basis ([SceneHost]) und bedient sie mit echten Eingabe-Ereignissen;
## gebaut wird in Halle A, am Ende läuft ein Band durch die Tür nach Halle B. B schaltet den
## Bau-Modus ein, 2 wählt den Platz „Schacht“ der Schnellleiste, ein Linksklick setzt einen
## zweiten Schacht (gratis) und das
## Sägewerk (Taste 3, per Ghost), Q öffnet das Bau-Menü (die Welt ruht, Q schließt), der
## Mittelklick ist die Pipette, ein Band geht mit Klick → Klick, Strg+Z macht es rückgängig, E am
## Teil öffnet die Werks-Karte (die Welt ruht, Esc schließt), Rechtsklick wechselt in den Abriss
## und reißt ab, B beendet den Bau-Modus. Das Fadenkreuz-Ziel wird über
## [member BuildMode.forced_aim] gesetzt
## (ohne Fenster gibt es keinen Blick auf den Boden). Ausgabezeilen "SMOKE BAU: ...", Fehler
## "SMOKE FEHLER Bau: ...", Exit-Code 1 bei einem Fehler.
##
## Aufruf: godot --headless --audio-driver Dummy res://tools/smoke_build.tscn

const MAIN_SCENE: String = "res://scenes/main.tscn"
## Felder in Halle A (frei von festen Teilen): Schacht, Sägewerk darunter, Band rechts davon.
const CX: int = 6
const CZ: int = 3
## Tür zwischen Halle A und B (Felder 24, 7 und 24, 8).
const DOOR_ROW: int = 7

var _fails: int = 0
var _main: Node = null
var _world: GameWorld = null
var _host: SceneHost = null
var _base: BaseWorld = null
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
	# Maschinenhalle A ist seit den Startraeumen gesperrt; der Test baut dort.
	var unlock: CommandResult = GameManager.submit(GameCommand.room_unlock("hall_a"))
	_check(unlock.ok, "Halle A freischalten: %s" % unlock.reason)
	var packed: PackedScene = load(MAIN_SCENE) as PackedScene
	_main = packed.instantiate()
	_main.set("start_in_base", true)
	add_child(_main)
	await _frames(8)
	_world = _main.find_child("World", true, false) as GameWorld
	_host = _main.get("scene_host") as SceneHost
	_base = _host.base
	_build = _main.get_node_or_null("BuildMode") as BuildMode
	_ui = _main.find_child("BuildUi", true, false) as BuildUi
	if not _check(_build != null and _ui != null, "Bau-Modus und Oberfläche in der Hauptszene"):
		return
	if not _check(_base != null and _build.space != null, "Bau-Modus hängt an der Basis"):
		return
	_build.require_captured_mouse = false
	_base.rig.place(Vector3(10.0, 0.0, -8.0), -PI / 2.0, -0.3)
	await _frames()
	await _step_toggle()
	await _step_place()
	await _step_belt()
	await _step_card()
	await _step_demolish()
	await _step_foundation()
	await _step_door()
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
	await _key(KEY_2)
	_check(
		_build.tool.bar_slot == 1 and _build.tool.current_type() == "chute",
		(
			"Taste 2: Platz Schacht (Platz %d, Typ %s, Belegung %s)"
			% [_build.tool.bar_slot, _build.tool.current_type(), ",".join(_build.tool.slots)]
		)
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
	_check(_works().map.count_type("chute") == 2, "Linksklick setzt einen zweiten Schacht")
	_check(is_equal_approx(GameManager.session.state.capital, money), "Schacht kostet nichts")
	await _key(KEY_3)
	_check(_build.tool.current_type() == "sawmill", "Taste 3: Sägewerk")
	await _aim(CX, CZ + 2)
	var pv: BuildPreview.Result = _build.tool.preview
	_check(pv.ok and not pv.links.is_empty(), "Sägewerk rastet am Schacht ein")
	await _click()
	var saw: FactoryMap.Part = _works().map.part_at(CX, CZ + 2)
	_check(saw != null and saw.type == "sawmill", "Sägewerk per Ghost gesetzt")
	# Das gebaute Teil muss in der Basis gezeichnet werden (Werksansicht an, Instanzen vorhanden).
	await _frames(4)
	var view: FactoryWorld = _base.works_view.view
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
	print("SMOKE BAU: Schacht und Sägewerk per Ghost gesetzt, Menü, Pipette")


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
	var slab: Vector2i = Vector2i(CX + 8, CZ + 3)
	for dz: int in [0, 2]:
		for dx: int in [0, 2]:
			var res: CommandResult = GameManager.submit(
				GameCommand.f3_place("foundation", slab.x + dx, slab.y + dz, 0, "", 1, 1)
			)
			_check(res.ok, "Platte setzen (%d, %d): %s" % [slab.x + dx, slab.y + dz, res.reason])
	var mid: Vector2 = FactoryWorks.cell_world(slab.x + 1, slab.y + 1)
	_base.rig.place(Vector3(mid.x - 7.0, 0.0, mid.y), -PI / 2.0, -0.17)
	_build.forced_aim = null
	await _key(KEY_8)
	await _frames(6)
	_check(_build.tool.current_type() == "sawmill", "Sägewerk gewählt")
	_check(_build.tool.lvl == 1, "Ebene folgt dem Fundament (lvl %d)" % _build.tool.lvl)
	_check(_build.tool.has_aim, "Zielfeld auf der Platte")
	_check(_build.tool.preview.ok, "Ghost auf der Platte gültig: %s" % _build.tool.preview.reason)
	_check(_build.tool.lvl_auto, "Auto-Ebene ist an")
	print("SMOKE BAU: Zielstrahl auf Fundament, Ebene automatisch (Ebene %d)" % _build.tool.lvl)


## Halle B freischalten: die Tür fährt auf, ein gerades Band geht durch die Türfelder.
func _step_door() -> void:
	_build.forced_aim = null
	var st: GameState = GameManager.session.state
	st.capital = 1.0e6
	_check(
		not _base.rooms_view.door_state("door_a_b")["open"] as bool, "Tür zu vor dem Freischalten"
	)
	await _aim(24, DOOR_ROW)
	_check(not _build.tool.preview.ok, "Ohne Halle B ist die Tür kein Bauland")
	var res: CommandResult = GameManager.submit(GameCommand.room_unlock("hall_b"))
	_check(res.ok, "Halle B freischalten: %s" % res.reason)
	await _frames(6)
	_check(
		_base.rooms_view.door_state("door_a_b")["open"] as bool, "Tür offen nach dem Freischalten"
	)
	await _key(KEY_1)
	_build.tool.auto_level(0)
	var before: int = _works().map.count()
	await _aim(20, DOOR_ROW)
	await _click()
	await _aim(28, DOOR_ROW)
	var pv: BuildPreview.Result = _build.tool.preview
	_check(pv.ok, "Band durch die Tür nach Halle B gültig: %s" % pv.reason)
	await _click()
	var n: int = _works().map.count() - before
	_check(n >= 9, "Band liegt durch die Tür (%d Teile)" % n)
	_check(_works().map.part_at(24, DOOR_ROW) != null, "Band auf dem Türfeld")
	print("SMOKE BAU: Band durch die Tür von Halle A nach Halle B (%d Teile)" % n)


func _step_exit() -> void:
	await _key(KEY_B)
	_check(not _build.active, "B beendet den Bau-Modus")
	_check(not _ui.visible, "Oberfläche weg")
	_check(not _build.ghost.visible, "Ghost weg")
	_check(_world.parked, "Welt ruht während des Bauens")
