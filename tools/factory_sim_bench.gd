extends SceneTree
## Benchmark `factory_sim_max` (M5.9 Teil 1, Paket B; `docs/HOLZWIRTSCHAFT.md` 9.9, Assert W7):
## 150 Produktionszellen (je Sägewerk, Papiermühle, Druckerei und ein Ölkraftwerk = 600 Maschinen,
## rund 11.000 Bandfelder, rund 40.000 Teile auf den Bändern) laufen 10.000 Takte; gemessen wird
## die Zeit je `FactorySim.tick()`: Mittel (Grenze 2,5 ms), 99. Perzentil (Grenze 6 ms).
## Aufruf: godot --headless -s res://tools/factory_sim_bench.gd [-- --ticks=10000 --cells=150]
## Hinweis: Der Wert hängt vom Rechner ab; Grenzen gelten für einen Mittelklasse-PC.

const COLS: int = 15
const CELL_W: int = 34
const CELL_H: int = 38

var _fd: DefsFactory3.Factory3Def
var _map: FactoryMap


func _initialize() -> void:
	var ticks: int = 10000
	var cells: int = 150
	var always: bool = false
	var compare: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--ticks="):
			ticks = int(a.get_slice("=", 1))
		elif a == "--compare":
			compare = true
		elif a == "--always":
			always = true
		elif a.begins_with("--cells="):
			cells = int(a.get_slice("=", 1))
	_fd = Defs.load_file().factory3
	_map = FactoryMap.new(_fd)
	var stores: Array[Vector3i] = []
	for k: int in cells:
		_build_cell((k % COLS) * CELL_W, FactoryNodes.idiv(k, COLS) * CELL_H, stores)
	var t0: int = Time.get_ticks_usec()
	var net: FactoryNet = FactoryNet.build(_fd, _map)
	var t1: int = Time.get_ticks_usec()
	var sim: FactorySim = FactorySim.new(_fd, net, _map)
	var t2: int = Time.get_ticks_usec()
	for s: Vector3i in stores:
		sim.store_add(s.x, "log" if s.y == 0 else "wood_oil", 1000, 40)
	print(
		(
			"BENCH_SIM: Teile %d, Segmente %d, Maschinen %d, Netz %.1f ms, Sim-Aufbau %.1f ms"
			% [
				_map.count(),
				net.segments.size(),
				_map.count_group("machines"),
				float(t1 - t0) / 1000.0,
				float(t2 - t1) / 1000.0
			]
		)
	)
	sim.always_step = always
	if compare:
		_compare(sim, net, stores)
		return
	for i: int in 1500:
		sim.tick()
	var times: PackedFloat64Array = PackedFloat64Array()
	var awake: int = 0
	for i: int in ticks:
		var a: int = Time.get_ticks_usec()
		sim.tick()
		times.append(float(Time.get_ticks_usec() - a) / 1000.0)
		awake += sim.segs.awake_count()
	var sorted: PackedFloat64Array = times.duplicate()
	sorted.sort()
	var sum: float = 0.0
	for t: float in times:
		sum += t
	var mean: float = sum / float(ticks)
	var p99: float = sorted[mini(ticks - 1, int(float(ticks) * 0.99))]
	print(
		(
			(
				"BENCH_SIM: Takte %d, Mittel %.3f ms, p50 %.3f ms, p99 %.3f ms, max %.3f ms, "
				+ "Teile auf Bändern %d, wache Segmente im Mittel %d"
			)
			% [
				ticks,
				mean,
				sorted[FactoryNodes.idiv(ticks, 2)],
				p99,
				sorted[ticks - 1],
				sim.segs.total_items(),
				FactoryNodes.idiv(awake, ticks)
			]
		)
	)
	var t3: int = Time.get_ticks_usec()
	var d: String = sim.digest()
	print(
		"BENCH_SIM: Digest %s in %.1f ms" % [d.left(12), float(Time.get_ticks_usec() - t3) / 1000.0]
	)
	var verdict: bool = mean <= 2.5 and p99 <= 6.0
	print("BENCH_SIM: W7 %s (Mittel <= 2,5 ms, p99 <= 6 ms)" % ("ok" if verdict else "VERFEHLT"))
	quit(0)


## Eine Zelle mit linkem oberen Feld (ox, oz): Lager mit Stämmen → Band (Mk3) → Sägewerk →
## Bretter ins Lager, Späne → Papiermühle → Druckerei → Lager; Ölkraftwerk mit Öllager.
func _build_cell(ox: int, oz: int, stores: Array[Vector3i]) -> void:
	stores.append(Vector3i(_put("storage_s", ox, oz), 0, 0))
	for z: int in range(2, 18):
		_put("belt", ox, oz + z, 0, 3)
	_put("sawmill", ox, oz + 18, 0, 1, "saw")
	for z: int in range(20, 34):
		_put("belt", ox, oz + z, 0, 1 if z < 27 else 2)
	_put("storage_s", ox, oz + 34)
	_chain_x(ox + 2, ox + 9, oz + 19)
	_put("pulp", ox + 10, oz + 18, 3, 1, "paper")
	_chain_x(ox + 12, ox + 19, oz + 19)
	_put("print", ox + 20, oz + 18, 3, 1, "lease")
	_chain_x(ox + 22, ox + 29, oz + 19)
	_put("storage_s", ox + 30, oz + 18, 3)
	stores.append(Vector3i(_put("storage_s", ox + 13, oz + 20), 1, 0))
	_put("power_oil", ox + 12, oz + 22)


func _chain_x(x0: int, x1: int, z: int) -> void:
	for x: int in range(x0, x1 + 1):
		_put("belt", x, z, 3, 1 if x < FactoryNodes.idiv(x0 + x1, 2) else 2)


func _put(type: String, cx: int, cz: int, rot: int = 0, mk: int = 1, recipe: String = "") -> int:
	return _map.add(FactoryMap.Part.make(type, cx, cz, 0, rot, recipe, mk))


## Gegenprobe: Schlaf-Heuristik gegen "alle Knoten jeden Takt"; meldet den ersten Unterschied.
func _compare(sim: FactorySim, net: FactoryNet, stores: Array[Vector3i]) -> void:
	var ref: FactorySim = FactorySim.new(_fd, net, _map)
	ref.always_step = true
	for s: Vector3i in stores:
		ref.store_add(s.x, "log" if s.y == 0 else "wood_oil", 1000, 40)
	for t: int in 3000:
		sim.tick()
		ref.tick()
		if t > 165 and t < 182:
			var sl: int = sim.slot_of[18]
			print(
				t + 1,
				" sim ",
				sim.m_run[sl],
				" in",
				sim.m_in0[sl],
				" out",
				sim.m_outm[sl],
				sim.m_outs[sl],
				" st",
				sim.m_stat[sl],
				" work ",
				sim.work[sl],
				" want ",
				sim.want_out[sl],
				" | ref ",
				ref.m_run[sl],
				" in",
				ref.m_in0[sl],
				" out",
				ref.m_outm[sl],
				ref.m_outs[sl],
				" st",
				ref.m_stat[sl]
			)
		if t % 5 == 0 or t < 400:
			var a: String = JSON.stringify(sim.to_dict(), "", true)
			var b: String = JSON.stringify(ref.to_dict(), "", true)
			if a != b:
				print("COMPARE: Unterschied bei Takt %d" % (t + 1))
				var ja: Dictionary = JSON.parse_string(a)
				var jb: Dictionary = JSON.parse_string(b)
				for k: String in ja.keys():
					if JSON.stringify(ja[k]) != JSON.stringify(jb[k]):
						print("  Abschnitt ", k)
						if ja[k] is Array:
							var la: Array = ja[k]
							var lb: Array = jb[k]
							for i: int in la.size():
								if JSON.stringify(la[i]) != JSON.stringify(lb[i]):
									print("   ", JSON.stringify(la[i]).left(300))
									print("   ", JSON.stringify(lb[i]).left(300))
									break
				quit(1)
				return
	print("COMPARE: gleich nach 3000 Takten")
	quit(0)
