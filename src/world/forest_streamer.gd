class_name ForestStreamer
extends Node3D
## Einzelbäume um die Kamera (M5.5 Teil 1, Konzept 1.3; früher Teil des [ForestRenderer]).
## - Welt aus [ForestCells] (weltweites Gitter, reine Logik); Chunks à 16 × 16 Zellen werden
##   im Umkreis [member radius] um die Kamera geladen ([StreamGrid] mit Hysterese) und weiter
##   weg wieder entladen. Inhalt und Instanz-Puffer baut der [WorkerThreadPool]; der
##   Hauptthread übernimmt höchstens [constant APPLY_PER_FRAME] fertige Chunks je Bild.
##   [method flush] baut alles sofort (Start, Teleport, Screenshots, Tests).
## - Je Chunk: Mittel-Modell je Baumart (bis [constant ForestFar.SWITCH_DISTANCE]), Stümpfe,
##   Fern-Modell je Fern-Gruppe ([ForestFar]),
##   liegende Stämme und Unterholz; alle Listen nach Rang sortiert, die Rodung setzt nur
##   visible_instance_count (Plan 1.4). Nah ([member near_radius]) eigene Nah-MultiMeshes.
## - Von Hand gefällte Bäume ([HandFelled]) fehlen in den Baum-Puffern, stehen vorne in den
##   Stumpf-Puffern. Lokale Koordinaten relativ zum [WorldOrigin] ([method shift_origin]).
## - Fall-Welle (M5.5 Teil 4, [FallWave], [ForestWave]): gefallene Bäume kippen ein Fenster lang
##   im Shader um. Von Crews bearbeitete Bäume ([member reserved]) zeichnet die Crew selbst.
## - Nachwuchs (M5.5b Teil 3, [Concession]): je Chunk eine Plantagen-Schicht (Modell der
##   Plantagen-Klasse, Mittel und Fern) mit allen Bäumen nach Rang aufsteigend; sichtbar sind die
##   ersten n ohne das Fenster der frisch gerodeten ([method Concession.plant_ranges]), der Wuchs
##   kommt im Shader aus dem Rang ([member plant_c]). Der Urwald folgt [member felled_eff].

const NEAR_RADIUS: float = 28.0
const NEAR_CAPACITY: int = 320
const NEAR_SHADOW_RADIUS: float = 16.0
## Veraltet: Umschaltung Mittel/Fern liegt in [constant ForestFar.SWITCH_DISTANCE].
const LOD_DISTANCE: float = 110.0
const FAR_RANGE: float = 5000.0
const STUMP_RANGE: float = 150.0
const UNDERGROWTH_RANGE: float = 55.0
## Steine (M5.5 Teil 2): Sichtweite (m).
const ROCK_RANGE: float = 170.0
const APPLY_PER_FRAME: int = 2
## Zeitbudget (µs) je Bild für die Übernahme fertiger Chunks (Perf-Runde): der erste Chunk wird
## immer übernommen, weitere nur, solange das Budget reicht.
const APPLY_BUDGET_US: int = 3000
## Zeitbudget (µs) je Bild für das Neuschreiben von Chunks nach Crew-Reservierungen.
const DIRTY_BUDGET_US: int = 3000
## Bewegt sich die Kamera seit der letzten Nah-Auswahl weiter als so viel (m), ist sie schnell
## (Fahrzeug, Flug): die Nah-Auswahl läuft dann höchstens alle [constant NEAR_FAST_GAP_MS].
const NEAR_FAST_DIST: float = 20.0
const NEAR_FAST_GAP_MS: int = 150
## Über dieser Kamerageschwindigkeit (m/s) ruht die Nah-Auswahl.
const NEAR_MAX_SPEED: float = 40.0
## Blickrichtungs-Zuschlag (m) bei der Reihenfolge fertiger Chunks: Chunks voraus kommen zuerst.
const LEAD_BIAS_M: float = 60.0
## Halbe Kronenbreite des breitesten Baums (Urwaldriese, 16,3 m × 1,3), damit der Hüllquader
## eines Chunks keine Krone abschneidet (M5.5b, eigene Bäume).
const CROWN_MARGIN: float = 11.0
## So viele zuletzt gefällte Bäume merkt sich der Streamer für Effekte.
const FELLED_MEMORY: int = 64
## Nah-Auswahl neu treffen, wenn sich die Kamera so weit bewegt hat (m). Jede Neuwahl schreibt die
## Mittel-Puffer der betroffenen Chunks neu (Paket P: bei 1 m rund 3 ms je Bild beim Laufen).
const NEAR_REFRESH_STEP: float = 2.5
## Lade-Mengen erst neu rechnen, wenn sich die Kamera so weit bewegt hat (m).
const GRID_STEP: float = 4.0
## 12 Transform + 4 Farbe (weiß) + 4 Custom (Tönung), siehe [ForestRenderer].
const FLOATS_T: int = 20
## Mehr frisch gefällte Bäume auf einmal gelten als Sprung (Laden, Offline, Debug).
const JUMP_TREES: float = 5000.0
## Umkreis (m) um eine Brandrodungs-Stelle, in dem die Welle verkohlt statt kippt.
const CHAR_RADIUS: float = 140.0

var cells: ForestCells
var map: AssetMap
var origin: WorldOrigin
var hand: HandFelled
var grid: StreamGrid
## Einzelbaum-Radius (m), folgt der Höhe ([method ViewEnvelope.trees_radius]); geladen werden
## Chunks, deren nächster Punkt näher als Radius minus halber Chunk liegt (Dreiecksbudget).
var radius: float = ViewEnvelope.TREES_RADIUS
## Grafik-Stufe (M5.5 Teil 6): Faktor auf [member radius] und Radius der Nah-Modelle (m).
var radius_scale: float = 1.0
var near_radius: float = NEAR_RADIUS:
	set(v):
		_near_dirty = _near_dirty or not is_equal_approx(v, near_radius)
		near_radius = v
## Wirksam gefällt inkl. Start-Lichtung (Rang-Schwelle).
var felled_eff: float = 0.0
## false: Chunks werden synchron gebaut (Tests, Werkzeuge).
var threaded: bool = true
var lod_enabled: bool = true
## Fall-Welle: Fenster (Bäume), Rate (Bäume/s), Zähl-Schwelle (bis dahin sichtbar).
var fall_window: float = 0.0
var fall_rate: float = 0.0
var count_eff: float = 0.0
## Darstellung der Welle (FallWave.Style) und Brandrodungs-Stellen (Welt-x/z, [ForestWave]).
var wave_style: int = FallWave.Style.TILT
var char_sites: Array[Vector2] = []
## Von Crews bearbeitete Bäume (Zellen-Schlüssel): fehlen in den Baum-Listen.
var reserved: Dictionary[int, bool] = {}
## Fern-Gruppen (je 2 × 2 Chunks ein MultiMesh je Baumart, [ForestFar]).
var far: ForestFar
var near_triangles: int = 0
## Konzession (Nachwuchs; null = kein Nachwuchs) und Stand der Front C (Ä, relativ).
var conc: Concession = null
var plant_c: float = 0.0
## Rang-Schwelle der laufenden Front inkl. Start-Lichtung (Crews): in der Erstrodung =
## [member felled_eff], danach die Front der Folgerotation im Nachwuchs.
var front_eff: float = 0.0
## Abtransport liegender Stämme (Konzept 0c.8): Rang-Schwelle aus [LogCleanup].
var log_cleanup: LogCleanup = LogCleanup.new()
var log_cutoff: float = -INF
var far_triangles: int = 0
var stump_triangles: int = 0
## Spielzeit (s) für die Verrottung der Hand-Stümpfe (B5).
var rot_now_s: float = 0.0
## Statistik für Benchmark und Tests.
var chunks_built: int = 0
var build_ms_main: float = 0.0

var _views: Dictionary[Vector2i, ForestChunkView] = {}
var _free: Array[ForestChunkView] = []
var _pending: Dictionary[Vector2i, int] = {}  # Schlüssel -> Task-ID (−1 = synchron offen)
var _results: Dictionary[Vector2i, ForestChunkBuilder.Built] = {}
var _mutex: Mutex = Mutex.new()
var _builder: ForestChunkBuilder
var _near: Array[MultiMeshInstance3D] = []
var _near_outer: Array[MultiMeshInstance3D] = []
var _near_proxy: Array[MultiMeshInstance3D] = []
var _near_meshes: Array[Mesh] = []
var _mid_meshes: Array[Mesh] = []
var _far_meshes: Array[Mesh] = []
var _stump_meshes: Array[Mesh] = []
var _stump_mat: ShaderMaterial
var _hand_born: Dictionary[int, float] = {}
var _log_mesh: Mesh
var _under_meshes: Array[Mesh] = []
var _rock_meshes: Array[Mesh] = []
var _plant_mid_mesh: Mesh
var _plant_far_mesh: Mesh
var _near_eye: Vector3 = Vector3(INF, INF, INF)
var _near_sel: Dictionary[Vector2i, PackedInt32Array] = {}
var _near_dirty: bool = true
var _near_after_ms: int = 0
## Verworfene Aufträge (Chunk wurde vor der Fertigstellung entladen): werden abgeholt, sobald
## sie fertig sind, statt den Hauptthread warten zu lassen.
var _abandoned: Array[int] = []
var _lead: Vector2 = Vector2.ZERO
## Geglättete Kamerageschwindigkeit (m/s, waagerecht).
var _speed: float = 0.0
var _prev_cam: Vector2 = Vector2(INF, INF)
var _cam_wx: float = 0.0
var _cam_wz: float = 0.0
var _cam_h: float = 1.7
var _grid_at: Vector2 = Vector2(INF, INF)
var _grid_r: float = -1.0
## Kleinster Rang der Nah-Auswahl: erst wenn die Front ihn erreicht, muss sie neu.
var _near_min_rank: float = INF
var _fresh: Array[ForestCells.TreeInfo] = []
var _built: bool = false
## Chunks, die wegen geänderter Reservierungen neu geschrieben werden müssen.
var _dirty: Dictionary[Vector2i, bool] = {}
## Ränge (absteigend) je Nah-MultiMesh, für die Fall-Welle.
var _near_ranks: Dictionary[MultiMeshInstance3D, PackedFloat64Array] = {}


func _ready() -> void:
	if not _built:
		build()


## Baut Modelle, Nah-MultiMeshes und den ForestChunkBuilder. [param p_cells], [param p_origin] und
## [param p_hand] kommen von der Welt (geteilte Zustände).
func build(
	p_cells: ForestCells = null, p_origin: WorldOrigin = null, p_hand: HandFelled = null
) -> void:
	if _built:
		return
	_built = true
	map = AssetMap.shared()
	cells = p_cells if p_cells != null else ForestRenderer.make_cells(map)
	origin = p_origin if p_origin != null else WorldOrigin.new()
	hand = p_hand if p_hand != null else HandFelled.new()
	grid = StreamGrid.new(ForestCells.CHUNK_SIZE, 1.0)
	far = ForestFar.new(self)
	for v: AssetMap.TreeVariant in map.tree_variants:
		_mid_meshes.append(AssetMeshes.mesh_for(v.mid, map))
		_near_meshes.append(AssetMeshes.mesh_for(v.near, map))
		_far_meshes.append(AssetMeshes.mesh_for(v.far, map))
	for s: String in map.stumps:
		_stump_meshes.append(AssetMeshes.mesh_for(s, map))
	_log_mesh = AssetMeshes.mesh_for("log", map)
	var pv: int = plant_variant()
	_plant_mid_mesh = _mid_meshes[pv]
	_plant_far_mesh = _far_meshes[pv]
	_stump_mat = ForestDebris.stump_material()
	for w: AssetMap.Weighted in map.undergrowth:
		_under_meshes.append(AssetMeshes.mesh_for(w.role, map))
	for r: String in map.rocks:
		_rock_meshes.append(AssetMeshes.mesh_for(r, map))
	near_triangles = AssetMeshes.triangle_count(_near_meshes[0])
	far_triangles = AssetMeshes.triangle_count(_far_meshes[0])
	stump_triangles = AssetMeshes.triangle_count(_stump_meshes[0])
	_builder = ForestChunkBuilder.new()
	_builder.cells = cells
	_builder.leaf_tints = PackedColorArray(map.leaf_tints)
	_builder.bloom_tints = PackedColorArray(map.bloom_tints)
	for v: AssetMap.TreeVariant in map.tree_variants:
		_builder.variant_bloom.append(v.bloom)
	_builder.plant = map.palette.get("plant", Color.WHITE)
	_builder.stump_kinds = maxi(_stump_meshes.size(), 1)
	_builder.rock_kinds = _rock_meshes.size()
	_builder.plant_stretch = map.tree_variants[pv].stretch_max * 1.6
	_builder.plant_keep = conc.keep + cells.start_trees if conc != null else INF
	for v: int in _near_meshes.size():
		_near.append(
			_near_mmi("Near%d" % v, _near_meshes[v], GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		)
		_near_outer.append(
			_near_mmi(
				"NearOuter%d" % v, _near_meshes[v], GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
		)
		_near_proxy.append(
			_near_mmi(
				"NearShadow%d" % v,
				_mid_meshes[v],
				GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			)
		)


func _near_mmi(
	node_name: String, mesh: Mesh, shadow: GeometryInstance3D.ShadowCastingSetting
) -> MultiMeshInstance3D:
	var mmi: MultiMeshInstance3D = _make_mmi(node_name, mesh)
	# Eigene Materialien (Rinde, Laub) für die Fall-Welle der Nah-Bäume.
	mmi.multimesh.mesh = AssetMeshes.wave_mesh_copy(mesh, mmi)
	mmi.multimesh.instance_count = NEAR_CAPACITY
	mmi.multimesh.visible_instance_count = 0
	mmi.cast_shadow = shadow
	mmi.visible = false
	return mmi


# --- Steuerung --------------------------------------------------------------------------


## Kamera-Lage (lokal) und Höhe über Grund: lädt/entlädt Chunks und wählt die Nah-Modelle.
func follow(eye: Vector3, height: float) -> void:
	_cam_wx = origin.world_x(eye)
	_cam_wz = origin.world_z(eye)
	_cam_h = height
	var here: Vector2 = Vector2(_cam_wx, _cam_wz)
	if is_finite(_prev_cam.x):
		var step: Vector2 = here - _prev_cam
		# Bewegungsrichtung geglättet (Zuschlag für Chunks voraus).
		_lead = _lead.lerp(step.normalized() if step.length() > 0.05 else Vector2.ZERO, 0.2)
		_speed = lerpf(_speed, step.length() / maxf(get_process_delta_time(), 1e-3), 0.3)
	_prev_cam = here
	radius = ViewEnvelope.trees_radius(height) * radius_scale
	var at: Vector2 = Vector2(_cam_wx, _cam_wz)
	if at.distance_to(_grid_at) > GRID_STEP or not is_equal_approx(radius, _grid_r):
		_grid_at = at
		_grid_r = radius
		var tg: int = FrameProf.begin()
		var delta: StreamGrid.Delta = grid.update(_cam_wx, _cam_wz, load_radius())
		for key: Vector2i in delta.unload:
			_unload(key)
		for key: Vector2i in delta.loads:
			_request(key)
		FrameProf.end("s.grid", tg)
	var t0: int = FrameProf.begin()
	_reap_abandoned()
	_collect(APPLY_PER_FRAME, APPLY_BUDGET_US)
	FrameProf.end("s.collect", t0)
	t0 = FrameProf.begin()
	_flush_dirty()
	FrameProf.end("s.dirty", t0)
	t0 = FrameProf.begin()
	far.process()
	FrameProf.end("s.far", t0)
	var moved: float = eye.distance_to(_near_eye)
	if _near_dirty or moved > NEAR_REFRESH_STEP:
		var now_ms: int = Time.get_ticks_msec()
		# Schnelle Fahrt/Flug: Nah-Bäume zahlen sich nicht aus (50 ms und mehr je Auswahl); die
		# alten bleiben stehen, bei Tempoabnahme folgt eine Auswahl.
		var too_fast: bool = _speed > NEAR_MAX_SPEED
		if not too_fast and (moved <= NEAR_FAST_DIST or now_ms >= _near_after_ms):
			t0 = FrameProf.begin()
			_refresh_near(eye)
			FrameProf.end("s.near", t0)
			_near_after_ms = now_ms + NEAR_FAST_GAP_MS


## Radius, bis zu dem Chunks geladen werden (nächster Punkt), siehe [member radius].
func load_radius() -> float:
	return maxf(radius - ForestCells.CHUNK_SIZE * 0.5, 0.0) if radius > 0.0 else 0.0


## Baut alle offenen Chunks sofort (Start, Teleport, Screenshots, Tests).
func flush() -> void:
	for key: Vector2i in _pending.keys():
		var id: int = _pending[key]
		if id >= 0:
			WorkerThreadPool.wait_for_task_completion(id)
		else:
			_store(key, _builder.build(key))
		_pending.erase(key)
	_collect(1 << 30)
	_flush_dirty(true)
	far.flush()
	_near_dirty = true
	_refresh_near(_near_eye if is_finite(_near_eye.x) else Vector3(0.0, 1.7, 0.0))


## Setzt die Rang-Schwelle (wirksam gefällt + Start-Lichtung) und das Fenster der Fall-Welle
## ([param win] Bäume bei [param rate] Bäumen/s; 0 = Sprung). Merkt sich frisch gefällte
## Bäume in geladenen Chunks (Aufprall-Geräusch der Welle).
func set_felled_eff(f_eff: float, win: float = 0.0, rate: float = 0.0) -> void:
	var f: float = f_eff if is_finite(f_eff) and f_eff > 0.0 else 0.0
	var w: float = win if win > 0.0 and is_finite(win) else 0.0
	var thr: float = FallWave.count_threshold(f, w, rate)
	fall_window = w
	fall_rate = rate if w > 0.0 else 0.0
	if is_equal_approx(f, felled_eff) and is_equal_approx(thr, count_eff):
		return
	if f > felled_eff:
		ForestPlants.note_fresh(self, felled_eff, f)
	if f < felled_eff or thr < count_eff or thr > _near_min_rank:
		_near_dirty = true
	var now: float = Time.get_ticks_msec() * 0.001
	if f < felled_eff or f - felled_eff > JUMP_TREES or not is_finite(log_cutoff):
		log_cleanup.reset(now, f)
	else:
		log_cleanup.record(now, f)
	log_cutoff = log_cleanup.cutoff(now)
	felled_eff = f
	count_eff = thr
	for view: ForestChunkView in _views.values():
		_update_counts(view)
	far.update_all_counts()


## Verrottung der Stümpfe (B5): [param limits] = Ränge (relativ) unter denen ein Front-Stumpf
## morsch / zerfallen / weg ist ([method PilePlan.rot_rank_limits]), [param now_s] = Spielzeit (s).
func set_rot(limits: PackedFloat64Array, now_s: float) -> void:
	rot_now_s = now_s
	if _stump_mat == null or limits.size() < 3:
		return
	_stump_mat.set_shader_parameter("rot_limits", Vector3(limits[0], limits[1], limits[2]))
	_stump_mat.set_shader_parameter("rot_now", now_s)


## Fall-Welle für das Bild ([ForestWave]) bei geglättetem „gefällt“ [param f_disp].
func update_wave(f_disp: float) -> void:
	ForestWave.update(self, _views.values(), _near_ranks, f_disp)


## Baum [param key] wird von einer Crew bearbeitet ([param on]): fehlt in den Listen (neu
## geschrieben gesammelt im nächsten [method follow]).
func set_reserved(key: int, on: bool) -> void:
	if on == reserved.has(key):
		return
	if on:
		reserved[key] = true
	else:
		reserved.erase(key)
	_dirty[ForestCells.chunk_of_cell(ForestCells.key_gx(key), ForestCells.key_gz(key))] = true


func _flush_dirty(flushing: bool = false) -> void:
	if _dirty.is_empty():
		return
	var t0: int = Time.get_ticks_usec()
	for key: Vector2i in _dirty.keys():
		if _views.has(key):
			_rewrite(_views[key])
		_dirty.erase(key)
		_near_dirty = true
		if not flushing and Time.get_ticks_usec() - t0 > DIRTY_BUDGET_US:
			break


## Von Hand gefällte Bäume ([ForestCells.TreeInfo]) bzw. eine Schneise: betroffene Chunks neu
## schreiben.
func refresh_trees(trees: Array) -> void:
	var keys: Dictionary[Vector2i, bool] = {}
	for t: ForestCells.TreeInfo in trees:
		keys[ForestCells.chunk_of_cell(t.gx, t.gz)] = true
	for key: Vector2i in keys:
		if _views.has(key):
			_rewrite(_views[key])
	_near_dirty = true


func refresh_area(wx: float, wz: float, r: float) -> void:
	for view: ForestChunkView in _views.values():
		var cx: float = ForestCells.chunk_center_x(view.key)
		var cz: float = ForestCells.chunk_center_z(view.key)
		var half: float = ForestCells.CHUNK_SIZE * 0.5 + r
		if absf(cx - wx) <= half and absf(cz - wz) <= half:
			_rewrite(view)
	_near_dirty = true


## Alle Chunks neu schreiben (neue Partie, Laden).
func refresh_all() -> void:
	for view: ForestChunkView in _views.values():
		_rewrite(view)
	_near_dirty = true


## Entlädt alles (z. B. Teleport); die nächsten [method follow] laden neu.
func clear_all() -> void:
	for key: Vector2i in _views.keys():
		_unload(key)
	grid.clear()
	_grid_at = Vector2(INF, INF)
	_near_eye = Vector3(INF, INF, INF)
	_near_dirty = true


## Der Render-Ursprung wurde um [param delta] verlagert: alle Knoten verschieben.
func shift_origin(delta: Vector3) -> void:
	for view: ForestChunkView in _views.values():
		_place(view)
	far.shift_origin()
	_near_eye -= delta
	_near_dirty = true


## Art der Darstellung des Nachwuchses (eine Rodung: kein Nachwuchs; die letzte Art).
func plant_variant() -> int:
	return map.tree_variants.size() - 1


## Setzt den Stand der Front C (Ä, relativ zur Start-Lichtung) für den Nachwuchs.
func set_plant_c(c: float) -> void:
	if is_equal_approx(c, plant_c):
		return
	plant_c = c
	for view: ForestChunkView in _views.values():
		_update_counts(view)
	far.update_all_counts()


func is_standing(t: ForestCells.TreeInfo) -> bool:
	if t == null or hand.is_felled(t.key(), t.wx, t.wz):
		return false
	if conc == null:
		return t.rank >= felled_eff
	return t.rank >= felled_eff or conc.is_standing(t.rank - cells.start_trees, plant_c)


## true, wenn [param t] gerade als Nachwuchs (Plantage) steht.
func is_plant(t: ForestCells.TreeInfo) -> bool:
	return (
		conc != null and t.rank < felled_eff and conc.is_plant(t.rank - cells.start_trees, plant_c)
	)


## Strahl (lokal) gegen stehende Einzelbäume bis [param reach]. Treffpunkt lokal.
func pick(from: Vector3, dir: Vector3, reach: float) -> ForestCells.Hit:
	return cells.ray_tree(origin.x, origin.z, from, dir.normalized(), reach, is_standing)


## Lokale Position des Stammfußes von [param t].
func local_of(t: ForestCells.TreeInfo) -> Vector3:
	return t.local(origin.x, origin.z)


## Seit dem letzten Aufruf an der Front gefällte Bäume (nächste zuerst) und leert die Liste.
func take_felled() -> Array[ForestCells.TreeInfo]:
	var out: Array[ForestCells.TreeInfo] = _fresh
	_fresh = []
	return out


## Stehende Bäume in geladenen Chunks im Umkreis (lokal), nächste zuerst.
func standing_near(center: Vector3, r: float, limit: int = 64) -> Array[ForestCells.TreeInfo]:
	var wx: float = origin.world_x(center)
	var wz: float = origin.world_z(center)
	var all: Array[ForestCells.TreeInfo] = cells.trees_in_radius(wx, wz, r, is_standing)
	return all.slice(0, limit)


## Stamm-Hindernisse (x, z, Radius; lokal) um [param center] für die Bewegung.
func obstacles(center: Vector3, r: float, include_trees: bool = true) -> PackedVector3Array:
	var out: PackedVector3Array = PackedVector3Array()
	var wx: float = origin.world_x(center)
	var wz: float = origin.world_z(center)
	if include_trees:
		for t: ForestCells.TreeInfo in cells.trees_in_radius(wx, wz, r, is_standing):
			out.append(Vector3(t.wx - origin.x, t.wz - origin.z, t.trunk_radius()))
	for rk: ForestCells.RockInfo in cells.rocks_in_radius(wx, wz, r):
		if rk.radius() > 0.0:
			out.append(Vector3(rk.wx - origin.x, rk.wz - origin.z, rk.radius()))
	# Karstnadeln, Felsbrocken, Riesenbäume (Paket W2); Wald-Deko nur, solange sie steht.
	if cells.jungle != null:
		for i: int in cells.jungle.near(wx, wz, r):
			var p: JungleProps.Prop = cells.jungle.props[i]
			if p.forest and cells.rank_at(p.x, p.z) < felled_eff:
				continue
			out.append(Vector3(p.x - origin.x, p.z - origin.z, p.hit))
	return out


# --- Abfragen für Effekte und Tests -----------------------------------------------------


func loaded_chunks() -> int:
	return _views.size()


func pending_chunks() -> int:
	return _pending.size() + _results.size()


## Stehende Einzelbäume in allen geladenen Chunks.
func standing_count() -> int:
	var n: int = 0
	for view: ForestChunkView in _views.values():
		var d: ForestCells.ChunkData = view.built.data
		for i: int in d.count:
			if d.ranks[i] < felled_eff:
				break
			if not hand.is_felled(d.keys[i], _wx(view, i), _wz(view, i)):
				n += 1
	return n


## Alle Bäume (stehend und gefällt) in geladenen Chunks.
func tree_count() -> int:
	var n: int = 0
	for view: ForestChunkView in _views.values():
		n += view.built.data.count
	return n


## Sichtbare Stümpfe in geladenen Chunks (Summe der visible_instance_count).
func visible_stumps() -> int:
	var n: int = 0
	for view: ForestChunkView in _views.values():
		for mmi: MultiMeshInstance3D in view.stumps:
			n += mmi.multimesh.visible_instance_count if mmi.visible else 0
	return n


## Sichtbare Baum-Instanzen (Mittel-Modelle + Nah-Modelle).
func visible_trees() -> int:
	var n: int = 0
	for view: ForestChunkView in _views.values():
		for mmi: MultiMeshInstance3D in view.mids:
			n += mmi.multimesh.visible_instance_count if mmi.visible else 0
	for mmi: MultiMeshInstance3D in _near + _near_outer:
		n += mmi.multimesh.visible_instance_count if mmi.visible else 0
	return n


func near_count() -> int:
	var n: int = 0
	for ids: PackedInt32Array in _near_sel.values():
		n += ids.size()
	return n


## Modell, mit dem der Baum gerade gezeichnet wird (für die Fall-Animation).
func fall_mesh(t: ForestCells.TreeInfo, eye: Vector3) -> Mesh:
	var p: Vector3 = local_of(t)
	var v: int = display_variant(t)
	var near: bool = (
		_cam_h < near_radius and Vector2(p.x - eye.x, p.z - eye.z).length() <= near_radius
	)
	if near or v >= _mid_meshes.size():
		return near_mesh(v)
	return _mid_meshes[v]


## Art, mit der [param t] gerade aussieht (Nachwuchs = Plantagen-Art).
func display_variant(t: ForestCells.TreeInfo) -> int:
	return plant_variant() if is_plant(t) else t.variant


## Nah-Modell, mit dem [param t] gerade aussieht.
func near_mesh_of(t: ForestCells.TreeInfo) -> Mesh:
	return near_mesh(display_variant(t))


func near_mesh(variant: int) -> Mesh:
	return _near_meshes[variant] if variant >= 0 and variant < _near_meshes.size() else null


func leaf_tint(t: ForestCells.TreeInfo) -> Color:
	return _builder.tint_of(t.shade, t.bloom, t.variant)


func tree_basis(t: ForestCells.TreeInfo) -> Basis:
	if is_plant(t):
		# Wie im Nachwuchs-Puffer ([method ForestChunkBuilder.plant_buffer]) mal Wuchs.
		var age: float = conc.plant_age(t.rank - cells.start_trees, plant_c)
		var g: float = lerpf(0.12, 1.0, conc.growth_of(age))
		var s: float = lerpf(0.85, 1.1, fposmod(t.shade * 3.7, 1.0)) * g
		return Basis(Vector3.UP, t.yaw).scaled(Vector3(s, s * _builder.plant_stretch, s))
	return Basis(Vector3.UP, t.yaw).scaled(Vector3(t.scale, t.height_scale(), t.scale))


func set_lod_enabled(enabled: bool) -> void:
	lod_enabled = enabled
	far.refresh_modes()
	for view: ForestChunkView in _views.values():
		_update_counts(view)
	far.flush()
	_near_dirty = true
	_refresh_near(_near_eye if is_finite(_near_eye.x) else Vector3(0.0, 1.7, 0.0))


# --- Laden ------------------------------------------------------------------------------


func _request(key: Vector2i) -> void:
	if _views.has(key) or _pending.has(key):
		return
	if threaded:
		_pending[key] = WorkerThreadPool.add_task(_task.bind(key), false, "ForestChunk")
	else:
		_pending[key] = -1


## Läuft im Worker-Thread.
func _task(key: Vector2i) -> void:
	_store(key, _builder.build(key))


func _store(key: Vector2i, b: ForestChunkBuilder.Built) -> void:
	_mutex.lock()
	_results[key] = b
	_mutex.unlock()


## Übernimmt bis zu [param limit] fertige Chunks (voraus und nah zuerst); ab dem zweiten nur,
## solange [param budget_us] Mikrosekunden nicht verbraucht sind (0 = unbegrenzt).
func _collect(limit: int, budget_us: int = 0) -> void:
	for key: Vector2i in _pending.keys():
		var id: int = _pending[key]
		if id >= 0 and WorkerThreadPool.is_task_completed(id):
			WorkerThreadPool.wait_for_task_completion(id)
			_pending.erase(key)
		elif id < 0:
			_store(key, _builder.build(key))
			_pending.erase(key)
	_mutex.lock()
	var done: Array[Vector2i] = _results.keys()
	_mutex.unlock()
	if done.is_empty():
		return
	done.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return _prio(a) < _prio(b))
	var applied: int = 0
	var t0: int = Time.get_ticks_usec()
	for key: Vector2i in done:
		if applied >= limit:
			break
		if applied > 0 and budget_us > 0 and Time.get_ticks_usec() - t0 > budget_us:
			break
		_mutex.lock()
		var b: ForestChunkBuilder.Built = _results[key]
		_results.erase(key)
		_mutex.unlock()
		if not grid.loaded.has(key):
			continue
		_apply(key, b)
		applied += 1
	build_ms_main += (Time.get_ticks_usec() - t0) / 1000.0


## Holt Aufträge ab, die nach dem Entladen ihres Chunks fertig geworden sind.
func _reap_abandoned() -> void:
	var i: int = _abandoned.size() - 1
	while i >= 0:
		if WorkerThreadPool.is_task_completed(_abandoned[i]):
			WorkerThreadPool.wait_for_task_completion(_abandoned[i])
			_abandoned.remove_at(i)
		i -= 1


## Reihenfolge fertiger Chunks: Abstand, in Blickrichtung (Bewegung) verkürzt.
func _prio(key: Vector2i) -> float:
	var dx: float = ForestCells.chunk_center_x(key) - _cam_wx
	var dz: float = ForestCells.chunk_center_z(key) - _cam_wz
	return (
		sqrt(dx * dx + dz * dz)
		- LEAD_BIAS_M * (dx * _lead.x + dz * _lead.y) / maxf(sqrt(dx * dx + dz * dz), 1.0)
	)


## true, wenn der Chunk [param key] in Reichweite der Nah-Modelle um die Kamera liegt.
func _near_relevant(key: Vector2i) -> bool:
	if _cam_h >= near_radius:
		return false
	var half: float = ForestCells.CHUNK_SIZE * 0.5 + near_radius
	return (
		absf(ForestCells.chunk_center_x(key) - _cam_wx) <= half
		and absf(ForestCells.chunk_center_z(key) - _cam_wz) <= half
	)


func _dist2(key: Vector2i) -> float:
	var dx: float = ForestCells.chunk_center_x(key) - _cam_wx
	var dz: float = ForestCells.chunk_center_z(key) - _cam_wz
	return dx * dx + dz * dz


func _apply(key: Vector2i, b: ForestChunkBuilder.Built) -> void:
	var view: ForestChunkView = _free.pop_back() if not _free.is_empty() else _new_view()
	view.key = key
	view.built = b
	view.custom = false
	_views[key] = view
	chunks_built += 1
	_place(view)
	var d: ForestCells.ChunkData = b.data
	for v: int in view.mids.size():
		_fill(view.mids[v], b.mid_bufs[v])
		view.mid_ranks[v] = _ranks(d.ranks, b.groups[v])
		view.far_bufs[v] = b.far_bufs[v]
		view.far_ranks[v] = view.mid_ranks[v]
	for k: int in view.stumps.size():
		_fill(view.stumps[k], b.stump_bufs[k])
		view.stump_ranks[k] = _ranks(d.ranks, b.stump_groups[k])
		view.stump_hand[k] = 0
	_fill(view.logs, b.log_buf)
	view.log_ranks = _ranks(d.ranks, b.log_ids)
	view.log_hand = 0
	for k: int in view.unders.size():
		_fill(view.unders[k], b.under_bufs[k])
	for k: int in view.rocks.size():
		_fill(view.rocks[k], b.rock_bufs[k])
	_fill(view.plant_mid, b.plant_buf)
	view.plant_buf = b.plant_buf
	view.plant_asc = ForestPlants.plant_ranks(self, d, b.plant_ids)
	_fit_aabb(view)
	view.use_mid = not far.group_of(key).far_mode
	far.mark(key)
	if _chunk_has_hand(view):
		_rewrite(view)
	else:
		_update_counts(view)
	_near_dirty = _near_dirty or _near_relevant(key)


func _unload(key: Vector2i) -> void:
	if _pending.has(key):
		var id: int = _pending[key]
		if id >= 0:
			# Nicht warten (Perf-Runde: bis zu 500 ms im Hauptthread); ein später fertiges
			# Ergebnis verwirft [method _collect], weil der Chunk dann nicht mehr geladen ist.
			_abandoned.append(id)
		_pending.erase(key)
	_mutex.lock()
	_results.erase(key)
	_mutex.unlock()
	if not _views.has(key):
		return
	var view: ForestChunkView = _views[key]
	_views.erase(key)
	_near_sel.erase(key)
	_near_dirty = _near_dirty or _near_relevant(key)
	for mmi: MultiMeshInstance3D in view.all_nodes():
		mmi.visible = false
		mmi.multimesh.visible_instance_count = 0
	if view.wave_on:
		ForestWave.reset(view)
		view.wave_on = false
	view.built = null
	far.mark(key)
	_free.append(view)


func _new_view() -> ForestChunkView:
	var view: ForestChunkView = ForestChunkView.new()
	var pre: String = "C%d_" % (_views.size() + _free.size())
	var aabb: AABB = _chunk_aabb()
	var flat: AABB = AABB(aabb.position, Vector3(aabb.size.x, 3.0, aabb.size.z))
	for v: int in _mid_meshes.size():
		var m: MultiMeshInstance3D = _make_mmi(pre + "Mid%d" % v, _mid_meshes[v], aabb)
		view.mids.append(m)
		view.mid_ranks.append(PackedFloat64Array())
		view.far_bufs.append(PackedFloat32Array())
		view.far_ranks.append(PackedFloat64Array())
	for k: int in _stump_meshes.size():
		var st: MultiMeshInstance3D = _make_mmi(pre + "Stumps%d" % k, _stump_meshes[k], flat)
		st.visibility_range_end = STUMP_RANGE
		st.material_override = _stump_mat
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.stumps.append(st)
		view.stump_ranks.append(PackedFloat64Array())
		view.stump_hand.append(0)
	view.logs = _make_mmi(pre + "Logs", _log_mesh, flat.grow(3.0))
	view.logs.visibility_range_end = STUMP_RANGE
	view.logs.material_override = ForestDebris.log_material()
	view.logs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for k: int in _under_meshes.size():
		var um: MultiMeshInstance3D = _make_mmi(pre + "Under%d" % k, _under_meshes[k], flat)
		um.visibility_range_end = UNDERGROWTH_RANGE
		um.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.unders.append(um)
	for k: int in _rock_meshes.size():
		var rm: MultiMeshInstance3D = _make_mmi(pre + "Rocks%d" % k, _rock_meshes[k], flat)
		rm.visibility_range_end = ROCK_RANGE
		rm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		view.rocks.append(rm)
	view.plant_mid = _make_mmi(pre + "Plant", _plant_mid_mesh, aabb)
	view.plant_mid.material_override = AssetMeshes.plant_material(
		_plant_mid_mesh.surface_get_material(0)
	)
	return view


## Hüllquader aller Knoten des Chunks an seinen Höhenbereich anpassen (Gelände).
func _fit_aabb(view: ForestChunkView) -> void:
	var d: ForestCells.ChunkData = view.built.data
	var tall: AABB = _chunk_aabb()
	var lo: float = d.y_min - 2.0
	tall.position.y = lo
	tall.size.y += d.y_max - lo
	var flat: AABB = AABB(
		Vector3(tall.position.x, lo, tall.position.z),
		Vector3(tall.size.x, d.y_max - lo + 3.0, tall.size.z)
	)
	for m: MultiMeshInstance3D in view.mids + [view.plant_mid]:
		_set_aabb(m, tall)
	for m: MultiMeshInstance3D in view.stumps + view.unders + view.rocks:
		_set_aabb(m, flat)
	_set_aabb(view.logs, flat.grow(3.0))


static func _set_aabb(mmi: MultiMeshInstance3D, box: AABB) -> void:
	mmi.custom_aabb = box
	mmi.multimesh.custom_aabb = box


func _chunk_aabb() -> AABB:
	var half: float = ForestCells.CHUNK_SIZE * 0.5 + CROWN_MARGIN
	var top: float = (
		(ForestCells.CROWN_CENTER_Y + ForestCells.CROWN_HALF_HEIGHT)
		* ForestCells.MAX_SCALE
		* ForestCells.MAX_STRETCH
	)
	return AABB(Vector3(-half, 0.0, -half), Vector3(2.0 * half, top, 2.0 * half))


func _place(view: ForestChunkView) -> void:
	var pos: Vector3 = origin.to_local(
		ForestCells.chunk_center_x(view.key), 0.0, ForestCells.chunk_center_z(view.key)
	)
	for mmi: MultiMeshInstance3D in view.all_nodes():
		mmi.position = pos


func _fill(mmi: MultiMeshInstance3D, buf: PackedFloat32Array) -> void:
	var n: int = floori(buf.size() / float(FLOATS_T))
	if mmi.multimesh.instance_count != n:
		mmi.multimesh.instance_count = n
	if n > 0:
		mmi.multimesh.buffer = buf
	mmi.multimesh.visible_instance_count = n
	mmi.visible = n > 0


static func _ranks(all: PackedFloat64Array, ids: PackedInt32Array) -> PackedFloat64Array:
	var out: PackedFloat64Array = PackedFloat64Array()
	out.resize(ids.size())
	for j: int in ids.size():
		out[j] = all[ids[j]]
	return out


func _wx(view: ForestChunkView, i: int) -> float:
	return ForestCells.chunk_center_x(view.key) + view.built.data.local[i].x


func _wz(view: ForestChunkView, i: int) -> float:
	return ForestCells.chunk_center_z(view.key) + view.built.data.local[i].z


func _chunk_has_hand(view: ForestChunkView) -> bool:
	var d: ForestCells.ChunkData = view.built.data
	if not reserved.is_empty():
		for i: int in d.count:
			if reserved.has(d.keys[i]):
				return true
	if hand.is_empty():
		return false
	for i: int in d.count:
		if d.ranks[i] < felled_eff and conc == null:
			break
		if hand.is_felled(d.keys[i], _wx(view, i), _wz(view, i)):
			return true
	return false


# --- Zählen und Neuschreiben ------------------------------------------------------------


## visible_instance_count aller Listen aus der Rang-Schwelle.
func _update_counts(view: ForestChunkView) -> void:
	ForestDebris.update_counts(self, view)


## Schreibt die Puffer eines Chunks mit den aktuellen Ausschlüssen neu: von Hand gefällte
## Bäume fehlen in Baum-Listen und stehen vorne in den Stumpf-Listen; Nah-Bäume fehlen in
## den Mittel-Modellen.
func _rewrite(view: ForestChunkView, mids_only: bool = false) -> void:
	var b: ForestChunkBuilder.Built = view.built
	var d: ForestCells.ChunkData = b.data
	var near_ids: Dictionary[int, bool] = {}
	if _near_sel.has(view.key):
		for i: int in _near_sel[view.key]:
			near_ids[i] = true
	var felled_hand: Dictionary[int, bool] = {}
	if not hand.is_empty():
		for i: int in d.count:
			if d.ranks[i] >= felled_eff and hand.is_felled(d.keys[i], _wx(view, i), _wz(view, i)):
				felled_hand[i] = true
	var held: Dictionary[int, bool] = {}
	if not reserved.is_empty():
		for i: int in d.count:
			if reserved.has(d.keys[i]):
				held[i] = true
	if not mids_only:
		ForestPlants.rewrite(self, view, held)
	view.custom = not near_ids.is_empty() or not felled_hand.is_empty() or not held.is_empty()
	for v: int in view.mids.size():
		var kept: PackedInt32Array = PackedInt32Array()
		for i: int in b.groups[v]:
			if not felled_hand.has(i) and not near_ids.has(i) and not held.has(i):
				kept.append(i)
		_fill(view.mids[v], _builder.tree_buffer(d, kept))
		view.mid_ranks[v] = _ranks(d.ranks, kept)
	if mids_only:
		_update_counts(view)
		return
	far.mark(view.key)
	for v: int in view.mids.size():
		var far_ids: PackedInt32Array = PackedInt32Array()
		for i: int in b.groups[v]:
			if not felled_hand.has(i) and not held.has(i):
				far_ids.append(i)
		view.far_bufs[v] = _builder.tree_buffer(d, far_ids)
		view.far_ranks[v] = _ranks(d.ranks, far_ids)
	# Stümpfe: von Hand gefällte vorne (immer sichtbar), dann die übrigen nach Rang aufsteigend.
	var order: PackedInt32Array = PackedInt32Array()
	for i: int in felled_hand.keys():
		order.append(i)
	for i: int in range(d.count - 1, -1, -1):
		if not felled_hand.has(i):
			order.append(i)
	var tmp: ForestChunkBuilder.Built = ForestChunkBuilder.Built.new()
	_builder.hand_born.clear()
	for i: int in felled_hand.keys():
		var key: int = d.keys[i]
		if not _hand_born.has(key):
			_hand_born[key] = rot_now_s
		_builder.hand_born[i] = _hand_born[key]
	_builder.split_stumps(tmp, d, order)
	for k: int in view.stumps.size():
		_fill(view.stumps[k], tmp.stump_bufs[k])
		view.stump_ranks[k] = _ranks(d.ranks, tmp.stump_groups[k])
		var nh: int = 0
		for i: int in tmp.stump_groups[k]:
			if not felled_hand.has(i):
				break
			nh += 1
		view.stump_hand[k] = nh
	_fill(view.logs, tmp.log_buf)
	view.log_ranks = _ranks(d.ranks, tmp.log_ids)
	var lh: int = 0
	for i: int in tmp.log_ids:
		if not felled_hand.has(i):
			break
		lh += 1
	view.log_hand = lh
	_update_counts(view)


## Nah-Modelle: stehende Bäume bis [member near_radius] um die Kamera.
func _refresh_near(eye: Vector3) -> void:
	ForestNear.refresh(self, eye)


func _make_mmi(node_name: String, mesh: Mesh, aabb: AABB = AABB()) -> MultiMeshInstance3D:
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = 0
	if aabb.has_volume():
		mm.custom_aabb = aabb
	var inst: MultiMeshInstance3D = MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	if aabb.has_volume():
		inst.custom_aabb = aabb
	inst.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(inst)
	return inst


func _exit_tree() -> void:
	for id: int in _abandoned:
		WorkerThreadPool.wait_for_task_completion(id)
	_abandoned.clear()
	for key: Vector2i in _pending.keys():
		var id: int = _pending[key]
		if id >= 0:
			WorkerThreadPool.wait_for_task_completion(id)
	_pending.clear()
