extends GutTest
## Zeitbudget für Abriss und Ghost-Prüfung auf oberen Ebenen (Befund R1-01): Halt wird je
## Kartenstand einmal berechnet, nicht je Teil per Tiefensuche über den ganzen Graphen.

var defs: Defs
var fd: DefsFactory3.Factory3Def


func before_all() -> void:
	defs = Defs.load_file()
	fd = defs.factory3


## [param n] × [param n] Platten (je 2 × 2 Felder) auf den Ebenen 1 … [param levels].
func _tower(n: int, levels: int) -> FactoryMap:
	var m: FactoryMap = FactoryMap.new(fd)
	for l: int in range(1, levels + 1):
		for z: int in n:
			for x: int in n:
				var id: int = m.add(FactoryMap.Part.make("foundation", x * 2, z * 2, l, 0, "", 1))
				assert_gt(id, 0)
	return m


func _ms(t0: int) -> float:
	return float(Time.get_ticks_usec() - t0) / 1000.0


func test_demolish_30x30_fields_on_level_2_is_fast() -> void:
	var m: FactoryMap = _tower(15, 2)
	var cmd: Dictionary = GameCommand.f3_remove_rect(0, 0, 29, 29, 2)
	var t0: int = Time.get_ticks_usec()
	var o: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(fd, m, cmd, FactoryMap.LandCtx.flat())
	var ms: float = _ms(t0)
	gut.p("Abriss 30x30 Felder Ebene 2: %.1f ms" % ms)
	assert_true(o.ok)
	assert_eq(o.removed.size(), 225)
	assert_lt(ms, 50.0, "Abriss 30x30 unter 50 ms")


func test_demolish_under_load_keeps_carriers_fast() -> void:
	var m: FactoryMap = _tower(15, 2)
	var cmd: Dictionary = GameCommand.f3_remove_rect(0, 0, 29, 29, 1)
	var t0: int = Time.get_ticks_usec()
	var o: FactoryBuildCmds.Outcome = FactoryBuildCmds.apply(fd, m, cmd, FactoryMap.LandCtx.flat())
	var ms: float = _ms(t0)
	gut.p("Abriss Ebene 1 unter Ebene 2: %.1f ms" % ms)
	assert_false(o.ok, "Ebene 1 trägt Ebene 2")
	assert_eq(o.reason, FactoryBuildCmds.LOADED, "Last auf der Platte bleibt")
	assert_lt(ms, 100.0)


func test_ghost_check_on_upper_level_is_fast() -> void:
	var m: FactoryMap = _tower(15, 2)
	var p: FactoryMap.Part = FactoryMap.Part.make("foundation", 30, 0, 2, 0, "", 1)
	var land: FactoryMap.LandCtx = FactoryMap.LandCtx.flat()
	var t0: int = Time.get_ticks_usec()
	var why: String = ""
	for i: int in 20:
		why = m.can_place(fd, p, land)
	var ms: float = _ms(t0) / 20.0
	gut.p("can_place Randplatte: %.2f ms" % ms)
	assert_eq(why, FactoryMap.OK)
	assert_lt(ms, 2.0)
	var t1: int = Time.get_ticks_usec()
	var chk: FactoryBuild.Check = FactoryBuild.check_all(fd, m, [p] as Array[FactoryMap.Part], land)
	var ms2: float = _ms(t1)
	gut.p("check_all Randplatte: %.1f ms" % ms2)
	assert_true(chk.ok)
	assert_lt(ms2, 30.0)
