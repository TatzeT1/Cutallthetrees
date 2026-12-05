extends GutHookScript
## Vor allen GUT-Tests (M5.13): Die Tests rechnen mit dem Formel-Gelände. Die Blender-Karte (64 MB
## Höhenraster, mehrere Sekunden Ladezeit) prüfen test_terrain_map.gd und, mit CTT_TERRAIN_MAP=1,
## ein ganzer Lauf (z. B. CTT_TERRAIN_MAP=1 vor dem Aufruf einer Testdatei).


func run() -> void:
	if OS.get_environment("CTT_TERRAIN_MAP") != "1":
		Terrain.use_map = false
	# Die Hauptszene liest die Einstellungen: Tests dürfen nicht von denen des Rechners abhängen.
	AudioManager.settings_path = "user://test_settings.cfg"
	DirAccess.remove_absolute(AudioManager.settings_path)
