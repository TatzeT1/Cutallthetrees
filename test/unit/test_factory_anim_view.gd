extends GutTest
## Betriebsanimation des Werks (Paket K3, Ursache F6): Eine laufende (auch gedrosselte) Säge zeigt
## ihre animierte Szene und ist im MultiMesh ausgeblendet; steht sie, kehrt das statische Modell
## zurück; Sägemehl nur bei laufender Maschine; die Leuchte im Handbetrieb ist grün.

var fd: DefsFactory3.Factory3Def
var map: FactoryMap
var sim: FactorySim
var parts: FactoryPartsView
var anim: FactoryAnimView
var fx: FactoryFxView
var saw_id: int = -1


func before_each() -> void:
	fd = Defs.load_file().factory3
	map = FactoryMap.new(fd)
	saw_id = map.add(FactoryMap.Part.make("sawmill", 0, 0, 0, 0, "saw"))
	sim = FactorySim.new(fd, FactoryNet.build(fd, map), map)
	parts = FactoryPartsView.new()
	anim = FactoryAnimView.new()
	fx = FactoryFxView.new()
	for n: Node3D in [parts, anim, fx]:
		add_child_autofree(n)
	parts.bind(map, sim, fd)
	anim.bind(map, sim, fd, parts)
	fx.bind(map, sim, fd, parts)
	var eye: Vector3 = Vector3(4.0, 1.7, 8.0)
	parts.update(0.1, eye)
	anim.update(0.1, eye)
	fx.update(0.1, eye)


func _set_state(stat: int, hand: int = 0) -> void:
	var s: int = sim.slot_of[saw_id]
	sim.m_stat[s] = stat
	sim.m_hand[s] = hand
	anim.refresh()
	fx.refresh()


func test_idle_saw_stays_static() -> void:
	_set_state(FactorySim.ST_MISSING)
	assert_eq(anim.animating(), 0, "Annahme leer: keine Animation")
	assert_false(parts.is_hidden(saw_id))
	assert_eq(fx.dusting(), 0, "kein Sägemehl")


func test_running_saw_is_animated_and_hidden_in_multimesh() -> void:
	_set_state(FactorySim.ST_RUN)
	assert_eq(anim.animating(), 1)
	assert_true(parts.is_hidden(saw_id), "statisches Teil ausgeblendet")
	assert_eq(fx.dusting(), 1, "Sägemehl")
	_set_state(FactorySim.ST_OUT_FULL)
	assert_eq(anim.animating(), 0, "Ausgabe voll: steht")
	assert_false(parts.is_hidden(saw_id), "statisches Modell kehrt zurück")
	assert_eq(fx.dusting(), 0)


func test_hand_operation_counts_as_running_with_green_lamp() -> void:
	_set_state(FactorySim.ST_THROTTLED, 512)
	assert_eq(anim.animating(), 1, "Handbetrieb läuft")
	var c: Color = fx.lamp_color(saw_id)
	assert_gt(c.g, c.b, "grün, nicht blau")
	assert_gt(c.g, c.r)
	# Strommangel ohne Handkraft: weiter blau.
	_set_state(FactorySim.ST_THROTTLED, 0)
	var blue: Color = fx.lamp_color(saw_id)
	assert_gt(blue.b, blue.r, "Strommangel: blau")
