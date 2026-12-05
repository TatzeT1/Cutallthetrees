extends Node
## Schnellläufer für den Schritt [SmokeHand] (Hand-Station kaufen, arbeiten, umrüsten):
##   godot --headless --audio-driver Dummy res://tools/smoke_hand_run.tscn
## Startet ein neues Spiel ohne Speichern in der Spielszene, schaltet den Szenen-Host ein (Basis)
## und prüft die Hand-Interaktionen von B10.

var _main: Node = null
var _world: GameWorld = null
var _fails: int = 0


func _ready() -> void:
	AudioManager.enabled = false
	GameManager.start_new(false)
	var packed: PackedScene = load("res://scenes/main.tscn") as PackedScene
	_main = packed.instantiate()
	add_child(_main)
	_world = _main.get_node("World") as GameWorld
	for _i: int in 5:
		await get_tree().process_frame
	var host: SceneHost = _main.get("scene_host") as SceneHost
	host.enable()
	for _i: int in 5:
		await get_tree().process_frame
	if _check(host.in_base() and host.base != null, "Basis aktiv"):
		await SmokeHand.new(self, host.base).run()
	print(
		"SMOKE ERGEBNIS: %s, %d Fehler" % ["bestanden" if _fails == 0 else "FEHLGESCHLAGEN", _fails]
	)
	AudioManager.quit_tree(0 if _fails == 0 else 1)


func _check(cond: bool, what: String) -> bool:
	if not cond:
		_fails += 1
		print("SMOKE FEHLER: %s" % what)
	return cond


func _ok(text: String) -> void:
	print("SMOKE: %s" % text)
