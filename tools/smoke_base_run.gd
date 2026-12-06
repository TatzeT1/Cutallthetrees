extends Node
## Schnellläufer für den Schritt [SmokeBase] allein (ohne den langen Smoke-Test):
##   godot --headless --audio-driver Dummy res://tools/smoke_base_run.tscn
## Startet ein neues Spiel ohne Speichern in der Spielszene und prüft Basis, Warp und Heimkehr.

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
	await SmokeBase.new(self).run()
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
