extends SceneTree
## Gibt Anzahl und Hash der Dschungel-Deko (Seed 20261128) aus – zum Prüfen, dass die Welt
## je Programmstart gleich ist (R4-01). Aufruf (mehrmals, getrennte Prozesse, Ausgabe vergleichen):
##   godot --headless --audio-driver Dummy -s res://tools/props_hash.gd
## oder `tools/props_hash.sh [Anzahl]` (startet N Prozesse und vergleicht).


func _init() -> void:
	var t: Terrain = Terrain.shared(20261128)
	var jp: JungleProps = JungleProps.of(t)
	var h: int = 17
	for p: JungleProps.Prop in jp.props:
		h = hash([h, p.model, snappedf(p.x, 0.01), snappedf(p.z, 0.01), snappedf(p.yaw, 0.001)])
	var bio: PackedStringArray = []
	for k: String in JungleProps.BIOMES:
		bio.append("%s=%d" % [k, JungleProps.BIOMES[k].size()])
	print("PROPS ", jp.props.size(), " HASH ", h, " BIOMES ", ",".join(bio))
	quit()
