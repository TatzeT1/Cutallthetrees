extends SceneTree
## Selbsttest des Spikes (ohne GUT, damit das Wegwerf-Projekt eigenständig bleibt):
## 1. lädt alle .gd/.tscn (Parse-Prüfung, Warnungen sind Fehler)
## 2. prüft die reine Logik (Layout, Rodung, Picking, Frame-Statistik, Benchmark, Meshes)
## Aufruf: godot --headless --path spikes/rendering -s res://self_test.gd

var _checks: int = 0
var _failures: int = 0


func _init() -> void:
	_parse_check()
	_test_layout()
	_test_clearing()
	_test_picking()
	_test_frame_stats()
	_test_benchmark()
	_test_meshes()
	_test_frame_log()
	print("SPIKE_TEST: %d Prüfungen, %d Fehler" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(cond: bool, what: String) -> void:
	_checks += 1
	if not cond:
		_failures += 1
		push_error("SPIKE_TEST FEHLER: %s" % what)


func _parse_check() -> void:
	var dir: DirAccess = DirAccess.open("res://")
	for f: String in dir.get_files():
		if not (f.ends_with(".gd") or f.ends_with(".tscn")) or f == "self_test.gd":
			continue
		var res: Resource = ResourceLoader.load("res://" + f, "", ResourceLoader.CACHE_MODE_IGNORE)
		_check(res != null, "ladbar: %s" % f)
		if res is GDScript:
			_check((res as GDScript).can_instantiate(), "instanziierbar: %s" % f)


func _small_layout() -> SpikeForestLayout:
	var l: SpikeForestLayout = SpikeForestLayout.new()
	l.build(20, 6, 2.0, 99)
	return l


func _test_layout() -> void:
	_check(SpikeForestLayout.side_for(50000) == 224, "side_for(50000) = 224")
	_check(SpikeForestLayout.side_for(49) == 7, "side_for(49) = 7")
	var l: SpikeForestLayout = _small_layout()
	_check(l.tree_count == 400, "400 Bäume")
	_check(l.chunks_per_side == 4, "ceil(20/6) = 4 Chunks pro Kante")
	# Rang ist eine Permutation und tree_by_rank seine Umkehrung.
	var seen: PackedByteArray = PackedByteArray()
	seen.resize(l.tree_count)
	var perm_ok: bool = true
	for id: int in l.tree_count:
		var r: int = l.rank[id]
		if r < 0 or r >= l.tree_count or seen[r] == 1 or l.tree_by_rank[r] != id:
			perm_ok = false
			break
		seen[r] = 1
	_check(perm_ok, "Rang ist Permutation, tree_by_rank invers")
	# Von der Mitte nach außen: die ersten 10 % liegen im Schnitt viel näher an der Mitte.
	var n10: int = floori(l.tree_count / 10.0)
	var first: float = 0.0
	var last: float = 0.0
	for i: int in n10:
		first += _dist(l.positions[l.tree_by_rank[i]])
		last += _dist(l.positions[l.tree_by_rank[l.tree_count - 1 - i]])
	_check(first * 2.5 < last, "erste 10 % näher an der Mitte als letzte 10 %")
	# Chunks decken jeden Baum genau einmal ab.
	var total: int = 0
	var chunk_ok: bool = true
	for c: int in l.chunk_count():
		total += l.chunk_trees[c].size()
		for id: int in l.chunk_trees[c]:
			chunk_ok = chunk_ok and l.chunk_of[id] == c
	_check(total == l.tree_count and chunk_ok, "Chunks partitionieren alle Bäume")
	# custom_aabb enthält alle Bäume des Chunks.
	var aabb_ok: bool = true
	for c: int in l.chunk_count():
		var box: AABB = l.chunk_aabb(c, 1.0, 3.0).grow(0.001)
		var center: Vector3 = l.chunk_center(c)
		for id: int in l.chunk_trees[c]:
			aabb_ok = aabb_ok and box.has_point(l.positions[id] - center + Vector3(0, 0.1, 0))
	_check(aabb_ok, "chunk_aabb umschließt alle Bäume")
	# Deterministisch für gleichen Seed.
	var l2: SpikeForestLayout = _small_layout()
	_check(l2.rank == l.rank and l2.positions == l.positions, "gleicher Seed -> gleiches Layout")
	_check(l.cell_of(l.cell_center(7, 13)) == Vector2i(7, 13), "cell_of(cell_center) rundet zurück")


func _test_clearing() -> void:
	var l: SpikeForestLayout = _small_layout()
	var cs: SpikeClearingState = SpikeClearingState.new(l)
	_check(cs.total_visible() == l.tree_count, "anfangs alles sichtbar")
	cs.set_cleared_fraction(0.25)
	_check(cs.cleared_count == 100, "25 % = 100 Bäume")
	_check(cs.total_visible() == 300, "300 sichtbar")
	_check(_order_consistent(cs), "Slot-Reihenfolge passt zu visible_count (25 %)")
	cs.set_cleared_fraction(1.0)
	_check(cs.total_visible() == 0, "100 % gerodet -> nichts sichtbar")
	cs.set_cleared_fraction(0.0)
	# Einzelrodung per Klick
	var id: int = l.tree_by_rank[l.tree_count - 1]
	var c: int = cs.clear_tree(id)
	_check(c == l.chunk_of[id], "clear_tree liefert Chunk")
	_check(cs.is_cleared(id) and cs.is_manual(id), "angeklickter Baum gerodet")
	_check(cs.total_visible() == l.tree_count - 1, "ein Baum weniger sichtbar")
	_check(cs.clear_tree(id) == -1, "doppelt roden ist No-op")
	var order: PackedInt32Array = cs.chunk_order(c)
	_check(order[order.size() - 1] == id, "angeklickter Baum am Ende der Slots")
	_check(order.size() == l.chunk_trees[c].size(), "Slot-Anzahl = instance_count bleibt fest")
	cs.set_cleared_fraction(0.6)
	_check(_order_consistent(cs), "Slot-Reihenfolge passt (60 % + Klick)")
	var already: int = l.tree_by_rank[0]
	_check(cs.clear_tree(already) == -1, "bereits nach Rang gerodeter Baum: No-op")
	var touched: PackedInt32Array = cs.reset_manual()
	_check(touched.size() == 1 and touched[0] == c, "reset_manual meldet betroffenen Chunk")
	_check(not cs.is_cleared(id) and cs.manual_count() == 0, "Reset stellt Baum wieder her")
	_check(_order_consistent(cs), "Slot-Reihenfolge nach Reset")


## Für jeden Chunk: die ersten visible_count Slots sind genau die stehenden Bäume.
func _order_consistent(cs: SpikeClearingState) -> bool:
	for c: int in cs.layout.chunk_count():
		var order: PackedInt32Array = cs.chunk_order(c)
		var vis: int = cs.visible_count(c)
		for i: int in order.size():
			if (i < vis) == cs.is_cleared(order[i]):
				return false
	return true


func _test_picking() -> void:
	var l: SpikeForestLayout = _small_layout()
	var cs: SpikeClearingState = SpikeClearingState.new(l)
	var target: int = 7 * l.side + 5
	var p: Vector3 = l.positions[target] + Vector3(0.1, 0.0, -0.1)
	_check(cs.pick(p) == target, "Picking findet den Baum unter dem Punkt")
	cs.clear_tree(target)
	var next: int = cs.pick(p)
	_check(next != target, "gerodeter Baum wird übersprungen")
	_check(cs.pick(Vector3(1e4, 0.0, 1e4)) == -1, "außerhalb des Waldes: -1")
	cs.set_cleared_fraction(1.0)
	_check(cs.pick(l.positions[0]) == -1, "kahler Wald: -1")
	_test_ray_picking()


## Schräger Klick auf eine Krone (Nahsicht, Neigung -42 Grad): der Strahl muss den
## angeklickten Baum treffen. Der alte Weg (Bodenebene + Gitter) landet ~2,7 m dahinter.
func _test_ray_picking() -> void:
	var l: SpikeForestLayout = _small_layout()
	var cs: SpikeClearingState = SpikeClearingState.new(l)
	var target: int = 10 * l.side + 10
	var s: float = l.scales[target]
	var crown: Vector3 = l.positions[target] + Vector3(0.0, SpikeTreeMeshes.CROWN_CENTER_Y * s, 0.0)
	var dir: Vector3 = (
		Basis.from_euler(Vector3(deg_to_rad(-42.0), deg_to_rad(35.0), 0.0)) * (Vector3.FORWARD)
	)
	var from: Vector3 = crown - dir * 70.0
	# Nachbarn um das Ziel roden, damit Verdeckung den Test nicht verfälscht.
	for dz: int in range(-3, 4):
		for dx: int in range(-3, 4):
			var id: int = (10 + dz) * l.side + 10 + dx
			if id != target:
				cs.clear_tree(id)
	_check(cs.pick_ray(from, dir) == target, "Strahl-Picking trifft die angeklickte Krone")
	var ground: Variant = Plane(Vector3.UP, 0.0).intersects_ray(from, dir)
	_check(ground != null, "Strahl schneidet den Boden")
	var old_pick: int = cs.pick(ground as Vector3)
	_check(old_pick != target, "Bodenebenen-Picking verfehlt die schräg angeklickte Krone")
	# Voller Wald: die vorderste Krone verdeckt; getroffen wird der erste Baum entlang des Strahls.
	var full: SpikeClearingState = SpikeClearingState.new(l)
	var hit: int = full.pick_ray(from, dir)
	_check(hit >= 0, "voller Wald: Strahl trifft einen Baum")
	_check(full.pick_ray(Vector3(0, 50, 0), Vector3.UP) == -1, "Strahl nach oben: -1")
	full.set_cleared_fraction(1.0)
	_check(full.pick_ray(from, dir) == -1, "kahler Wald: Strahl trifft nichts")


func _test_frame_stats() -> void:
	var s: SpikeFrameStats = SpikeFrameStats.new()
	_check(s.avg_ms() == 0.0 and s.percentile(99.0) == 0.0, "leere Statistik = 0")
	for i: int in range(1, 101):
		s.add(float(i))
	_check(s.count() == 100, "100 Werte")
	_check(is_equal_approx(s.min_ms(), 1.0) and is_equal_approx(s.max_ms(), 100.0), "min/max")
	_check(is_equal_approx(s.avg_ms(), 50.5), "avg 50,5")
	_check(is_equal_approx(s.percentile(99.0), 99.0), "p99 nach Nearest-Rank = 99")
	_check(is_equal_approx(s.percentile(50.0), 50.0), "p50 = 50")
	_check(is_equal_approx(s.percentile(100.0), 100.0), "p100 = max")
	_check(is_equal_approx(s.avg_fps(), 1000.0 / 50.5), "avg fps = 1000 / avg ms")
	s.clear()
	s.add(16.0)
	_check(is_equal_approx(s.percentile(99.0), 16.0), "ein Wert")


func _test_benchmark() -> void:
	var b: SpikeBenchmark = SpikeBenchmark.new(1.0)
	_check(not b.is_running() and not b.is_done(), "vor start: weder laufend noch fertig")
	b.start()
	_check(b.is_running() and b.index() == 0, "start -> Szenario 0")
	var changes: int = 0
	var frames: int = 0
	while b.is_running() and frames < 100000:
		if b.advance(10.0, 1000, 10, 600):
			changes += 1
		frames += 1
	_check(b.is_done(), "Benchmark endet")
	_check(changes == SpikeBenchmark.SCENARIOS.size() - 1, "jedes Szenario einmal begonnen")
	_check(b.results.size() == SpikeBenchmark.SCENARIOS.size(), "ein Ergebnis pro Szenario")
	var r: Dictionary = b.results[0]
	_check(is_equal_approx(r["avg_fps"] as float, 100.0), "10 ms -> 100 fps")
	_check(
		(r["avg_triangles"] as int) == 1000 and (r["max_draw_calls"] as int) == 10, "Dreiecke/Draws"
	)
	_check((r["avg_visible_triangles"] as int) == 600, "sichtbare Dreiecke getrennt erfasst")
	_check(absf((r["seconds"] as float) - 1.0) < 0.02, "Messzeit ~ 1 s (Aufwärmen nicht gezählt)")
	var csv: PackedStringArray = b.results_csv().strip_edges().split("\n")
	_check(csv.size() == SpikeBenchmark.SCENARIOS.size() + 1, "CSV: Kopf + eine Zeile/Szenario")
	_check(csv[1].begins_with("1_nah_100,"), "CSV-Zeile beginnt mit Szenario-ID")
	var txt: String = b.results_text({"GPU": "Testkarte"})
	_check(txt.contains("Testkarte") and txt.contains("7_stress_ohne_lod"), "Textzusammenfassung")
	var ids: Dictionary = {}
	for sc: Dictionary in SpikeBenchmark.SCENARIOS:
		ids[sc["id"]] = true
	_check(ids.size() == SpikeBenchmark.SCENARIOS.size(), "Szenario-IDs eindeutig")


func _test_meshes() -> void:
	var near: ArrayMesh = SpikeTreeMeshes.near_mesh()
	var far: ArrayMesh = SpikeTreeMeshes.far_mesh()
	var near_tris: int = SpikeTreeMeshes.triangle_count(near)
	var far_tris: int = SpikeTreeMeshes.triangle_count(far)
	_check(near_tris == 92, "Nah-Mesh 92 Dreiecke (ist %d)" % near_tris)
	_check(far_tris <= 60, "Fern-LOD <= 60 Dreiecke (ist %d)" % far_tris)
	_check(near.get_surface_count() == 1 and far.get_surface_count() == 1, "eine Fläche = 1 Draw")
	# Plan 3.4: 50k Bäume im Fern-LOD bleiben weit unter 3 Mio. Dreiecken.
	_check(50176 * far_tris < 3000000, "50k Bäume im Fern-LOD < 3 Mio. Dreiecke")
	_check(_normals_outward(near, 1.7) and _normals_outward(far, 1.5), "Normalen zeigen nach außen")
	_check(_winding_matches_normals(near), "Wicklung konsistent mit Normalen")


## Jede Flächennormale zeigt vom Teil-Mittelpunkt weg (Stamm: Achse, Krone: Kronenmitte).
func _normals_outward(mesh: ArrayMesh, trunk_top: float) -> bool:
	var arrays: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i: int in range(0, v.size(), 3):
		var centroid: Vector3 = (v[i] + v[i + 1] + v[i + 2]) / 3.0
		var ref: Vector3 = Vector3(0.0, centroid.y, 0.0)
		if centroid.y > trunk_top + 0.05 or v[i].y > trunk_top + 0.05:
			ref = Vector3(0.0, 2.45, 0.0)
		if n[i].dot(centroid - ref) <= 0.0:
			return false
	return true


func _winding_matches_normals(mesh: ArrayMesh) -> bool:
	var arrays: Array = mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i: int in range(0, v.size(), 3):
		# Godot: Vorderseite im Uhrzeigersinn -> (c - a) x (b - a) zeigt zur Normalen.
		var w: Vector3 = (v[i + 2] - v[i]).cross(v[i + 1] - v[i])
		if w.dot(n[i]) <= 0.0:
			return false
	return true


func _test_frame_log() -> void:
	var flog: SpikeFrameLog = SpikeFrameLog.new()
	var path: String = "user://self_test_frametimes.csv"
	_check(flog.open(path), "Frame-Log öffnet")
	flog.log_frame(
		PackedStringArray(["0.0", "16.6", "60", "5", "1", "2", "3", "4", "0", "0", "1", "-"])
	)
	flog.close()
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).strip_edges().split("\n")
	_check(lines.size() == 2 and lines[0] == SpikeFrameLog.HEADER, "Frame-Log: Kopf + Zeile")
	_check(lines[0].split(",").size() == lines[1].split(",").size(), "Spaltenzahl stimmt")
	DirAccess.remove_absolute(path)


func _dist(p: Vector3) -> float:
	return Vector2(p.x, p.z).length()
