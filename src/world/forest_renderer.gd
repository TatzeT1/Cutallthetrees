class_name ForestRenderer
extends Node3D
## Rendert den Wald aller Aufstiegsstufen (Plan 3.4, M3 Teil B) mit den Modellen der
## Asset-Schicht ([AssetMap], [AssetMeshes]). Die Welt ist maßstabsgetreu und um den
## Ursprung zentriert; was gerodet ist, entscheidet überall dasselbe [ClearingPattern]
## (reine Funktion von gefällt und seed, Fischgräte von der Mitte nach außen).
##
## Ebenen (Clipmap, jede mit eigener Sichtweite über visibility_range, dadurch weiche
## Übergänge beim Aufstieg):
## - **Einzelbäume** im Kreis [constant FOREST_RADIUS] (1 Instanz = 1 Baum, reale Dichte,
##   Rang nach dem Muster, genau `gefällt` Ränge sind gefällt). Baumarten aus
##   `tree_variants`; nah (bis [constant NEAR_RADIUS] um die Kamera, dynamisch)
##   Quaternius-Bäume, mittel Kenney-Bäume je Chunk, fern ein Kenney-Baum für alle Arten.
##   Dazu Stümpfe und Stämme aus den Paketen und Unterholz (Farne, Pflanzen, Büsche,
##   Blumen) im Nahbereich, das mit der Rodung verschwindet.
## - **Baumgruppen-Kacheln** ([ForestTiles], ab Stufe 3 im Bild): vier Ringe mit
##   Kachelgrößen 24 m … 311 m bis 17 km Entfernung; nah eine Gruppe aus Paket-Kronen,
##   fern ein gewellter Kronendach-Hügel. Die Höhe wird mit der Kachelgröße übertrieben
##   (Diorama-Look), damit der Waldrand auch aus der Höhe plastisch bleibt.
## - **Boden-Shader** als Kronendach-Impostor bis zum Horizont: Kronen-Muster über alle
##   Größenordnungen, Rodungsfläche mit Stümpfen und Feldern, dunkle Kante am Waldrand,
##   stilisierter Amazonas-Umriss mit Flüssen, Savanne, Anden und Atlantik.
##
## instance_count bleibt fest; die Rodung setzt nur visible_instance_count, weil die
## Instanzen je MultiMesh nach Rang sortiert sind (Plan 1.4).

## Ergebnis eines Picking-Strahls. FOREST = ein Waldstück (ab Stufe 3, Plan 3.4).
enum PickKind { NONE, TREE, GROUND, FOREST }

## Radius der Einzelbäume (m). Bei realer Dichte ~28.000 Bäume.
const FOREST_RADIUS: float = 360.0
## Baumfreie Start-Lichtung (m, als Fläche; die Form folgt dem Muster).
const CLEARING_RADIUS: float = 8.0
const LAYOUT_SEED: int = 20261128
## Ziel (Bäume im ganzen Wald), falls keins übergeben wird (balance.json: target_trees).
const DEFAULT_TARGET: float = 3.9e11
## Nah-Modelle (Quaternius) für stehende Bäume bis zu diesem Abstand von der Kamera.
const NEAR_RADIUS: float = 28.0
const NEAR_CAPACITY: int = 420
## Bis hierhin werfen die Nah-Modelle selbst Schatten; dahinter (bis [constant NEAR_RADIUS])
## wirft das Mittel-Modell als reiner Schatten-Stellvertreter den Schatten (spart ~3.000
## Dreiecke je Baum im Schattenpass).
const NEAR_SHADOW_RADIUS: float = 16.0
## Mittel-Modelle bis zu diesem Chunk-Abstand, dahinter das Fern-Modell.
const LOD_DISTANCE: float = 110.0
const FAR_RANGE: float = 5000.0
const STUMP_RANGE: float = 150.0
const UNDERGROWTH_RANGE: float = 55.0
const UNDERGROWTH_RADIUS: float = 240.0
const UNDERGROWTH_SPACING: float = 4.6
## Jeder n-te gefällte Baum liegt als Stamm neben seinem Stumpf.
const LOG_EVERY: int = 9
## So viele zuletzt gefällte Bäume merkt sich der Renderer für Effekte.
const FELLED_MEMORY: int = 64
## Bodenpunkt-Picking: so nah (m) muss ein stehender Baum am Treffpunkt sein.
const GROUND_SNAP: float = 3.0
## Kachel-Ebenen: Kantenlänge, innerer und äußerer Radius (m).
const TILE_LEVELS: Array[Vector3] = [
	Vector3(24.0, 360.0, 1300.0),
	Vector3(86.4, 1300.0, 4680.0),
	Vector3(311.0, 4680.0, 16850.0),
]
## Kachel-Ebene 0 entspricht 24 m; höhere Ebenen werden mit √(Größe) überhöht.
const TILE_BASE: float = 24.0
## Sichtweiten der Kacheln als Vielfaches der Kachelgröße (nah / fern).
const TILE_NEAR_K: float = 14.0
const TILE_FAR_K: float = 72.0
## Kleinste halbe Kantenlänge des Bodens (m); in der Höhe wächst er mit der Fernebene.
const GROUND_HALF_MIN: float = 4500.0
const GROUND_SEGMENTS: int = 192
const GROUND_RINGS: int = 96
const GROUND_INNER: float = 1e-4
const EARTH_RADIUS: float = 6371000.0
## 12 Transform + 4 Farbe (weiß) + 4 Custom (Tönung). Der Compatibility-Renderer
## multipliziert COLOR immer mit der Instanzfarbe (ohne Farbpuffer: 0), deshalb bleibt
## der Farbpuffer an und weiß.
const FLOATS_T: int = 20

const GROUND_SHADER_PATH: String = "res://src/world/shaders/forest_ground.gdshader"
const ATMOSPHERE_SHADER_PATH: String = "res://src/world/shaders/atmosphere.gdshader"

var layout: ForestLayout
var clearing: ForestClearing
var pattern: ClearingPattern
var map: AssetMap
var tiles: Array[ForestTiles] = []
var lod_enabled: bool = true
## Dreiecke je Modell (für Benchmark und Tests).
var near_triangles: int = 0
var far_triangles: int = 0
var stump_triangles: int = 0
## Zuletzt gesetzter Fortschritt (Bäume laut Spielstand).
var felled_trees: float = 0.0
## Rodungsradius des Musters für den Boden (m), inkl. Start-Lichtung.
var clear_radius: float = 0.0

var _mid: Array[MultiMeshInstance3D] = []  # Index c * Arten + Art (null = leer)
var _far: Array[MultiMeshInstance3D] = []
var _stumps: Array[MultiMeshInstance3D] = []  # Index c * Stumpfarten + Art
var _logs: Array[MultiMeshInstance3D] = []
var _stump_ranks: Array[PackedInt32Array] = []
var _log_ranks: Array[PackedInt32Array] = []
var _near: Array[MultiMeshInstance3D] = []  # je Art, dynamisch, bis NEAR_SHADOW_RADIUS
var _near_outer: Array[MultiMeshInstance3D] = []  # je Art, ohne Schatten, dahinter
var _near_proxy: Array[MultiMeshInstance3D] = []  # je Art, Mittel-Modell, nur Schatten
var _near_chunks: Dictionary[int, bool] = {}
var _near_ids: PackedInt32Array = PackedInt32Array()
var _near_eye: Vector3 = Vector3(INF, INF, INF)
var _near_felled: int = -1
var _under: Array[MultiMeshInstance3D] = []  # Index c * Arten + Art
var _under_ranks: Array[PackedFloat64Array] = []  # aufsteigend
var _tile_near: Array[Array] = []  # je Ebene: Array[MultiMeshInstance3D]
var _tile_far: Array[Array] = []
var _leaf_tints: PackedColorArray = PackedColorArray()
var _ground_mat: ShaderMaterial
var _ground: MeshInstance3D
var _atmosphere: MeshInstance3D
var _atmosphere_mat: ShaderMaterial
var _built: bool = false
var _start_trees: float = 0.0
## Nah-Modell je Baumart (auch für die Fall-Animation).
var _near_meshes: Array[Mesh] = []
var _mid_meshes: Array[Mesh] = []
## Seit dem letzten [method take_felled] gefällte Bäume (älteste zuerst, höchstens
## [constant FELLED_MEMORY]).
var _fresh_felled: PackedInt32Array = PackedInt32Array()


## Ergebnis von [method pick].
class Pick:
	extends RefCounted
	var kind: PickKind = PickKind.NONE
	## Baum-ID bei [constant PickKind.TREE], sonst -1.
	var tree: int = -1
	## Treffpunkt in Weltkoordinaten.
	var point: Vector3 = Vector3.ZERO
	var distance: float = INF


func _ready() -> void:
	if not _built:
		build()


## Baut Muster, Einzelbäume, Kacheln und Boden (einmalig; [method _ready] ruft es auf).
func build(
	radius: float = FOREST_RADIUS, seed_value: int = LAYOUT_SEED, target: float = DEFAULT_TARGET
) -> void:
	if _built:
		return
	_built = true
	map = AssetMap.shared()
	pattern = ClearingPattern.shared(seed_value, target)
	_start_trees = ForestLayout.start_trees(CLEARING_RADIUS)
	var specs: Array[Vector3] = []
	for v: AssetMap.TreeVariant in map.tree_variants:
		specs.append(Vector3(v.weight, v.stretch_min, v.stretch_max))
	layout = ForestLayout.new()
	layout.build(radius, CLEARING_RADIUS, seed_value, ForestLayout.REAL_SPACING, 16, pattern, specs)
	clearing = ForestClearing.new(layout)
	_make_tints(seed_value)
	_build_ground()
	_build_trees()
	_build_undergrowth(seed_value)
	_build_tiles(seed_value)
	_apply_felled()


## Setzt den Rodungszustand aus dem Fortschritt. [param _thresholds] (Stufengrenzen) wird
## nicht mehr gebraucht, weil die Welt maßstabsgetreu ist; bleibt für die Aufrufer.
func set_felled_trees(felled: float, _thresholds: PackedFloat64Array = []) -> void:
	felled_trees = felled if felled > 0.0 and is_finite(felled) else 0.0
	_apply_felled()


## Strahl gegen den Wald. [param individual] = true (Stufe 1–2): erst Kronen und Stämme
## der Einzelbäume, sonst der Boden mit dem nächsten stehenden Baum in
## [constant GROUND_SNAP] m. false (ab Stufe 3): Der Strahl trifft den gekrümmten Boden;
## steht dort Wald, ist es ein Waldstück ([constant PickKind.FOREST]).
func pick(from: Vector3, dir: Vector3, reach: float, individual: bool = true) -> Pick:
	var p: Pick = Pick.new()
	var d: Vector3 = dir.normalized()
	if individual:
		var hit: ForestLayout.Hit = layout.ray_tree(from, d, reach, clearing.is_standing)
		if hit.tree >= 0:
			p.kind = PickKind.TREE
			p.tree = hit.tree
			p.point = hit.point
			p.distance = hit.distance
			return p
	var t: float = ground_hit_distance(from, d)
	if t < 0.0 or t > reach:
		return p
	p.point = from + d * t
	p.distance = t
	var flat: Vector2 = Vector2(p.point.x, p.point.z)
	if individual and flat.length() < layout.radius_max:
		var near: int = layout.nearest_tree(p.point, GROUND_SNAP, clearing.is_standing)
		if near >= 0:
			p.kind = PickKind.TREE
			p.tree = near
		else:
			p.kind = PickKind.GROUND
		return p
	p.kind = PickKind.FOREST if is_forest_at(flat) else PickKind.GROUND
	return p


## Abstand entlang des Strahls bis zum Boden auf der Erdkugel (−1 ohne Treffer). In
## 64-Bit-Skalaren gerechnet, damit es auch aus 400 km Höhe genau ist.
static func ground_hit_distance(from: Vector3, dir: Vector3) -> float:
	var ox: float = from.x
	var oy: float = from.y
	var oz: float = from.z
	var dx: float = dir.x
	var dy: float = dir.y
	var dz: float = dir.z
	var b: float = ox * dx + (oy + EARTH_RADIUS) * dy + oz * dz
	var c: float = ox * ox + oz * oz + oy * oy + 2.0 * oy * EARTH_RADIUS
	var disc: float = b * b - c
	if disc < 0.0:
		return -1.0
	var t: float = -b - sqrt(disc)
	return t if t >= 0.0 else -1.0


## true, wenn am Bodenpunkt noch Wald steht (Muster, aktueller Fortschritt).
func is_forest_at(flat: Vector2) -> bool:
	return pattern.effective_radius(flat) >= clear_radius


## Macht [param tree] zum nächsten Baum, der fällt (angeklickt), und schreibt die
## betroffenen Chunks neu.
func promote(tree: int) -> void:
	var touched: PackedInt32Array = clearing.promote(tree)
	for c: int in touched:
		_write_chunk(c)
	if not touched.is_empty():
		_near_felled = -1
		_update_counts()


## Position für die schwebende Zahl eines Baums (über der Krone).
func feedback_position(tree: int) -> Vector3:
	return layout.crown_top(tree)


## Größter Radius (m), in dem man zwischen Stümpfen läuft, ohne durch Stämme zu gehen.
func walk_radius() -> float:
	return maxf(layout.edge_distance(clearing.felled_count) - 1.2, CLEARING_RADIUS - 1.5)


func standing_count() -> int:
	return clearing.standing_count()


func tree_count() -> int:
	return layout.tree_count


## Kachelgröße (m) der Ebene [param level] (0-basiert); 0 außerhalb.
func tile_size(level: int) -> float:
	return TILE_LEVELS[level].x if level >= 0 and level < TILE_LEVELS.size() else 0.0


## Stehende Kacheln der Ebene [param level] (für Tests und Benchmark).
func visible_tiles(level: int) -> int:
	if level < 0 or level >= tiles.size():
		return 0
	var f_eff: float = felled_trees + _start_trees
	var total: int = 0
	for c: int in tiles[level].chunk_count():
		total += tiles[level].visible_count(c, f_eff)
	return total


## Boden folgt der Kamera (waagerecht) und reicht bis zur Fernebene [param far]; die
## Nah-Modelle folgen ebenfalls der Kamera.
func follow_view(eye: Vector3, far: float) -> void:
	if _ground == null:
		return
	var half: float = maxf(GROUND_HALF_MIN, far * 1.05)
	_ground.position = Vector3(eye.x, 0.0, eye.z)
	_ground.scale = Vector3(half, 1.0, half)
	_atmosphere.position = _ground.position
	_atmosphere.scale = _ground.scale
	if eye.distance_to(_near_eye) > 1.0 or _near_felled != clearing.felled_count:
		_refresh_near(eye)


## Stärke des Atmosphären-Saums 0..1 (nur aus dem Weltraum sichtbar).
func set_atmosphere(strength: float) -> void:
	if _atmosphere == null:
		return
	var s: float = clampf(strength, 0.0, 1.0)
	_atmosphere.visible = s > 0.001
	_atmosphere_mat.set_shader_parameter("intensity", s)


## Welt-Feedback ([WorldMood]): Bodenzustand und -farben der Rodung.
func set_mood(mood: WorldMood) -> void:
	if _ground_mat == null or mood == null:
		return
	_ground_mat.set_shader_parameter("ground_state", mood.ground_state)
	_ground_mat.set_shader_parameter("ground_fresh", mood.ground_fresh)
	_ground_mat.set_shader_parameter("ground_old", mood.ground_old)


## Seit dem letzten Aufruf gefällte Bäume (IDs, älteste zuerst; höchstens
## [constant FELLED_MEMORY]) und leert die Liste. Für Fall-Animation und Tiere.
func take_felled() -> PackedInt32Array:
	var out: PackedInt32Array = _fresh_felled
	_fresh_felled = PackedInt32Array()
	return out


## Modell, mit dem Baum [param id] gerade gezeichnet wird (nah: Quaternius, sonst das
## Mittel-Modell), damit die Fall-Animation keinen Formwechsel zeigt.
func fall_mesh(id: int, eye: Vector3) -> Mesh:
	var v: int = layout.variants[id]
	var p: Vector3 = layout.positions[id]
	var near: bool = (
		eye.y < NEAR_RADIUS and Vector2(p.x - eye.x, p.z - eye.z).length() <= NEAR_RADIUS
	)
	if near or v >= _mid_meshes.size():
		return near_mesh(v)
	return _mid_meshes[v]


## Nah-Modell der Baumart [param variant].
func near_mesh(variant: int) -> Mesh:
	return _near_meshes[variant] if variant >= 0 and variant < _near_meshes.size() else null


## Laubfarbe (Instanzfarbe) des Baums [param id].
func leaf_tint(id: int) -> Color:
	return _leaf_tints[id] if id >= 0 and id < _leaf_tints.size() else Color.WHITE


## Drehung und Skalierung der Instanz von Baum [param id] (wie im MultiMesh).
func tree_basis(id: int) -> Basis:
	var s: float = layout.scales[id]
	return Basis(Vector3.UP, layout.yaws[id]).scaled(Vector3(s, layout.height_scale(id), s))


## Halbe Kantenlänge des Bodens (m), für Tests.
func ground_half_size() -> float:
	return _ground.scale.x if _ground != null else 0.0


## Fern-LOD an/aus (Benchmark „ohne LOD“: alle Einzelbäume als Mittel-Modell, alle Kacheln
## als Nah-Gruppe).
func set_lod_enabled(enabled: bool) -> void:
	lod_enabled = enabled
	for mmi: MultiMeshInstance3D in _mid:
		if mmi != null:
			mmi.visibility_range_end = LOD_DISTANCE if enabled else 0.0
	for c: int in _far.size():
		if _far[c] != null:
			_far[c].visible = enabled and _far[c].multimesh.visible_instance_count > 0
	for level: int in tiles.size():
		var t: float = tile_size(level)
		for mmi: MultiMeshInstance3D in _tile_near[level]:
			if mmi != null:
				mmi.visibility_range_end = TILE_NEAR_K * t if enabled else TILE_FAR_K * t
		for mmi: MultiMeshInstance3D in _tile_far[level]:
			if mmi != null:
				mmi.visibility_range_begin = TILE_NEAR_K * t if enabled else TILE_FAR_K * t
	# Nah-Auswahl sofort neu treffen (ohne LOD zeichnen die Chunks alle Bäume selbst).
	_near_felled = -1
	if is_finite(_near_eye.x):
		_refresh_near(_near_eye)


## Theoretische Dreiecke aller stehenden Bäume, wenn alles im Nah-Modell wäre.
func worst_case_triangles() -> int:
	return clearing.standing_count() * near_triangles


# --- Aufbau ------------------------------------------------------------------


func _make_tints(seed_value: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value + 3
	_leaf_tints.resize(layout.tree_count)
	for id: int in layout.tree_count:
		var c: Color = map.leaf_tints[rng.randi() % map.leaf_tints.size()]
		# Einzelne blühende Bäume, nur bei Arten mit `bloom` (nicht Palmen und nicht die
		# kantige Plateau-Krone: pink eingefärbt wirkt sie wie schwebende Kisten).
		var bloom: bool = rng.randf() < 0.035 and map.tree_variants[layout.variants[id]].bloom
		if bloom and not map.bloom_tints.is_empty():
			c = map.bloom_tints[rng.randi() % map.bloom_tints.size()]
		_leaf_tints[id] = c.darkened(rng.randf_range(-0.04, 0.14))


func _build_trees() -> void:
	var vc: int = layout.variant_count
	var mids: Array[Mesh] = []
	var nears: Array[Mesh] = []
	for v: AssetMap.TreeVariant in map.tree_variants:
		mids.append(AssetMeshes.mesh_for(v.mid, map))
		nears.append(AssetMeshes.mesh_for(v.near, map))
	_near_meshes = nears
	_mid_meshes = mids
	var far_mesh: Mesh = AssetMeshes.mesh_for("tree_far", map)
	var stump_meshes: Array[Mesh] = []
	for s: String in map.stumps:
		stump_meshes.append(AssetMeshes.mesh_for(s, map))
	var log_mesh: Mesh = AssetMeshes.mesh_for("log", map)
	near_triangles = AssetMeshes.triangle_count(nears[0])
	far_triangles = AssetMeshes.triangle_count(far_mesh)
	stump_triangles = AssetMeshes.triangle_count(stump_meshes[0])
	var sc: int = stump_meshes.size()
	for c: int in layout.chunk_count():
		var aabb: AABB = layout.chunk_aabb(c)
		var center: Vector3 = layout.chunk_center(c)
		for v: int in vc:
			var n: int = clearing.group_order(c, v).size()
			var mid: MultiMeshInstance3D = null
			if n > 0:
				mid = _make_mmi("Mid%d_%d" % [c, v], mids[v], n, center, aabb)
				mid.visibility_range_end = LOD_DISTANCE
			_mid.append(mid)
		var count: int = layout.chunk_trees[c].size()
		var far: MultiMeshInstance3D = null
		var stump_aabb: AABB = AABB(aabb.position, Vector3(aabb.size.x, 2.0, aabb.size.z))
		if count > 0:
			far = _make_mmi("Far%d" % c, far_mesh, count, center, aabb)
			far.visibility_range_begin = LOD_DISTANCE
			far.visibility_range_end = FAR_RANGE
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_far.append(far)
		var per: Array[int] = []
		per.resize(sc)
		per.fill(0)
		var logs: int = 0
		for id: int in layout.chunk_trees[c]:
			per[_stump_kind(id, sc)] += 1
			if id % LOG_EVERY == 0:
				logs += 1
		for k: int in sc:
			var st: MultiMeshInstance3D = null
			if per[k] > 0:
				st = _make_mmi("Stumps%d_%d" % [c, k], stump_meshes[k], per[k], center, stump_aabb)
				st.visibility_range_end = STUMP_RANGE
				st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_stumps.append(st)
			_stump_ranks.append(PackedInt32Array())
		var lg: MultiMeshInstance3D = null
		if logs > 0:
			lg = _make_mmi("Logs%d" % c, log_mesh, logs, center, stump_aabb.grow(3.0))
			lg.visibility_range_end = STUMP_RANGE
			lg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_logs.append(lg)
		_log_ranks.append(PackedInt32Array())
		_write_chunk(c)
	for v: int in vc:
		var nm: MultiMeshInstance3D = _make_mmi(
			"Near%d" % v, nears[v], NEAR_CAPACITY, Vector3.ZERO, AABB()
		)
		nm.multimesh.visible_instance_count = 0
		nm.visible = false
		_near.append(nm)
		var outer: MultiMeshInstance3D = _make_mmi(
			"NearOuter%d" % v, nears[v], NEAR_CAPACITY, Vector3.ZERO, AABB()
		)
		outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		outer.multimesh.visible_instance_count = 0
		outer.visible = false
		_near_outer.append(outer)
		var proxy: MultiMeshInstance3D = _make_mmi(
			"NearShadow%d" % v, mids[v], NEAR_CAPACITY, Vector3.ZERO, AABB()
		)
		proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		proxy.multimesh.visible_instance_count = 0
		proxy.visible = false
		_near_proxy.append(proxy)


func _stump_kind(id: int, kinds: int) -> int:
	return (id * 7 + 3) % maxi(kinds, 1)


## Schreibt die Instanz-Puffer eines Chunks (Mittel-Modelle je Art, Fern-Modell, Stümpfe,
## Stämme) in Rang-Reihenfolge neu.
func _write_chunk(c: int) -> void:
	var vc: int = layout.variant_count
	var center: Vector3 = layout.chunk_center(c)
	var excluded: Dictionary[int, bool] = {}
	if _near_chunks.has(c):
		for id: int in _near_ids:
			excluded[id] = true
	for v: int in vc:
		var mmi: MultiMeshInstance3D = _mid[c * vc + v]
		if mmi == null:
			continue
		var order: PackedInt32Array = clearing.group_order(c, v)
		if not excluded.is_empty():
			# Nah-Bäume zeichnet das dynamische Nah-MultiMesh; hier nur die übrigen stehenden.
			var kept: PackedInt32Array = PackedInt32Array()
			for id: int in order:
				if clearing.is_standing(id) and not excluded.has(id):
					kept.append(id)
			mmi.multimesh.buffer = _tree_buffer(kept, center, mmi.multimesh.instance_count)
			mmi.multimesh.visible_instance_count = kept.size()
		else:
			mmi.multimesh.buffer = _tree_buffer(order, center, order.size())
	if _far[c] != null:
		var all_order: PackedInt32Array = clearing.tree_order(c)
		_far[c].multimesh.buffer = _tree_buffer(all_order, center, all_order.size())
	var sc: int = map.stumps.size()
	var by_kind: Array[PackedInt32Array] = []
	for _k: int in sc:
		by_kind.append(PackedInt32Array())
	var log_ids: PackedInt32Array = PackedInt32Array()
	for id: int in clearing.stump_order(c):
		by_kind[_stump_kind(id, sc)].append(id)
		if id % LOG_EVERY == 0:
			log_ids.append(id)
	for k: int in sc:
		var st: MultiMeshInstance3D = _stumps[c * sc + k]
		if st == null:
			continue
		st.multimesh.buffer = _stump_buffer(by_kind[k], center, false)
		_stump_ranks[c * sc + k] = _ranks_of(by_kind[k])
	if _logs[c] != null:
		_logs[c].multimesh.buffer = _stump_buffer(log_ids, center, true)
		_log_ranks[c] = _ranks_of(log_ids)


func _ranks_of(ids: PackedInt32Array) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	out.resize(ids.size())
	for i: int in ids.size():
		out[i] = clearing.rank[ids[i]]
	return out


func _tree_buffer(ids: PackedInt32Array, center: Vector3, capacity: int) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(capacity * FLOATS_T)
	var o: int = 0
	for id: int in ids:
		_put(buf, o, tree_basis(id), layout.positions[id] - center, _leaf_tints[id])
		o += FLOATS_T
	return buf


func _stump_buffer(ids: PackedInt32Array, center: Vector3, logs: bool) -> PackedFloat32Array:
	var buf: PackedFloat32Array = PackedFloat32Array()
	buf.resize(ids.size() * FLOATS_T)
	var o: int = 0
	for id: int in ids:
		var s: float = layout.scales[id]
		var yaw: float = layout.yaws[id]
		var p: Vector3 = layout.positions[id] - center
		var b: Basis = Basis(Vector3.UP, yaw).scaled(Vector3(s, s * 0.9, s))
		if logs:
			# Gefällter Stamm liegt neben dem Stumpf, in Fallrichtung.
			var fall: Vector3 = Vector3(cos(yaw), 0.0, sin(yaw))
			p += fall * 2.6 * s
			b = Basis(Vector3.UP, -yaw).scaled(Vector3(s, s * 0.8, s))
		_put(buf, o, b, p, Color.WHITE)
		o += FLOATS_T
	return buf


## Zeilenweise 3x4-Matrix und Custom-Daten (Godot-MultiMesh-Pufferformat).
static func _put(buf: PackedFloat32Array, o: int, b: Basis, p: Vector3, tint: Color) -> void:
	buf[o] = b.x.x
	buf[o + 1] = b.y.x
	buf[o + 2] = b.z.x
	buf[o + 3] = p.x
	buf[o + 4] = b.x.y
	buf[o + 5] = b.y.y
	buf[o + 6] = b.z.y
	buf[o + 7] = p.y
	buf[o + 8] = b.x.z
	buf[o + 9] = b.y.z
	buf[o + 10] = b.z.z
	buf[o + 11] = p.z
	buf[o + 12] = 1.0
	buf[o + 13] = 1.0
	buf[o + 14] = 1.0
	buf[o + 15] = 1.0
	buf[o + 16] = tint.r
	buf[o + 17] = tint.g
	buf[o + 18] = tint.b
	buf[o + 19] = 1.0


func _make_mmi(
	node_name: String, mesh: Mesh, count: int, pos: Vector3, aabb: AABB
) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	if aabb.has_volume():
		mm.custom_aabb = aabb
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.position = pos
	if aabb.has_volume():
		inst.custom_aabb = aabb
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(inst)
	return inst


## Unterholz im Nahbereich: Punkte auf einem gejitterten Gitter, je Chunk und Art nach dem
## Rodungsrang sortiert (stehende vorne).
func _build_undergrowth(seed_value: int) -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = seed_value + 11
	var kinds: int = map.undergrowth.size()
	var weights: PackedFloat32Array = AssetMap.weights_of(map.undergrowth)
	var meshes: Array[Mesh] = []
	for w: AssetMap.Weighted in map.undergrowth:
		meshes.append(AssetMeshes.mesh_for(w.role, map))
	# Je (Chunk, Art) sechs Werte pro Pflanze: Rang, x, z, Drehung, Größe, Farbwert.
	var groups: Array[PackedFloat64Array] = []
	for _g: int in layout.chunk_count() * kinds:
		groups.append(PackedFloat64Array())
	var n: int = ceili(UNDERGROWTH_RADIUS / UNDERGROWTH_SPACING)
	var start_rho: float = pattern.clear_radius(_start_trees)
	for gz: int in range(-n, n + 1):
		for gx: int in range(-n, n + 1):
			var p: Vector2 = (
				Vector2(gx + rng.randf_range(-0.45, 0.45), gz + rng.randf_range(-0.45, 0.45))
				* UNDERGROWTH_SPACING
			)
			var kind: int = AssetMap.pick_weighted(weights, rng.randf())
			var yaw: float = rng.randf() * TAU
			var sc: float = rng.randf_range(0.7, 1.25)
			var shade: float = rng.randf()
			if p.length() > UNDERGROWTH_RADIUS:
				continue
			var eff: float = pattern.effective_radius(p)
			if eff < start_rho:
				continue
			var cell: Vector2i = layout.cell_of(Vector3(p.x, 0.0, p.y))
			if cell.x < 0 or cell.y < 0 or cell.x >= layout.side or cell.y >= layout.side:
				continue
			var g: int = layout.chunk_index(cell.x, cell.y) * kinds + kind
			groups[g].append_array(
				PackedFloat64Array([pattern.felled_at_radius(eff), p.x, p.y, yaw, sc, shade])
			)
	var plant: Color = map.palette.get("plant", Color.WHITE)
	for c: int in layout.chunk_count():
		var center: Vector3 = layout.chunk_center(c)
		var aabb: AABB = layout.chunk_aabb(c)
		var small: AABB = AABB(aabb.position, Vector3(aabb.size.x, 3.0, aabb.size.z))
		for k: int in kinds:
			var data: PackedFloat64Array = groups[c * kinds + k]
			var cnt: int = floori(data.size() / 6.0)
			if cnt == 0:
				_under.append(null)
				_under_ranks.append(PackedFloat64Array())
				continue
			var order: Array[int] = []
			for i: int in cnt:
				order.append(i)
			order.sort_custom(func(a: int, b: int) -> bool: return data[a * 6] > data[b * 6])
			var mmi: MultiMeshInstance3D = _make_mmi(
				"Under%d_%d" % [c, k], meshes[k], cnt, center, small
			)
			mmi.visibility_range_end = UNDERGROWTH_RANGE
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var buf: PackedFloat32Array = PackedFloat32Array()
			buf.resize(cnt * FLOATS_T)
			var asc: PackedFloat64Array = PackedFloat64Array()
			asc.resize(cnt)
			for i: int in cnt:
				var o: int = order[i] * 6
				var s: float = data[o + 4]
				var b: Basis = Basis(Vector3.UP, data[o + 3]).scaled(Vector3(s, s, s))
				var pick_tint: Color = map.leaf_tints[
					int(data[o + 5] * 97.0) % map.leaf_tints.size()
				]
				var tint: Color = plant.lerp(pick_tint, 0.5)
				var pos: Vector3 = Vector3(data[o + 1], 0.0, data[o + 2]) - center
				_put(buf, i * FLOATS_T, b, pos, tint)
				asc[cnt - 1 - i] = data[o]
			mmi.multimesh.buffer = buf
			_under.append(mmi)
			_under_ranks.append(asc)


func _build_tiles(seed_value: int) -> void:
	var clump_near: Mesh = ClumpMeshes.near_clump(map)
	var far_mesh: Mesh = ClumpMeshes.far_clump(map.leaf_tints)
	for level: int in TILE_LEVELS.size():
		var spec: Vector3 = TILE_LEVELS[level]
		var ft: ForestTiles = ForestTiles.new()
		ft.build(spec.x, spec.y, spec.z, pattern, seed_value + 101 * (level + 1))
		tiles.append(ft)
		var t: float = spec.x
		var hy: float = _tile_height(t)
		var nears: Array[MultiMeshInstance3D] = []
		var fars: Array[MultiMeshInstance3D] = []
		for c: int in ft.chunk_count():
			var ids: PackedInt32Array = ft.chunk_tiles[c]
			if ids.is_empty():
				nears.append(null)
				fars.append(null)
				continue
			var center: Vector3 = ft.chunk_center(c)
			var aabb: AABB = ft.chunk_aabb(c, hy * 1.2)
			var buf: PackedFloat32Array = PackedFloat32Array()
			buf.resize(ids.size() * FLOATS_T)
			for i: int in ids.size():
				var id: int = ids[i]
				var sz: float = t * ft.sizes[id]
				var b: Basis = Basis(Vector3.UP, ft.yaws[id]).scaled(
					Vector3(sz, hy * ft.sizes[id], sz)
				)
				var shade: float = ft.shades[id]
				var tint: Color = Color(1.0, 1.0, 1.0).lerp(
					map.leaf_tints[int(shade * 61.0) % map.leaf_tints.size()].lightened(0.35), 0.45
				)
				tint = tint * (0.86 + 0.24 * fposmod(shade * 7.31, 1.0))
				_put(buf, i * FLOATS_T, b, ft.positions[id] - center, tint)
			var nm: MultiMeshInstance3D = _make_mmi(
				"Tiles%d_%d" % [level, c], clump_near, ids.size(), center, aabb
			)
			nm.multimesh.buffer = buf
			nm.visibility_range_end = TILE_NEAR_K * t
			nm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var fm: MultiMeshInstance3D = _make_mmi(
				"TilesFar%d_%d" % [level, c], far_mesh, ids.size(), center, aabb
			)
			fm.multimesh.buffer = buf
			fm.visibility_range_begin = TILE_NEAR_K * t
			fm.visibility_range_end = TILE_FAR_K * t
			fm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			nears.append(nm)
			fars.append(fm)
		_tile_near.append(nears)
		_tile_far.append(fars)


## Überhöhte Kronenhöhe einer Kachel (m): 24-m-Kacheln in echter Höhe, größere mit √.
static func _tile_height(t: float) -> float:
	return TILE_BASE * sqrt(maxf(t, TILE_BASE) / TILE_BASE)


# --- Zustand -----------------------------------------------------------------


func _apply_felled() -> void:
	if layout == null:
		return
	var n: int = clampi(ForestMapping.snapped_floor(felled_trees), 0, layout.tree_count)
	var before: int = clearing.felled_count
	var changed: bool = clearing.set_felled(n)
	if n > before:
		for r: int in range(maxi(before, n - FELLED_MEMORY), n):
			_fresh_felled.append(clearing.tree_by_rank[r])
		if _fresh_felled.size() > FELLED_MEMORY:
			_fresh_felled = _fresh_felled.slice(_fresh_felled.size() - FELLED_MEMORY)
	clear_radius = ForestMapping.clear_radius(
		felled_trees + _start_trees, pattern.seed_value, pattern.target_trees
	)
	_ground_mat.set_shader_parameter("clear_radius", minf(clear_radius, 1e30))
	if changed or _near_felled < 0:
		_update_counts()
	_update_tiles()


func _update_counts() -> void:
	var vc: int = layout.variant_count
	var sc: int = map.stumps.size()
	var kinds: int = map.undergrowth.size()
	var f: int = clearing.felled_count
	var f_eff: float = felled_trees + _start_trees
	for c: int in layout.chunk_count():
		if not _near_chunks.has(c):
			for v: int in vc:
				var mmi: MultiMeshInstance3D = _mid[c * vc + v]
				if mmi != null:
					var cnt: int = clearing.visible_in_group(c, v)
					mmi.multimesh.visible_instance_count = cnt
					mmi.visible = cnt > 0
		if _far[c] != null:
			var vt: int = clearing.visible_trees(c)
			_far[c].multimesh.visible_instance_count = vt
			_far[c].visible = vt > 0 and lod_enabled
		for k: int in sc:
			var st: MultiMeshInstance3D = _stumps[c * sc + k]
			if st != null:
				var cnt: int = _stump_ranks[c * sc + k].bsearch(f, true)
				st.multimesh.visible_instance_count = cnt
				st.visible = cnt > 0
		if _logs[c] != null:
			var lc: int = _log_ranks[c].bsearch(f, true)
			_logs[c].multimesh.visible_instance_count = lc
			_logs[c].visible = lc > 0
		for k: int in kinds:
			var um: MultiMeshInstance3D = _under[c * kinds + k]
			if um != null:
				var asc: PackedFloat64Array = _under_ranks[c * kinds + k]
				var uc: int = asc.size() - asc.bsearch(f_eff, true)
				um.multimesh.visible_instance_count = uc
				um.visible = uc > 0


func _update_tiles() -> void:
	var f_eff: float = felled_trees + _start_trees
	for level: int in tiles.size():
		var ft: ForestTiles = tiles[level]
		for c: int in ft.chunk_count():
			var nm: MultiMeshInstance3D = _tile_near[level][c]
			if nm == null:
				continue
			var fm: MultiMeshInstance3D = _tile_far[level][c]
			var cnt: int = ft.visible_count(c, f_eff)
			nm.multimesh.visible_instance_count = cnt
			fm.multimesh.visible_instance_count = cnt
			nm.visible = cnt > 0
			fm.visible = cnt > 0


## Nah-Modelle: stehende Bäume bis [constant NEAR_RADIUS] um die Kamera zeichnet je Art ein
## eigenes MultiMesh; ihre Chunks zeichnen dafür nur die übrigen Bäume.
func _refresh_near(eye: Vector3) -> void:
	_near_eye = eye
	_near_felled = clearing.felled_count
	var ids: PackedInt32Array = PackedInt32Array()
	if eye.y < NEAR_RADIUS and lod_enabled:
		var cell: Vector2i = layout.cell_of(eye)
		var reach: int = ceili(NEAR_RADIUS / layout.spacing) + 1
		var r2: float = NEAR_RADIUS * NEAR_RADIUS
		for dz: int in range(-reach, reach + 1):
			for dx: int in range(-reach, reach + 1):
				var gx: int = cell.x + dx
				var gz: int = cell.y + dz
				if gx < 0 or gz < 0 or gx >= layout.side or gz >= layout.side:
					continue
				var id: int = layout.cell_tree[gz * layout.side + gx]
				if id < 0 or not clearing.is_standing(id):
					continue
				var p: Vector3 = layout.positions[id]
				if Vector2(p.x - eye.x, p.z - eye.z).length_squared() <= r2:
					ids.append(id)
					if ids.size() >= NEAR_CAPACITY:
						break
	var old_chunks: Dictionary[int, bool] = _near_chunks.duplicate()
	_near_ids = ids
	_near_chunks.clear()
	for id: int in ids:
		_near_chunks[layout.chunk_of[id]] = true
	for c: int in old_chunks.keys():
		if not _near_chunks.has(c):
			_write_chunk(c)
	for c: int in _near_chunks.keys():
		_write_chunk(c)
	var vc: int = layout.variant_count
	var box: AABB = AABB(eye - Vector3(NEAR_RADIUS + 8.0, eye.y, NEAR_RADIUS + 8.0), Vector3.ZERO)
	box.size = Vector3(2.0 * NEAR_RADIUS + 16.0, 60.0, 2.0 * NEAR_RADIUS + 16.0)
	var s2: float = NEAR_SHADOW_RADIUS * NEAR_SHADOW_RADIUS
	for v: int in vc:
		var inner: PackedInt32Array = PackedInt32Array()
		var outer: PackedInt32Array = PackedInt32Array()
		for id: int in ids:
			if layout.variants[id] != v:
				continue
			var p: Vector3 = layout.positions[id]
			if Vector2(p.x - eye.x, p.z - eye.z).length_squared() <= s2:
				inner.append(id)
			else:
				outer.append(id)
		_fill_near(_near[v], inner, box)
		_fill_near(_near_outer[v], outer, box)
		_fill_near(_near_proxy[v], outer, box)
	_update_counts()


func _fill_near(mmi: MultiMeshInstance3D, ids: PackedInt32Array, box: AABB) -> void:
	mmi.multimesh.buffer = _tree_buffer(ids, Vector3.ZERO, NEAR_CAPACITY)
	mmi.multimesh.visible_instance_count = ids.size()
	mmi.visible = not ids.is_empty()
	mmi.custom_aabb = box


func _build_ground() -> void:
	var ground: MeshInstance3D = MeshInstance3D.new()
	ground.name = "Ground"
	var plane: ArrayMesh = polar_disc(GROUND_SEGMENTS, GROUND_RINGS, GROUND_INNER)
	ground.mesh = plane
	ground.scale = Vector3(GROUND_HALF_MIN, 1.0, GROUND_HALF_MIN)
	# Die Erdkrümmung senkt den Rand ab; die AABB bleibt großzügig, damit nichts verschwindet.
	ground.extra_cull_margin = 16384.0
	_ground_mat = ShaderMaterial.new()
	_ground_mat.shader = load(GROUND_SHADER_PATH) as Shader
	var params: Dictionary = pattern.shader_params()
	for key: String in params.keys():
		_ground_mat.set_shader_parameter(key, params[key])
	_ground_mat.set_shader_parameter("trees_radius", FOREST_RADIUS)
	_ground_mat.set_shader_parameter("earth_radius", EARTH_RADIUS)
	ground.material_override = _ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	_ground = ground
	_atmosphere = MeshInstance3D.new()
	_atmosphere.name = "Atmosphere"
	_atmosphere.mesh = plane
	_atmosphere_mat = ShaderMaterial.new()
	_atmosphere_mat.shader = load(ATMOSPHERE_SHADER_PATH) as Shader
	_atmosphere.material_override = _atmosphere_mat
	_atmosphere.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_atmosphere.extra_cull_margin = 16384.0
	_atmosphere.visible = false
	add_child(_atmosphere)


## Kreisscheibe mit Radius 1 in der Ebene y = 0 (Normale +Y): Mittelpunkt, dann
## [param rings] Ringe von [param inner] bis 1 mit geometrisch wachsendem Abstand.
static func polar_disc(segments: int, rings: int, inner: float) -> ArrayMesh:
	var n: int = maxi(segments, 3)
	var m: int = maxi(rings, 1)
	var verts: PackedVector3Array = PackedVector3Array([Vector3.ZERO])
	var q: float = pow(1.0 / clampf(inner, 1e-9, 1.0), 1.0 / float(maxi(m - 1, 1)))
	for k: int in m:
		var r: float = 1.0 if k == m - 1 else inner * pow(q, float(k))
		for i: int in n:
			var a: float = TAU * float(i) / float(n)
			verts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
	var idx: PackedInt32Array = PackedInt32Array()
	for i: int in n:
		idx.append_array(PackedInt32Array([0, 1 + i, 1 + (i + 1) % n]))
	for k: int in m - 1:
		var a0: int = 1 + k * n
		var b0: int = a0 + n
		for i: int in n:
			var j: int = (i + 1) % n
			idx.append_array(PackedInt32Array([a0 + i, b0 + i, a0 + j, b0 + i, b0 + j, a0 + j]))
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(verts.size())
	normals.fill(Vector3.UP)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
