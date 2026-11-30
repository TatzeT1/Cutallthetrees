class_name ForestDebris
extends RefCounted
## Sichtbarkeit je Chunk für den [ForestStreamer] (aus ihm ausgelagert, M5.5-Fix-Runde):
## Mittel-/Fern-Bäume, Stümpfe, liegende Stämme und Unterholz nach der Rang-Schwelle, seit
## M5.5b Teil 3 auch der Nachwuchs ([method update_plants]).
##
## Konzept Freie Welt 0c.8 („Vierecke aus Stümpfen/Stämmen an Chunk-Grenzen“):
## - Stümpfe und Stämme blenden per Dither zwischen [constant FADE_BEGIN] und
##   [constant FADE_END] m aus ([method AssetMeshes.debris_material]). Ein Chunk wird erst bei
##   [constant ForestStreamer.STUMP_RANGE] (Abstand zur Chunk-Mitte) weggeschaltet, dann ist
##   auch seine nächste Ecke (Mitte minus halbe Diagonale ≈ 43 m) schon ausgeblendet.
## - Liegende Stämme werden „abtransportiert“: Stämme mit Rang unter der Schwelle von
##   [LogCleanup] werden über das Shader-Fenster hide_from … hide_to ausgeblendet.

const FADE_BEGIN: float = 55.0
const FADE_END: float = 105.0


## Gemeinsames Stumpf-Material (Dither-Ausblenden).
static func stump_material() -> ShaderMaterial:
	return AssetMeshes.debris_material(FADE_BEGIN, FADE_END, false)


## Eigenes Stamm-Material je Chunk (Dither + Abtransport-Fenster).
static func log_material() -> ShaderMaterial:
	return AssetMeshes.debris_material(FADE_BEGIN, FADE_END, true)


## Sichtbare Anzahlen eines Chunks aus den Schwellen des Streamers [param s].
static func update_counts(s: ForestStreamer, view: ForestStreamer.ChunkView) -> void:
	var f: float = s.felled_eff
	# Bäume bleiben bis zur Zähl-Schwelle sichtbar (Fall-Welle), Stümpfe ab dem Fallbeginn,
	# liegende Stämme, sobald der Baum liegt.
	var fc: float = minf(s.count_eff, f)
	var fl: float = f - s.fall_window * 0.8
	for v: int in view.mids.size():
		var n: int = ForestCells.ChunkData._count_at_least(view.mid_ranks[v], fc)
		var mm: MultiMesh = view.mids[v].multimesh
		mm.visible_instance_count = mini(n, mm.instance_count)
		view.mids[v].visible = n > 0
	for v: int in view.fars.size():
		var nf: int = ForestCells.ChunkData._count_at_least(view.far_ranks[v], fc)
		var fm: MultiMesh = view.fars[v].multimesh
		fm.visible_instance_count = mini(nf, fm.instance_count)
		view.fars[v].visible = nf > 0 and s.lod_enabled
	for k: int in view.stumps.size():
		var asc: PackedFloat64Array = view.stump_ranks[k]
		var ns: int = view.stump_hand[k] + count_below(asc, f, view.stump_hand[k])
		var sm: MultiMesh = view.stumps[k].multimesh
		sm.visible_instance_count = mini(ns, sm.instance_count)
		view.stumps[k].visible = ns > 0
	var nl: int = view.log_hand + count_below(view.log_ranks, fl, view.log_hand)
	var gone: int = count_below(view.log_ranks, minf(s.log_cutoff, fl), view.log_hand)
	view.logs.multimesh.visible_instance_count = mini(nl, view.logs.multimesh.instance_count)
	view.logs.visible = nl - gone > 0
	var mat: ShaderMaterial = view.logs.material_override as ShaderMaterial
	if mat != null:
		mat.set_shader_parameter("hide_from", view.log_hand)
		mat.set_shader_parameter("hide_to", view.log_hand + gone)
	for k: int in view.unders.size():
		var nu: int = ForestCells.ChunkData._count_at_least(view.built.under_ranks[k], f)
		var um: MultiMesh = view.unders[k].multimesh
		um.visible_instance_count = mini(nu, um.instance_count)
		view.unders[k].visible = nu > 0
	update_plants(s, view)


## Nachwuchs (M5.5b Teil 3): erste n Instanzen ohne das Fenster der frisch gerodeten, Wuchs im
## Shader aus dem Stand der Front.
static func update_plants(s: ForestStreamer, view: ForestStreamer.ChunkView) -> void:
	var k: Concession = s.conc
	var v: Vector3i = Vector3i.ZERO
	if k != null:
		v = k.plant_ranges(view.plant_asc, s.plant_c)
	for mmi: MultiMeshInstance3D in [view.plant_mid, view.plant_far]:
		var mm: MultiMesh = mmi.multimesh
		var n: int = mini(v.x, mm.instance_count)
		mm.visible_instance_count = n
		mmi.visible = n - (v.z - v.y) > 0 and (s.lod_enabled or mmi == view.plant_mid)
		if n <= 0:
			continue
		var mat: ShaderMaterial = mmi.material_override as ShaderMaterial
		mat.set_shader_parameter("hide_from", v.y)
		mat.set_shader_parameter("hide_to", v.z)
		mat.set_shader_parameter("plant_c", s.plant_c)
		mat.set_shader_parameter("plant_pass", k.pass_trees)
		mat.set_shader_parameter("plant_delay", k.delay)
		mat.set_shader_parameter("plant_growth", k.growth)


## Anzahl Ränge < [param f] in der aufsteigenden Liste ab Index [param from].
static func count_below(asc: PackedFloat64Array, f: float, from: int) -> int:
	var lo: int = from
	var hi: int = asc.size()
	while lo < hi:
		var mid: int = (lo + hi) >> 1
		if asc[mid] < f:
			lo = mid + 1
		else:
			hi = mid
	return lo - from
