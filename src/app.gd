class_name App
extends Node
## Wurzel-Szene des Spiels (M5.6b, `scenes/app.tscn`): zeigt beim Start das Hauptmenü
## ([TitleScreen]) und wechselt von dort in die Spielszene (`scenes/main.tscn`) und zurück.
##
## Szenenwechsel ohne Leaks: Die alte Szene wird zuerst angehalten (keine Verarbeitung mehr),
## dann aus dem Baum genommen (ihre `_exit_tree` melden Ton und 3D-Abschaltung ab) und
## freigegeben; erst danach endet die Partie im GameManager ([method GameManager.leave_to_menu]).
## Signalverbindungen der Spielszene zu den Autoloads lösen sich mit ihren Nodes.
##
## Startargument `-- --benchmark`: direkt in die Spielszene (Ego-Benchmark wie bisher).

## Der angezeigte Bildschirm hat gewechselt ("title" bzw. "game").
signal screen_changed(screen: String)

const GAME_SCENE: PackedScene = preload("res://scenes/main.tscn")
const SCREEN_TITLE: String = "title"
const SCREEN_GAME: String = "game"

## Hauptmenü bzw. Spielszene (genau eines ist gesetzt, solange kein Wechsel läuft).
var title: TitleScreen = null
var game: Node = null
## true: Die Spielszene beginnt am Ort des Spielers im Kern (Basis oder Welt, B7). Werkzeuge
## (Smoke-Test) schalten es vor dem Start aus und bleiben in der Welt.
var start_in_base: bool = true
var _busy: bool = false


func _ready() -> void:
	if EgoBenchmark.requested(OS.get_cmdline_user_args()):
		_show_game()
	else:
		show_title()


## Aktueller Bildschirm ("title", "game" oder "" während eines Wechsels).
func screen() -> String:
	if title != null:
		return SCREEN_TITLE
	if game != null:
		return SCREEN_GAME
	return ""


## true, solange ein Wechsel läuft.
func is_busy() -> bool:
	return _busy


## Zeigt das Hauptmenü (eine laufende Spielszene wird vorher sauber beendet).
func show_title() -> void:
	_drop(game)
	game = null
	if title != null:
		return
	title = TitleScreen.new()
	title.start_requested.connect(start_game)
	title.quit_requested.connect(quit_game)
	add_child(title)
	screen_changed.emit(SCREEN_TITLE)


## Partie auf Platz [param slot] laden bzw. neu beginnen und in die Spielszene wechseln.
func start_game(slot: int, fresh: bool) -> void:
	if _busy:
		return
	_busy = true
	if title != null:
		title.show_loading()
	# Zwei Bilder Zeit, damit „Akten werden angelegt …“ zu sehen ist (der Aufbau der Welt hält
	# das Bild kurz an).
	await get_tree().process_frame
	await get_tree().process_frame
	if not GameManager.start_player_slot(slot, fresh):
		push_warning("App: Spielstand-Platz %d nicht startbar" % slot)
		_busy = false
		if title != null:
			title.reload_slots()
			title.hide_loading()
		return
	_show_game()
	_busy = false


## Aus der Spielszene zurück ins Hauptmenü: Szene anhalten und freigeben, Partie sichern und
## beenden, Menü zeigen (aufgerufen über das Esc-Menü, verzögert ans Bildende).
func return_to_title() -> void:
	if game == null or _busy:
		return
	_busy = true
	var old: Node = game
	game = null
	old.process_mode = Node.PROCESS_MODE_DISABLED
	if old.has_method("sync_before_save"):
		old.call("sync_before_save")
	_drop(old)
	GameManager.leave_to_menu()
	show_title()
	_busy = false


## Beenden (Hauptmenü bzw. Esc-Menü): sichern, Telemetrie-Ende, Ton anhalten, Programm beenden.
func quit_game() -> void:
	if game != null and game.has_method("sync_before_save"):
		game.call("sync_before_save")
	GameManager.shutdown("quit")
	AudioManager.quit_tree(0)


func _show_game() -> void:
	_drop(title)
	title = null
	game = GAME_SCENE.instantiate()
	game.set("start_in_base", start_in_base)
	game.connect("main_menu_requested", _on_main_menu_requested)
	game.connect("quit_requested", quit_game)
	add_child(game)
	screen_changed.emit(SCREEN_GAME)


func _on_main_menu_requested() -> void:
	return_to_title.call_deferred()


## Nimmt [param node] sofort aus dem Baum und gibt es am Bildende frei.
func _drop(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if node.get_parent() == self:
		remove_child(node)
	node.queue_free()
