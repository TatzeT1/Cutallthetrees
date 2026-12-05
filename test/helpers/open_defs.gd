extends RefCounted
## Spieldaten mit offenem Bauland für Tests der Bau-Logik (Paket B8): wie `data/balance.json`,
## aber ohne Raumzwang (`base.enforce_rooms` aus) und damit ohne festen Schacht. Die Tests der
## Bauprüfung setzen Teile an beliebigen Feldern; Räume und Schacht prüfen `test_base_rooms.gd` und
## `test_base_fixed.gd` mit den echten Daten.
## Nutzung: const OpenDefs := preload("res://test/helpers/open_defs.gd")


## Spieldaten aus `data/balance.json` mit offenem Bauland.
static func load_open() -> Defs:
	var d: Defs = Defs.load_file()
	d.base.enforce_rooms = false
	return d
