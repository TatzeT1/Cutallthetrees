extends GutTest
## Playtest B4: „Kein freier Anschluss“ an einer Maschine mit freiem Ausgang. Jedes Teil mit
## Ausgang lässt sich in jeder Drehung, an jeder Stelle (auch negative Felder) und auf jeder
## Ebene als Bandanfang wählen; Teile ohne Ausgang geben einen eigenen Grund.

const SPOTS: Array[Vector2i] = [
	Vector2i(-10, 13), Vector2i(-11, -7), Vector2i(21, 4), Vector2i(0, 0)
]

var defs: Defs
var fd: DefsFactory3.Factory3Def


func before_all() -> void:
	defs = Defs.load_file()
	fd = defs.factory3


func _outputs(p: FactoryMap.Part) -> int:
	var n: int = 0
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, p):
		if not port.is_input:
			n += 1
	return n


func test_parts_with_outputs_can_start_a_belt_everywhere() -> void:
	var bad: PackedStringArray = []
	for def: DefsFactory3.PartDef in fd.parts:
		if def.is_belt() or def.kind == DefsFactory3.KIND_FOUNDATION:
			continue
		if def.kind == DefsFactory3.KIND_PIECE:
			continue
		for rot: int in 4:
			for at: Vector2i in SPOTS:
				for lvl: int in [0, 1]:
					var map: FactoryMap = FactoryMap.new(fd)
					var p: FactoryMap.Part = FactoryMap.Part.make(def.id, at.x, at.y, lvl, rot)
					if map.add(p) < 0:
						continue
					var placed: FactoryMap.Part = map.part_at(at.x, at.y, lvl)
					if placed == null:
						bad.append("%s rot %d %s lvl %d: nicht platziert" % [def.id, rot, at, lvl])
						continue
					var want: bool = _outputs(placed) > 0
					var got: bool = BuildBeltLink.can_start(fd, map, placed)
					if want != got:
						bad.append("%s rot %d %s lvl %d: %s/%s" % [def.id, rot, at, lvl, want, got])
	assert_eq(bad.size(), 0, "\n".join(bad))


func test_start_reason_tells_no_output_from_occupied_outputs() -> void:
	var map: FactoryMap = FactoryMap.new(fd)
	map.add(FactoryMap.Part.make("sell_point", -10, 13))
	map.add(FactoryMap.Part.make("storage_s", 10, 13))
	var sell: FactoryMap.Part = map.part_at(-10, 13)
	var store: FactoryMap.Part = map.part_at(10, 13)
	assert_eq(BuildBeltLink.start_reason(fd, map, sell), BuildBeltLink.NO_OUTPUT)
	assert_eq(BuildBeltLink.start_reason(fd, map, store), "")
	for port: FactoryNet.Port in FactoryNet.ports_of(fd, store):
		if not port.is_input:
			var c: Vector2i = FactoryBuild.outside_cell(port)
			map.add(FactoryMap.Part.make("belt", c.x, c.y))
	assert_eq(BuildBeltLink.start_reason(fd, map, store), BuildBeltLink.NO_PORT)
