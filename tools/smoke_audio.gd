class_name SmokeAudio
extends RefCounted
## Smoke-Test-Schritt „Ton-Zusammenfassung“, ausgelagert aus tools/smoke_test.gd (gdlint:
## höchstens 1.000 Zeilen je Datei): Jede Cue, die der Durchlauf auslösen muss, wurde gespielt.

var smoke: Node


func _init(p_smoke: Node) -> void:
	smoke = p_smoke


func summary() -> void:
	var ids: PackedStringArray = [
		AudioCues.AXE_HIT,
		AudioCues.TREE_FALL,
		AudioCues.BUY,
		AudioCues.RESOLVED,
		AudioCues.SUCCESS,
		AudioCues.REPORT,
		AudioCues.RESISTANCE,
		AudioCues.FINALE_START,
		AudioCues.FINALE_SHUTDOWN,
		AudioCues.UI_CLICK,
	]
	var parts: PackedStringArray = []
	for id: String in ids:
		var n: int = AudioManager.played_count(id)
		smoke.call("_check", n > 0, "Ton gespielt: %s" % id)
		parts.append("%s %d" % [id, n])
	smoke.call("_ok", "Ton: " + ", ".join(parts))
