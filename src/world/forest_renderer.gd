class_name ForestRenderer
extends Node3D
## Rendert den Wald um die Kamera (Plan 3.4; seit M5.5 Teil 1 frei begehbar, Konzept 1.3)
## mit den Modellen der Asset-Schicht ([AssetMap], [AssetMeshes]). Die Welt ist
## maßstabsgetreu; was gerodet ist, entscheidet überall dasselbe [ClearingPattern] (reine
## Funktion von gefällt und seed, Fischgräte vom Ursprung nach außen).
##
## Ebenen (jede mit eigener Sichtweite über visibility_range):
## - **Einzelbäume** ([ForestStreamer], Kind-Node): Chunks im Umkreis von bis zu 360 m um
##   die Kamera, 1 Instanz = 1 Baum bei realer Dichte.
## - **Baumgruppen-Kacheln** ([ForestTiles]): drei Ebenen mit Kachelgrößen 24 m … 311 m in
##   quadratischen Blöcken um die Kamera bis 17 km; jede Ebene spart innen ein Loch für die
##   nächstfeinere aus (innen beginnt die erste Ebene am Einzelbaum-Radius). Nah eine Gruppe
##   aus Paket-Kronen, fern ein gewellter Kronendach-Hügel; die Höhe wird mit der
##   Kachelgröße übertrieben (Diorama-Look).
## - **Boden-Shader** als Kronendach-Impostor bis zum Horizont: Kronen-Muster über alle
##   Größenordnungen, Rodungsfläche mit Stümpfen und Feldern, dunkle Kante am Waldrand,
##   stilisierter Amazonas-Umriss mit Flüssen, Savanne, Anden und Atlantik. Er bekommt den
##   Render-Ursprung ([WorldOrigin]) als Uniform und rechnet in Weltkoordinaten.
## - **Gelände** (M5.5 Teil 2, [Terrain]): der Boden ist eine Geometrie-Clipmap
##   ([TerrainClipmap]) mit der Höhe aus dem Shader, dahinter das flache Polar-Netz; Bäume,
##   Stümpfe, Steine und Kacheln sitzen auf der Geländehöhe. Dazu der Wasserspiegel
##   ([WaterSurface]) und Grasbüschel um die Kamera ([GrassField]).
##
## Alle Positionen sind lokal zum Render-Ursprung; [method shift_origin] verschiebt alles.

## Ergebnis eines Picking-Strahls. FOREST = ein Waldstück (aus der Höhe, Plan 3.4).
enum PickKind { NONE, TREE, GROUND, FOREST }

const LAYOUT_SEED: int = 20261128
## Kachel-Ebenen: Kantenlänge und äußerer Radius (m); innen schließt die feinere Ebene an.
## Kompakte Welt (M5.5b Teil 3): Das Konzessionsgebiet ist höchstens ~2,6 km breit, die
## 311-m-Ebene bis 17 km entfällt.
const TILE_LEVELS: Array[Vector2] = [
	Vector2(24.0, 1300.0),
	Vector2(86.4, 4680.0),
]
## Kachel-Ebene 0 entspricht 24 m; höhere Ebenen werden mit √(Größe) überhöht.
const TILE_BASE: float = 24.0
## Sichtweiten der Kacheln als Vielfaches der Kachelgröße (nah / fern).
const TILE_NEAR_K: float = 14.0
const TILE_FAR_K: float = 72.0
## Kacheln am Lochrand neu filtern, wenn sich die Kamera so viele Kachelgrößen bewegt hat.
const TILE_REFILTER: float = 1.0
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
## Höchstens so viele fertig berechnete Kachel-Blöcke übernimmt der Hauptthread je Bild.
const TILE_APPLY_PER_FRAME: int = 3
## Zeitbudget (µs) je Bild für das Neu-Filtern der Kachel-Blöcke (Perf-Runde, Standbilder beim
## Hochfliegen und bei schneller Fahrt: früher alle Blöcke in einem Bild, bis zu 80 ms).
const TILE_FILTER_APPLY: int = 2
## Gleichzeitig laufende Filteraufträge.
const TILE_FILTER_JOBS: int = 6
## Loch-Radius der Kacheln (Einzelbaum-Radius) löst erst bei dieser relativen Änderung ein
## Neu-Filtern aus: beim Steigen (Radius wächst, Überlappung ist harmlos) und beim Sinken
## (Radius schrumpft, sonst Lücke) verschieden.
const TILE_INNER_GROW: float = 1.08
const TILE_INNER_SHRINK: float = 0.97

const GROUND_SHADER_PATH: String = "res://src/world/shaders/forest_ground.gdshader"

var pattern: ClearingPattern
var terrain: Terrain
## Konzessionsgebiet (Konzernstatistik, Rotationen, Nachwuchs; M5.5b Teil 3).
var conc: Concession
var cells: ForestCells
var map: AssetMap
var origin: WorldOrigin
var hand: HandFelled
var streamer: ForestStreamer
var tiles: Array[ForestTiles] = []
var lod_enabled: bool = true
## Stand der Front fürs Muster (C in Ä, ohne Start-Lichtung und Hand-Fällungen).
var felled_trees: float = 0.0
## Fall-Welle (M5.5 Teil 4, [FallWave]): Fenster (Bäume) und Rate (Bäume/s); 0 = Sprung.
var fall_window: float = 0.0
var fall_rate: float = 0.0
## Rodungsradius der Erstrodung (Urwaldgrenze) für den Boden (m), inkl. Start-Lichtung.
var clear_radius: float = 0.0
## Radius der laufenden Front (m): in der Erstrodung = [member clear_radius], danach die Front
## der Folgerotation im Nachwuchs (Crews, Tiere, Platz vor der Front).
var front_radius: float = 0.0

var _tile_grids: Array[StreamGrid] = []
var _tile_views: Array[Dictionary] = []  # je Ebene: Vector2i -> TileView
var _tile_free: Array[Array] = []  # je Ebene: freie TileViews
var _tile_near_mesh: Mesh
var _tile_far_mesh: Mesh
var _tile_cam: Vector2 = Vector2(INF, INF)
var _tile_inner0: float = -1.0
## Blöcke, die neu gefiltert werden müssen (nächste zuerst, begrenzt durch das Zeitbudget).
var _tile_stale: Dictionary[TileView, int] = {}
## Laufende Filteraufträge je Block: [Task-ID, Ergebnis-Halter, Schlüssel, Block].
var _filter_jobs: Dictionary[TileView, Array] = {}
## Block-Inhalte entstehen im WorkerThreadPool (M5.5 Teil 6: die Kachel-Prüfung gegen Wasser,
## Steilhang und Flüsse kostete im Gebirge bis ~40 ms je Block auf dem Hauptthread).
## Schlüssel "Ebene|x|z" -> [Task-ID, Ebene, Block-Schlüssel, Ergebnis-Array].
var _tile_tasks: Dictionary[String, Array] = {}
var _cam_wx: float = 0.0
var _cam_wz: float = 0.0
var _ground_mat: ShaderMaterial
var _ground: MeshInstance3D
var _clipmap: TerrainClipmap
var _water: WaterSurface
var _grass: GrassField
## Gischt und Nebel am Fuß der Wasserfälle (Paket Q, H5).
var _mist: WaterfallMist
## Nebenfluss mit Wasserfall-Set (Paket W2).
var _jungle_water: JungleWater
var _map_streams: MapStreams
var _falls: WaterfallSheets
## Dschungel-Deko: Karstnadeln, Felsen, Riesenbäume, Lianen, Tiere (Paket W2).
var _jungle_props: JunglePropsView
var _built: bool = false


## Eine geladene Kachel-Gruppe (Block) mit Nah- und Fern-MultiMesh.
class TileView:
	extends RefCounted
	var key: Vector2i = Vector2i.ZERO
	var block: ForestTiles.Block
	var near: MultiMeshInstance3D
	var far: MultiMeshInstance3D
	## Geschriebene Ränge (absteigend) nach dem Loch-Filter, je Nah- und Fern-MultiMesh. Ob eine
	## Kachel als Nah-Gruppe oder als Kronendach-Hügel gezeichnet wird, entscheidet ihr eigener
	## Abstand (nicht der des Blocks: ein Block ist bis 5 km groß).
	var ranks: PackedFloat64Array = PackedFloat64Array()
	var ranks_far: PackedFloat64Array = PackedFloat64Array()
	## Geschriebene Kacheln (Indizes im Block), gleiche Reihenfolge wie die Ränge.
	var ids_near: PackedInt32Array = PackedInt32Array()
	var ids_far: PackedInt32Array = PackedInt32Array()
	## Kamera (Welt) beim letzten Filtern; INF = ungefiltert voll geschrieben.
	var filtered_at: Vector2 = Vector2(INF, INF)
	var filtered: bool = false
	## Shader-Werte der Fall-Welle gesetzt (Kacheln sinken ein).
	var wave_on: bool = false


## Ergebnis von [method pick].
class Pick:
	extends RefCounted
	var kind: PickKind = PickKind.NONE
	## Getroffener Baum bei [constant PickKind.TREE], sonst null.
	var tree: ForestCells.TreeInfo = null
	## Treffpunkt (lokal).
	var point: Vector3 = Vector3.ZERO
	var distance: float = INF


func _ready() -> void:
	if not _built:
		build()


## Einzelbaum-Gitter für die Asset-Schicht (Baumarten und Unterholz aus [param p_map],
## Klassen aus der Konzession [param p_conc]; ohne Konzession die Standard-Konzession).
static func make_cells(
	p_map: AssetMap, seed_value: int = LAYOUT_SEED, p_conc: Concession = null
) -> ForestCells:
	var k: Concession = p_conc if p_conc != null else default_concession()
	var specs: Array[Vector3] = []
	var trunks: PackedFloat32Array = PackedFloat32Array()
	var classes: PackedStringArray = PackedStringArray()
	for v: AssetMap.TreeVariant in p_map.tree_variants:
		specs.append(Vector3(v.weight, v.stretch_min, v.stretch_max))
		trunks.append(v.trunk)
		classes.append(v.tree_class)
	var made: ForestCells = ForestCells.new(
		ClearingPattern.shared(seed_value, k.pattern_target()),
		seed_value,
		specs,
		AssetMap.weights_of(p_map.undergrowth),
		Terrain.shared(seed_value)
	)
	made.trunk_factors = trunks
	made.concession = k
	made.bind_classes(classes)
	return made


## Konzession aus den Spieldaten (balance.json), falls die Welt keine übergibt (Tests).
static func default_concession() -> Concession:
	return Concession.from_defs(Defs.load_file())


## Baut Muster, Streamer, Kachel-Ebenen und Boden (einmalig; [method _ready] ruft es auf).
## [param p_origin] und [param p_hand] teilt die Welt mit Spieler und Fällen.
func build(
	p_origin: WorldOrigin = null,
	p_hand: HandFelled = null,
	seed_value: int = LAYOUT_SEED,
	p_conc: Concession = null
) -> void:
	if _built:
		return
	_built = true
	map = AssetMap.shared()
	conc = p_conc if p_conc != null else default_concession()
	pattern = ClearingPattern.shared(seed_value, conc.pattern_target())
	terrain = Terrain.shared(seed_value)
	# Wasserfälle und Sperrflächen vor den Worker-Threads berechnen (statische Zwischenspeicher).
	Waterfalls.of(terrain)
	SiteKeepout.boxes()
	cells = make_cells(map, seed_value, conc)
	origin = p_origin if p_origin != null else WorldOrigin.new()
	hand = p_hand if p_hand != null else HandFelled.new()
	streamer = ForestStreamer.new()
	streamer.name = "Streamer"
	streamer.conc = conc
	streamer.build(cells, origin, hand)
	add_child(streamer)
	_build_ground()
	_tile_near_mesh = ClumpMeshes.near_clump(map)
	_tile_far_mesh = ClumpMeshes.far_clump(map)
	for level: int in TILE_LEVELS.size():
		var spec: Vector2 = TILE_LEVELS[level]
		tiles.append(ForestTiles.new(spec.x, pattern, seed_value + 101 * (level + 1), terrain))
		_tile_grids.append(StreamGrid.new(tiles[level].block_size(), 0.5))
		_tile_views.append({})
		_tile_free.append([])
	_apply_felled()


## Bäume, die die Start-Lichtung ausmacht.
func start_trees() -> float:
	return cells.start_trees


## Setzt den Rodungszustand: [param pattern_felled] = Stand der Front C fürs Muster (Ä,
## [method GameState.pattern_view]).
## [param win] / [param rate]: Fenster der Fall-Welle ([method FallWave.window]); 0 = Sprung.
func set_felled_trees(pattern_felled: float, win: float = 0.0, rate: float = 0.0) -> void:
	felled_trees = pattern_felled if pattern_felled > 0.0 and is_finite(pattern_felled) else 0.0
	fall_window = win if win > 0.0 and is_finite(win) else 0.0
	fall_rate = rate if fall_window > 0.0 else 0.0
	_apply_felled()


## Fall-Welle für das Bild (jedes Bild): [param pattern_disp] = für die Anzeige geglättetes
## „gefällt“ fürs Muster. Einzelbäume kippen, Kacheln sinken ein.
func update_wave(pattern_disp: float) -> void:
	if streamer == null:
		return
	var f: float = conc.original_threshold(pattern_disp) + cells.start_trees
	streamer.update_wave(f)
	var w: float = fall_window
	for level: int in _tile_views.size():
		for view: TileView in _tile_views[level].values():
			var on: bool = (
				w > 0.0
				and (
					FallWave.has_falling(view.ranks, f, w)
					or FallWave.has_falling(view.ranks_far, f, w)
				)
			)
			if not on and not view.wave_on:
				continue
			view.wave_on = on
			var style: float = float(streamer.wave_style)
			for pair: Array in [[view.near, view.ranks], [view.far, view.ranks_far]]:
				var mmi: MultiMeshInstance3D = pair[0]
				var desc: PackedFloat64Array = pair[1]
				var p: Vector2 = FallWave.params(desc, f, w) if on else Vector2.ZERO
				AssetMeshes.apply_fall(mmi, Vector4(p.x, p.y, style, 1.0))


## Rang-Schwelle des Urwalds inkl. Start-Lichtung (Einzelbäume, Kacheln).
func felled_eff() -> float:
	return conc.original_threshold(felled_trees) + cells.start_trees


## Strahl (lokal) gegen den Wald. [param individual] = true: erst Kronen und Stämme der
## Einzelbäume, sonst der Boden. false (aus der Höhe): Der Strahl trifft den gekrümmten
## Boden; steht dort Wald, ist es ein Waldstück ([constant PickKind.FOREST]).
func pick(from: Vector3, dir: Vector3, reach: float, individual: bool = true) -> Pick:
	var p: Pick = Pick.new()
	var d: Vector3 = dir.normalized()
	if individual:
		var hit: ForestCells.Hit = streamer.pick(from, d, reach)
		if hit.tree != null:
			p.kind = PickKind.TREE
			p.tree = hit.tree
			p.point = hit.point
			p.distance = hit.distance
			return p
	var t: float = (
		terrain.ray_hit(origin.x, origin.z, from, d, reach)
		if individual
		else ground_hit_distance(from, d)
	)
	if t < 0.0 or t > reach:
		return p
	p.point = from + d * t
	p.distance = t
	var wx: float = origin.world_x(p.point)
	var wz: float = origin.world_z(p.point)
	p.kind = PickKind.FOREST if not individual and is_forest_at(wx, wz) else PickKind.GROUND
	return p


## Abstand entlang des Strahls bis zum Boden auf der Erdkugel unter dem Strahl-Ursprung (−1
## ohne Treffer). In 64-Bit-Skalaren gerechnet, damit es auch aus 400 km Höhe genau ist.
static func ground_hit_distance(from: Vector3, dir: Vector3) -> float:
	var oy: float = from.y
	var dx: float = dir.x
	var dy: float = dir.y
	var dz: float = dir.z
	var b: float = (oy + EARTH_RADIUS) * dy
	var c: float = oy * oy + 2.0 * oy * EARTH_RADIUS
	var a: float = dx * dx + dy * dy + dz * dz
	var disc: float = b * b - a * c
	if disc < 0.0 or a <= 0.0:
		return -1.0
	var t: float = (-b - sqrt(disc)) / a
	return t if t >= 0.0 else -1.0


## Geländehöhe (m) unter der lokalen Position [param local].
func ground_y(local: Vector3) -> float:
	return terrain.height(origin.world_x(local), origin.world_z(local))


## true, wenn am Weltpunkt (wx, wz) Wald steht (Urwald vor der Front oder hiebsreifer
## Nachwuchs; Muster, aktueller Fortschritt).
func is_forest_at(wx: float, wz: float) -> bool:
	var p: Vector2 = Vector2(wx, wz)
	if not pattern.is_forest_land(p):
		return false
	if pattern.effective_radius(p) >= clear_radius:
		return true
	return conc.is_standing(pattern.rank(p) - cells.start_trees, felled_trees)


## Kachelgröße (m) der Ebene [param level] (0-basiert); 0 außerhalb.
func tile_size(level: int) -> float:
	return TILE_LEVELS[level].x if level >= 0 and level < TILE_LEVELS.size() else 0.0


## Stehende (gezeichnete) Kacheln der Ebene [param level] (für Tests und Benchmark).
func visible_tiles(level: int) -> int:
	if level < 0 or level >= _tile_views.size():
		return 0
	var total: int = 0
	for view: TileView in _tile_views[level].values():
		total += view.near.multimesh.visible_instance_count if view.near.visible else 0
		total += view.far.multimesh.visible_instance_count if view.far.visible else 0
	return total


## Stehende Einzelbäume in geladenen Chunks.
func standing_count() -> int:
	return streamer.standing_count()


func tree_count() -> int:
	return streamer.tree_count()


## Boden, Einzelbäume und Kacheln folgen der Kamera ([param eye] lokal); [param far] =
## Fernebene, [param height] = Augenhöhe über Grund.
func follow_view(eye: Vector3, far: float, height: float) -> void:
	if _ground == null:
		return
	var half: float = maxf(GROUND_HALF_MIN, far * 1.05)
	_ground.position = Vector3(eye.x, 0.0, eye.z)
	_ground.scale = Vector3(half, 1.0, half)
	var t0: int = FrameProf.begin()
	_clipmap.follow(eye)
	FrameProf.end("clipmap", t0)
	t0 = FrameProf.begin()
	_water.follow(eye, far, height, origin)
	FrameProf.end("water", t0)
	t0 = FrameProf.begin()
	_grass.follow(eye, height, origin)
	FrameProf.end("grass", t0)
	t0 = FrameProf.begin()
	_mist.follow(origin)
	_jungle_water.follow(origin)
	_map_streams.follow(origin)
	_falls.follow(origin)
	_jungle_props.follow(eye, origin, get_process_delta_time())
	FrameProf.end("jungle", t0)
	_cam_wx = origin.world_x(eye)
	_cam_wz = origin.world_z(eye)
	t0 = FrameProf.begin()
	streamer.follow(eye, height)
	FrameProf.end("streamer", t0)
	_ground_mat.set_shader_parameter("trees_radius", streamer.radius)
	_ground_mat.set_shader_parameter("world_origin", Vector2(origin.x, origin.z))
	_ground_mat.set_shader_parameter("clip_outer", _clipmap.covered_square())
	t0 = FrameProf.begin()
	_follow_tiles()
	FrameProf.end("tiles", t0)


## Baut alles im Umkreis sofort (Start, Teleport, Screenshots).
func flush() -> void:
	streamer.flush()
	_tile_cam = Vector2(INF, INF)
	_follow_tiles()
	_collect_tiles(1 << 30)
	_filter_stale(true)


## Noch ausstehende Kachel-Blöcke (Tests).
func pending_tile_blocks() -> int:
	return _tile_tasks.size()


## Der Render-Ursprung wurde um [param delta] verlagert.
func shift_origin(delta: Vector3) -> void:
	streamer.shift_origin(delta)
	for level: int in _tile_views.size():
		for view: TileView in _tile_views[level].values():
			_place_tile(level, view)
	if _ground != null:
		_ground.position -= delta
		_ground_mat.set_shader_parameter("world_origin", Vector2(origin.x, origin.z))
		_clipmap.follow(_ground.position)


## Entlädt alle Einzelbaum-Chunks und Kacheln (Teleport).
func clear_all() -> void:
	streamer.clear_all()
	for level: int in _tile_views.size():
		for key: Vector2i in _tile_views[level].keys():
			_unload_tile(level, key)
		_tile_grids[level].clear()
	_tile_cam = Vector2(INF, INF)


## Material des Bodens (Wolkenschatten und Erdrand-Dunst setzt [SkyShells]).
func ground_material() -> ShaderMaterial:
	return _ground_mat


## Dunst vor der Fernebene (Paket W3): Anfang/Ende (m) und Horizontfarbe des Himmels.
func set_haze(range_m: Vector2, color: Color) -> void:
	if _ground_mat == null:
		return
	_ground_mat.set_shader_parameter("far_haze", range_m)
	_ground_mat.set_shader_parameter("haze_color", color)


## Welt-Feedback ([WorldMood]): Bodenzustand und -farben der Rodung.
func set_mood(mood: WorldMood) -> void:
	if _ground_mat == null or mood == null:
		return
	_ground_mat.set_shader_parameter("ground_state", mood.ground_state)
	_ground_mat.set_shader_parameter("ground_fresh", mood.ground_fresh)
	_ground_mat.set_shader_parameter("ground_old", mood.ground_old)
	_water.set_mood(mood)
	_map_streams.set_mood(mood)
	if _jungle_water.water_material() != null:
		_jungle_water.water_material().set_shader_parameter("mud", mood.ground_state)
	_grass.set_mood(mood)


## Halbe Kantenlänge des Bodens (m), für Tests.
func ground_half_size() -> float:
	return _ground.scale.x if _ground != null else 0.0


## Clipmap, Wasser und Gras (für Tests und Benchmark).
func clipmap() -> TerrainClipmap:
	return _clipmap


func water() -> WaterSurface:
	return _water


func grass() -> GrassField:
	return _grass


func mist() -> WaterfallMist:
	return _mist


func map_streams() -> MapStreams:
	return _map_streams


func jungle_water() -> JungleWater:
	return _jungle_water


func jungle_props() -> JunglePropsView:
	return _jungle_props


## Fern-LOD an/aus (Benchmark „ohne LOD“: alle Einzelbäume als Mittel-Modell, alle Kacheln
## als Nah-Gruppe).
func set_lod_enabled(enabled: bool) -> void:
	lod_enabled = enabled
	streamer.set_lod_enabled(enabled)
	for level: int in _tile_views.size():
		for view: TileView in _tile_views[level].values():
			_filter_tile(level, view)


## Theoretische Dreiecke aller stehenden Bäume, wenn alles im Nah-Modell wäre.
func worst_case_triangles() -> int:
	return streamer.standing_count() * streamer.near_triangles


## Zeilenweise 3x4-Matrix und Custom-Daten (Godot-MultiMesh-Pufferformat).
static func put(buf: PackedFloat32Array, o: int, b: Basis, p: Vector3, tint: Color) -> void:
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


# --- Zustand -----------------------------------------------------------------------------


func _apply_felled() -> void:
	if streamer == null:
		return
	var f_eff: float = felled_eff()
	streamer.set_felled_eff(f_eff, fall_window, fall_rate)
	if _jungle_props != null:
		_jungle_props.set_felled_eff(streamer.felled_eff)
	streamer.front_eff = conc.phase(felled_trees) + cells.start_trees
	streamer.set_plant_c(felled_trees)
	var start: float = cells.start_trees
	clear_radius = minf(pattern.clear_radius(f_eff), pattern.max_effective_radius * 1.05)
	front_radius = minf(
		pattern.clear_radius(conc.phase(felled_trees) + start), pattern.max_effective_radius
	)
	_ground_mat.set_shader_parameter("clear_radius", minf(clear_radius, 1e30))
	var pb: Vector3 = conc.plant_bounds(felled_trees)
	_ground_mat.set_shader_parameter("plant_keep", _rank_radius(conc.keep, start))
	_ground_mat.set_shader_parameter(
		"plant_radii",
		Vector3(_rank_radius(pb.x, start), _rank_radius(pb.y, start), _rank_radius(pb.z, start))
	)
	for level: int in _tile_views.size():
		for view: TileView in _tile_views[level].values():
			_tile_counts(view)


## Radius des Musters zum relativen Rang [param r] (−1 bleibt −1, „Bereich leer“).
func _rank_radius(r: float, start: float) -> float:
	if r < 0.0:
		return -1.0
	return minf(pattern.clear_radius(r + start), pattern.max_effective_radius * 1.01)


# --- Kacheln -----------------------------------------------------------------------------


## Innerer Radius der Kachel-Ebene [param level] (Loch für die feinere Ebene).
func _tile_inner(level: int) -> float:
	return streamer.radius if level == 0 else TILE_LEVELS[level - 1].y


func _follow_tiles() -> void:
	var cam: Vector2 = Vector2(_cam_wx, _cam_wz)
	var inner0: float = _tile_inner(0)
	var inner_changed: bool = (
		_tile_inner0 < 0.0
		or inner0 > _tile_inner0 * TILE_INNER_GROW
		or inner0 < _tile_inner0 * TILE_INNER_SHRINK
	)
	if inner_changed:
		_tile_inner0 = inner0
	for level: int in tiles.size():
		var t: float = tile_size(level)
		var grid: StreamGrid = _tile_grids[level]
		var moved: bool = cam.distance_to(_tile_cam) > t * TILE_REFILTER * 0.25
		if not moved and not inner_changed:
			continue
		var tg: int = FrameProf.begin()
		var delta: StreamGrid.Delta = grid.update(_cam_wx, _cam_wz, TILE_LEVELS[level].y)
		FrameProf.end("t.gridupd", tg)
		tg = FrameProf.begin()
		for key: Vector2i in delta.unload:
			_unload_tile(level, key)
		for key: Vector2i in delta.loads:
			_load_tile(level, key)
		FrameProf.end("t.loadunload", tg)
		tg = FrameProf.begin()
		for view: TileView in _tile_views[level].values():
			var need: bool = view.filtered_at.distance_to(cam) > t * TILE_REFILTER
			if need or (level == 0 and inner_changed):
				_tile_stale[view] = level
		FrameProf.end("t.scan", tg)
	if cam.distance_to(_tile_cam) > tile_size(0) * TILE_REFILTER * 0.25:
		_tile_cam = cam
	var t0: int = FrameProf.begin()
	_collect_tiles(TILE_APPLY_PER_FRAME)
	FrameProf.end("t.collect", t0)
	t0 = FrameProf.begin()
	_filter_stale()
	FrameProf.end("t.filter", t0)


## Filtert die vorgemerkten Blöcke, nächste zuerst: Die Auswahl und die Puffer entstehen im
## Worker-Thread ([method _filter_compute]), der Hauptthread übernimmt höchstens
## [constant TILE_FILTER_APPLY] fertige Ergebnisse je Bild. [param sync] (Start, Teleport,
## Tests): alle sofort und im Hauptthread.
func _filter_stale(sync: bool = false) -> void:
	_collect_filters(sync)
	if _tile_stale.is_empty():
		return
	var cam: Vector2 = Vector2(_cam_wx, _cam_wz)
	var order: Array = _tile_stale.keys()
	var dist: Dictionary[TileView, float] = {}
	for view: TileView in order:
		var ft: ForestTiles = tiles[_tile_stale[view]]
		dist[view] = (
			Vector2(ft.block_center_x(view.key), ft.block_center_z(view.key)).distance_to(cam)
			+ float(_tile_stale[view]) * 1e6
		)
	order.sort_custom(func(a: TileView, b: TileView) -> bool: return dist[a] < dist[b])
	for view: TileView in order:
		var level: int = _tile_stale[view]
		if view.block == null:
			_tile_stale.erase(view)
			continue
		if sync:
			_tile_stale.erase(view)
			_apply_filter(view, ForestTileFilter.compute(_filter_params(level, view), view.block))
			continue
		if _filter_jobs.has(view) or _filter_jobs.size() >= TILE_FILTER_JOBS:
			continue
		_tile_stale.erase(view)
		var tl: int = FrameProf.begin()
		var par: ForestTileFilter.Params = _filter_params(level, view)
		view.filtered_at = par.cam
		var holder: Array = []
		var id: int = WorkerThreadPool.add_task(ForestTileFilter.task.bind(par, view.block, holder))
		FrameProf.end("t.launch", tl)
		_filter_jobs[view] = [id, holder, view.key, view.block]


func _filter_params(level: int, view: TileView) -> ForestTileFilter.Params:
	var ft: ForestTiles = tiles[level]
	var par: ForestTileFilter.Params = ForestTileFilter.Params.new()
	par.t = ft.tile_size
	par.cam = Vector2(_cam_wx, _cam_wz)
	par.inner = _tile_inner(level) + par.t * 0.5
	par.outer = TILE_LEVELS[level].y
	par.bx = ft.block_center_x(view.key)
	par.bz = ft.block_center_z(view.key)
	par.far_end = TILE_FAR_K * par.t
	par.near_end = TILE_NEAR_K * par.t if lod_enabled else par.far_end
	par.hy = _tile_height(par.t)
	par.tints = map.leaf_tints
	return par


## Übernimmt fertige Filterläufe (höchstens [constant TILE_FILTER_APPLY]; [param all]: alle,
## dann wird gewartet).
func _collect_filters(all: bool) -> void:
	var applied: int = 0
	for view: TileView in _filter_jobs.keys():
		var job: Array = _filter_jobs[view]
		var id: int = job[0]
		if not all and not WorkerThreadPool.is_task_completed(id):
			continue
		if not all and applied >= TILE_FILTER_APPLY:
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		_filter_jobs.erase(view)
		var holder: Array = job[1]
		if holder.is_empty() or view.block == null or view.block != job[3] or view.key != job[2]:
			continue
		var ta: int = FrameProf.begin()
		_apply_filter(view, holder[0] as ForestTileFilter.Result)
		FrameProf.end("t.apply", ta)
		applied += 1


## Lädt einen Block: der Inhalt ([method ForestTiles.block_data]) entsteht im Worker-Thread,
## bis dahin bleibt der Block leer (weit draußen, im Nebel).
func _load_tile(level: int, key: Vector2i) -> void:
	var free: Array = _tile_free[level]
	var view: TileView = free.pop_back() if not free.is_empty() else _new_tile_view(level)
	view.key = key
	view.block = null
	view.ranks = PackedFloat64Array()
	view.ranks_far = PackedFloat64Array()
	view.near.visible = false
	view.far.visible = false
	_tile_views[level][key] = view
	var tk: String = "%d|%d|%d" % [level, key.x, key.y]
	if _tile_tasks.has(tk):
		return
	var holder: Array = []
	var id: int = WorkerThreadPool.add_task(_compute_block.bind(tiles[level], key, holder))
	_tile_tasks[tk] = [id, level, key, holder]


## Läuft im Worker-Thread (ForestTiles, Terrain und Muster sind nur lesend im Spiel).
static func _compute_block(ft: ForestTiles, key: Vector2i, holder: Array) -> void:
	holder.append(ft.block_data(key))


## Übernimmt höchstens [param limit] fertige Blöcke (alle ausstehenden bei sehr großem Wert,
## dann wird auf unfertige gewartet).
func _collect_tiles(limit: int) -> void:
	var done: int = 0
	var wait_all: bool = limit >= (1 << 30)
	for tk: String in _tile_tasks.keys():
		if done >= limit:
			return
		var task: Array = _tile_tasks[tk]
		var id: int = task[0]
		if not wait_all and not WorkerThreadPool.is_task_completed(id):
			continue
		WorkerThreadPool.wait_for_task_completion(id)
		_tile_tasks.erase(tk)
		var level: int = task[1]
		var holder: Array = task[3]
		var view: TileView = _tile_views[level].get(task[2], null) as TileView
		if view == null or view.block != null or holder.is_empty():
			continue
		view.block = holder[0] as ForestTiles.Block
		_fit_tile_aabb(level, view)
		view.filtered_at = Vector2(INF, INF)
		view.filtered = false
		_place_tile(level, view)
		_tile_stale[view] = level
		done += 1


func _exit_tree() -> void:
	for job: Array in _filter_jobs.values():
		WorkerThreadPool.wait_for_task_completion(job[0] as int)
	_filter_jobs.clear()
	for task: Array in _tile_tasks.values():
		WorkerThreadPool.wait_for_task_completion(task[0] as int)
	_tile_tasks.clear()


func _unload_tile(level: int, key: Vector2i) -> void:
	var views: Dictionary = _tile_views[level]
	if not views.has(key):
		return
	var view: TileView = views[key]
	views.erase(key)
	_tile_stale.erase(view)
	view.near.visible = false
	view.far.visible = false
	view.block = null
	_tile_free[level].append(view)


func _new_tile_view(level: int) -> TileView:
	var view: TileView = TileView.new()
	var t: float = tile_size(level)
	var hy: float = _tile_height(t)
	var half: float = tiles[level].block_size() * 0.5 + t
	var aabb: AABB = AABB(Vector3(-half, 0.0, -half), Vector3(2.0 * half, hy * 1.3, 2.0 * half))
	var pre: String = "L%d_%d_" % [level, _tile_views[level].size() + _tile_free[level].size()]
	view.near = _make_tile_mmi(pre + "Tiles", _tile_near_mesh, aabb)
	view.far = _make_tile_mmi(pre + "TilesFar", _tile_far_mesh, aabb)
	return view


## Hüllquader eines Blocks an die Geländehöhen seiner Kacheln anpassen.
func _fit_tile_aabb(level: int, view: TileView) -> void:
	var t: float = tile_size(level)
	var hy: float = _tile_height(t)
	var half: float = tiles[level].block_size() * 0.5 + t
	var lo: float = view.block.y_min - 2.0
	var box: AABB = AABB(
		Vector3(-half, lo, -half), Vector3(2.0 * half, view.block.y_max - lo + hy * 1.3, 2.0 * half)
	)
	for mmi: MultiMeshInstance3D in [view.near, view.far]:
		mmi.custom_aabb = box
		mmi.multimesh.custom_aabb = box


func _make_tile_mmi(node_name: String, mesh: Mesh, aabb: AABB) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 0
	mm.custom_aabb = aabb
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	inst.custom_aabb = aabb
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(inst)
	return inst


func _place_tile(level: int, view: TileView) -> void:
	var ft: ForestTiles = tiles[level]
	var pos: Vector3 = origin.to_local(
		ft.block_center_x(view.key), 0.0, ft.block_center_z(view.key)
	)
	view.near.position = pos
	view.far.position = pos


## Filtert einen Block sofort (Hauptthread): Auswahl, Puffer und Übernahme.
func _filter_tile(level: int, view: TileView) -> void:
	if view.block == null:
		return
	_apply_filter(view, ForestTileFilter.compute(_filter_params(level, view), view.block))


## Schreibt das Ergebnis eines Filterlaufs in die MultiMeshes des Blocks.
func _apply_filter(view: TileView, res: ForestTileFilter.Result) -> void:
	view.filtered_at = res.cam
	view.ranks = _set_tiles(view.near, res.near_buf, res.near_ids.size(), res.near_ranks)
	view.ranks_far = _set_tiles(view.far, res.far_buf, res.far_ids.size(), res.far_ranks)
	view.ids_near = res.near_ids
	view.ids_far = res.far_ids
	view.filtered = res.near_ids.size() + res.far_ids.size() < res.total
	_tile_counts(view)


static func _set_tiles(
	mmi: MultiMeshInstance3D, buf: PackedFloat32Array, n: int, ranks: PackedFloat64Array
) -> PackedFloat64Array:
	if mmi.multimesh.instance_count != n:
		mmi.multimesh.instance_count = n
	if n > 0:
		mmi.multimesh.buffer = buf
	return ranks


func _tile_counts(view: TileView) -> void:
	var f: float = FallWave.count_threshold(felled_eff(), fall_window, fall_rate)
	var cn: int = mini(
		ForestCells.ChunkData._count_at_least(view.ranks, f), view.near.multimesh.instance_count
	)
	var cf: int = mini(
		ForestCells.ChunkData._count_at_least(view.ranks_far, f), view.far.multimesh.instance_count
	)
	view.near.multimesh.visible_instance_count = cn
	view.far.multimesh.visible_instance_count = cf
	view.near.visible = cn > 0
	view.far.visible = cf > 0


## Kleinster waagrechter Abstand (m) einer sichtbaren Baumgruppen-Kachel (Rand, nicht Mitte)
## zur Kamera [param eye] (lokal). Konzept 0c.10: nie innerhalb der Einzelbaum-Reichweite.
func nearest_visible_tile(eye: Vector3) -> float:
	var best: float = INF
	var ex: float = origin.world_x(eye)
	var ez: float = origin.world_z(eye)
	for level: int in _tile_views.size():
		var ft: ForestTiles = tiles[level]
		for view: TileView in _tile_views[level].values():
			if view.block == null:
				continue
			var bx: float = ft.block_center_x(view.key)
			var bz: float = ft.block_center_z(view.key)
			for pair: Array in [[view.near, view.ids_near], [view.far, view.ids_far]]:
				var mmi: MultiMeshInstance3D = pair[0]
				var ids: PackedInt32Array = pair[1]
				if not mmi.visible or mmi.multimesh.mesh == null:
					continue
				# Größter waagrechter Radius des Kachel-Meshes (gedreht), je Einheit Kachelgröße.
				var box: AABB = mmi.multimesh.mesh.get_aabb()
				var rx: float = maxf(absf(box.position.x), absf(box.end.x))
				var rz: float = maxf(absf(box.position.z), absf(box.end.z))
				var unit_r: float = sqrt(rx * rx + rz * rz)
				for j: int in mini(mmi.multimesh.visible_instance_count, ids.size()):
					var i: int = ids[j]
					var half: float = ft.tile_size * view.block.sizes[i] * unit_r
					var dx: float = bx + view.block.local[i].x - ex
					var dz: float = bz + view.block.local[i].z - ez
					best = minf(best, sqrt(dx * dx + dz * dz) - half)
	return best


## Überhöhte Kronenhöhe einer Kachel (m): 24-m-Kacheln in echter Höhe, größere mit √.
static func _tile_height(t: float) -> float:
	return TILE_BASE * sqrt(maxf(t, TILE_BASE) / TILE_BASE)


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
	_ground_mat.set_shader_parameter("trees_radius", ViewEnvelope.TREES_RADIUS)
	_ground_mat.set_shader_parameter("earth_radius", EARTH_RADIUS)
	var colors: Dictionary[String, Color] = Palette.ground_shader_params()
	for key: String in colors.keys():
		_ground_mat.set_shader_parameter(key, colors[key])
	_ground_mat.set_shader_parameter("toon_lit", Palette.GROUND_TOON_LIT)
	_ground_mat.set_shader_parameter("toon_rim", Palette.GROUND_TOON_RIM)
	_ground_mat.set_shader_parameter("col_shore", Palette.SHORE)
	_ground_mat.set_shader_parameter("clip_half_cells", TerrainClipmap.CELLS * 0.5)
	_ground_mat.set_shader_parameter(
		"clip_morph", Vector2(ClipmapMorph.MORPH_FROM, ClipmapMorph.MORPH_TO)
	)
	_ground_mat.set_shader_parameter("ground_luma", load(TerrainLook.LUMA_PATH) as Texture2D)
	TerrainLook.apply(_ground_mat, terrain)
	TerrainLook.apply_masks(_ground_mat, terrain)
	var falls: Dictionary = Waterfalls.shader_params(Waterfalls.of(terrain))
	for key: String in falls.keys():
		_ground_mat.set_shader_parameter(key, falls[key])
	ground.material_override = _ground_mat
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(ground)
	_ground = ground
	_clipmap = TerrainClipmap.new()
	_clipmap.name = "Clipmap"
	add_child(_clipmap)
	_clipmap.build(_ground_mat)
	_water = WaterSurface.new()
	add_child(_water)
	_water.build(terrain)
	_grass = GrassField.new()
	add_child(_grass)
	_grass.build(terrain)
	_mist = WaterfallMist.new()
	add_child(_mist)
	_mist.build(terrain, origin)
	_jungle_water = JungleWater.new()
	add_child(_jungle_water)
	_jungle_water.build(terrain, origin)
	_map_streams = MapStreams.new()
	add_child(_map_streams)
	_map_streams.build(terrain, origin)
	_falls = WaterfallSheets.new()
	add_child(_falls)
	_falls.build(terrain, origin)
	_jungle_props = JunglePropsView.new()
	add_child(_jungle_props)
	_jungle_props.build(
		cells.jungle if cells.jungle != null else JungleProps.new(), cells, map, origin
	)
	_jungle_props.set_felled_eff(streamer.felled_eff)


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
