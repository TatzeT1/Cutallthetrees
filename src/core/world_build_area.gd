class_name WorldBuildArea
extends BuildArea
## Übergangs-Bauland (Paket B4): Gelände der Welt wie bisher ([FactoryLand]), keine Decke, keine
## Türen. Gilt, solange das Werk noch in der Welt steht und in Test-Daten ohne Abschnitt `base`;
## Paket B8 löscht die Klasse mit der Werk-Ansicht in der Welt.

var _s: GameSession
var _works: FactoryWorks
var _terrain: Terrain


func _init(s: GameSession, works: FactoryWorks) -> void:
	_s = s
	_works = works
	_terrain = Terrain.shared(s.state.world_seed)


func is_clear(cx: int, cz: int) -> bool:
	return FactoryLand.is_clear(_s, _terrain, cx, cz)


func height_cm(cx: int, cz: int) -> int:
	return FactoryLand.height_cm(_terrain, _works, cx, cz)
