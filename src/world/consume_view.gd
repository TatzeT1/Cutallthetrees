class_name ConsumeView
extends Node3D
## Verbrauchsgüter in der Ego-Hand (M6 Teil 1, FORTSCHRITT 3.6): Bier trinken (Bügel auf, kippen,
## leere Flasche fällt aus dem Bild), Rauchpause (Zigarette mit Glut, Rauch vor dem Bild, Kippe
## wird weggeschnippt) und der Flachmann. Hängt an der Kamera des [PlayerRig], zeigt die Hand
## ([ToolHand], dieselbe wie am Werkzeug) mit dem Gegenstand und blendet währenddessen das
## Werkzeug aus. Der Ablauf kommt als reine Zeitleiste aus [ConsumeFx]; die Ansicht reagiert nur
## auf das Ereignis `character/consume` (Regel R9) und enthält keine Spiellogik.
##
## Rauch ist ein kleiner eigener Pool aus Billboards (deterministisch, [method advance] statt
## Engine-Partikel), damit Screenshots mit [method seek] jeden Zeitpunkt reproduzierbar zeigen.

signal started
signal finished

const MODEL_DIR: String = "res://assets/models/tools/"
const MODELS: Dictionary[String, String] = {
	"beer": MODEL_DIR + "drinks/beer_bottle_full.glb",
	"beer_empty": MODEL_DIR + "drinks/beer_bottle_empty.glb",
	"flask": MODEL_DIR + "drinks/hip_flask.glb",
	"cig": MODEL_DIR + "smoking/cigarette.glb",
}
## Haltepose der Hand je Art: „fist“ um die Flasche, „pinch“ für die Zigarette.
const POSES: Dictionary[String, String] = {
	ConsumeFx.KIND_DRINK: "fist",
	ConsumeFx.KIND_FLASK: "fist",
	ConsumeFx.KIND_SMOKE: "pinch",
}
## Posen der Hand je Art in Kamerakoordinaten: [Ruhe-Position, Ruhe-Drehung (Grad),
## Mund-Position, Mund-Drehung (Grad)]; das Kippen (Drehung um die Kamera-X-Achse, Grad) kommt
## obendrauf. „Weg“ schiebt die Hand nach unten aus dem Bild.
const LIFTS: Dictionary[String, Array] = {
	ConsumeFx.KIND_DRINK:
	[
		Vector3(0.17, -0.20, -0.46),
		Vector3(8.0, -8.0, 0.0),
		Vector3(0.10, -0.15, -0.38),
		Vector3(15.0, -8.0, 0.0)
	],
	ConsumeFx.KIND_FLASK:
	[
		Vector3(0.17, -0.20, -0.46),
		Vector3(8.0, -8.0, 0.0),
		Vector3(0.10, -0.15, -0.38),
		Vector3(15.0, -8.0, 0.0)
	],
	ConsumeFx.KIND_SMOKE:
	[
		Vector3(0.16, -0.16, -0.38),
		Vector3(0.0, -8.0, 0.0),
		Vector3(0.05, -0.06, -0.30),
		Vector3(0.0, -8.0, 0.0)
	],
}
## Kippen beim Trinken: [Nicken zum Gesicht (Grad um Kamera-X), Rollen zur Mitte (Grad um
## Kamera-Z)] und die Verschiebung, die die Flasche dabei zum Mund wandert (Kamerakoordinaten).
const TILT_DEG: Dictionary[String, Vector2] = {
	ConsumeFx.KIND_DRINK: Vector2(72.0, 38.0),
	ConsumeFx.KIND_FLASK: Vector2(72.0, 38.0),
	ConsumeFx.KIND_SMOKE: Vector2(0.0, 0.0),
}
const TILT_SHIFT: Vector3 = Vector3(-0.05, 0.0, 0.03)
const AWAY_OFFSET: Vector3 = Vector3(0.08, -0.5, 0.06)
## Handgelenk (Grad) je Art.
const WRIST: Dictionary[String, Vector3] = {
	ConsumeFx.KIND_DRINK: Vector3(-20.0, -20.0, 0.0),
	ConsumeFx.KIND_FLASK: Vector3(-20.0, -20.0, 0.0),
	ConsumeFx.KIND_SMOKE: Vector3(0.0, 0.0, 0.0),
}
## Rauch: Pool-Größe, Mund- und Glutposition (Kamerakoordinaten, Mund) und Lebensdauer.
const SMOKE_POOL: int = 48
const MOUTH: Vector3 = Vector3(0.0, -0.16, -0.22)
const PUFF_LIFE: float = 2.4
const STEP: float = 1.0 / 30.0
const GRAVITY: float = 9.8
const EMBER_COLOR: Color = Color(1.0, 0.42, 0.1)

## Gibt zurück, ob die Hand gerade gezeigt werden darf (zu Fuß, nicht in der Verfolgerkamera);
## leer = immer.
var allowed: Callable = Callable()
## Gibt zurück, ob die Welt gerade verdeckt ist (Menü, Tab-Fenster): Dann wartet die Animation,
## bis das Bild wieder frei ist, statt hinter dem Menü zu verlaufen. Leer = nie verdeckt.
var blocked: Callable = Callable()
var kind: String = ""
var time: float = 0.0
var playing: bool = false
## true: Die Zeit steht (Screenshots, Tests); [method advance] und [method seek] gehen weiter.
var frozen: bool = false

var _pending: String = ""
var _holder: Node3D = null
var _hand: ToolHand = null
var _item: Node3D = null
var _item_empty: Node3D = null
var _anim: AnimationPlayer = null
var _ember: MeshInstance3D = null
var _ember_mat: StandardMaterial3D = null
var _glow: OmniLight3D = null
var _drop: Node3D = null
var _drop_vel: Vector3 = Vector3.ZERO
var _drop_spin: Vector3 = Vector3.ZERO
var _dropped: bool = false
var _smoke: MultiMeshInstance3D = null
var _puffs: Array[Puff] = []
var _puff_next: int = 0
var _emit_acc: float = 0.0
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _last_beat: ConsumeFx.Beat = null


## Ein Rauchflöckchen im Pool.
class Puff:
	extends RefCounted
	var pos: Vector3 = Vector3.ZERO
	var vel: Vector3 = Vector3.ZERO
	var age: float = 99.0
	var size: float = 0.05
	var grow: float = 0.2
	var alpha: float = 0.5


func _init() -> void:
	name = "ConsumeView"
	visible = false
	_holder = Node3D.new()
	_holder.name = "Holder"
	add_child(_holder)
	_drop = Node3D.new()
	_drop.name = "Dropped"
	add_child(_drop)
	for i: int in SMOKE_POOL:
		_puffs.append(Puff.new())
	_build_smoke()


## Fängt die Zufallszahlen des Rauchs bei jedem Start gleich an (reproduzierbar).
func _seed_rng() -> void:
	_rng.seed = 7919


## Ereignis `character/consume` des eigenen Spielers: Animation starten. Die Ansicht zeigt nur;
## ob und was wirkt, hat der Core schon entschieden (Regel R9).
func on_character(e: Dictionary) -> void:
	if GameEvent.text(e, "what") != "consume":
		return
	if GameEvent.text(e, "player") != GameManager.local_player():
		return
	if allowed.is_valid() and not (allowed.call() as bool):
		return
	var item: String = GameEvent.text(e, "item")
	if is_blocked():
		_pending = item if ConsumeFx.kind_of(item) != "" else ""
		return
	play(item)


## true, solange die Welt verdeckt ist (Einnehmen aus dem Shop-Fenster wartet dann).
func is_blocked() -> bool:
	return blocked.is_valid() and (blocked.call() as bool)


## Gemerktes Verbrauchsgut, das auf freies Bild wartet ("" = keines; Tests).
func pending_item() -> String:
	return _pending


## Animation für das Verbrauchsgut [param item] starten; false, wenn es dafür keine gibt.
func play(item: String) -> bool:
	var k: String = ConsumeFx.kind_of(item)
	if k == "":
		return false
	if playing:
		_finish(false)
	kind = k
	_build_hand(item)
	_seed_rng()
	time = 0.0
	playing = true
	_dropped = false
	_emit_acc = 0.0
	for p: Puff in _puffs:
		p.age = 99.0
	_drop.visible = false
	visible = true
	started.emit()
	_apply(ConsumeFx.beat(kind, 0.0))
	return true


## Zeit [param dt] weiterlaufen lassen (Bild für Bild und in kleinen Schritten beim Spulen).
func advance(dt: float) -> void:
	_step_puffs(dt)
	_step_drop(dt)
	if not playing:
		return
	time += dt
	var b: ConsumeFx.Beat = ConsumeFx.beat(kind, time)
	_emit(b, dt)
	_apply(b)
	if not b.active:
		_finish(true)


## Auf [param t] s spulen und dort stehen bleiben (Screenshots, Tests): spielt in festen
## Schritten ab Null, damit Rauch und fallender Gegenstand reproduzierbar sind.
func seek(t: float, item: String) -> void:
	if not play(item):
		return
	var n: int = int(t / STEP)
	for i: int in n:
		advance(STEP)
		if not playing:
			return
	advance(t - float(n) * STEP)


func _process(delta: float) -> void:
	if frozen:
		return
	if _pending != "" and not is_blocked():
		var item: String = _pending
		_pending = ""
		play(item)
	if playing or _drop.visible or _puffs_alive():
		advance(delta)


## true, solange die Hand im Bild ist.
func is_playing() -> bool:
	return playing


## Sichtbarer Gegenstand für Tests: "", "beer", "beer_empty", "flask" oder "cig".
func shown_item() -> String:
	if not playing or _holder == null or not _holder.visible:
		return ""
	if _item_empty != null and _item_empty.visible:
		return "beer_empty"
	if _item != null and _item.visible:
		return _item.name
	return ""


## Anzahl der lebenden Rauchflöckchen (Tests).
func puff_count() -> int:
	var n: int = 0
	for p: Puff in _puffs:
		if p.age < PUFF_LIFE:
			n += 1
	return n


## true, solange ein weggeworfener Gegenstand noch fliegt.
func has_drop() -> bool:
	return _drop.visible


func _puffs_alive() -> bool:
	for p: Puff in _puffs:
		if p.age < PUFF_LIFE:
			return true
	return false


func _finish(done: bool) -> void:
	playing = false
	_holder.visible = false
	if _hand != null:
		_hand.free()
		_hand = null
	if done:
		finished.emit()
	if not _drop.visible and not _puffs_alive():
		visible = false


# --- Aufbau ------------------------------------------------------------------------------


func _build_hand(item: String) -> void:
	for c: Node in _holder.get_children():
		_holder.remove_child(c)
		c.free()
	_anim = null
	_item_empty = null
	_ember = null
	_ember_mat = null
	_glow = null
	var g: HandGrip.Def = HandGrip.Def.new()
	g.pose = POSES[kind]
	_hand = ToolHand.create(g, WRIST[kind])
	if _hand == null:
		return
	_holder.add_child(_hand)
	_item = _load_item(item)
	_item.name = item
	_holder.add_child(_item)
	_item.transform = _hand.grip_in_hand()
	if item == "beer":
		_item_empty = _load_item("beer_empty")
		_item_empty.name = "beer_empty"
		_holder.add_child(_item_empty)
		_item_empty.transform = _item.transform
		_item_empty.visible = false
	if item == "cig":
		_add_ember(_item)
	_anim = _item.find_child("AnimationPlayer", true, false) as AnimationPlayer
	_holder.visible = true


func _load_item(item: String) -> Node3D:
	var path: String = MODELS[item]
	var n: Node3D = null
	if ResourceLoader.exists(path):
		n = (load(path) as PackedScene).instantiate() as Node3D
	if n == null:
		n = Node3D.new()
	AssetMeshes.toonify(n)
	for m: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 0.2
	return n


## Glut an der Spitze der Zigarette: kleine leuchtende Kugel und ein winziges oranges Licht.
func _add_ember(cig: Node3D) -> void:
	var tip: Vector3 = _tip_of(cig)
	var sm: SphereMesh = SphereMesh.new()
	sm.radius = 0.006
	sm.height = 0.012
	sm.radial_segments = 8
	sm.rings = 4
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = EMBER_COLOR
	mat.emission_enabled = true
	mat.emission = EMBER_COLOR
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	_ember_mat = mat
	_ember = MeshInstance3D.new()
	_ember.name = "Ember"
	_ember.mesh = sm
	_ember.position = tip
	_ember.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cig.add_child(_ember)
	_glow = OmniLight3D.new()
	_glow.name = "Glow"
	_glow.light_color = EMBER_COLOR
	_glow.omni_range = 0.22
	_glow.light_energy = 0.0
	_glow.shadow_enabled = false
	_glow.position = tip
	cig.add_child(_glow)


## Glutende der Zigarette im Gegenstands-Raum: das vom Ursprung entfernteste Ende der Hülle.
func _tip_of(n: Node3D) -> Vector3:
	var best: Vector3 = Vector3.ZERO
	for m: Node in n.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = m as MeshInstance3D
		var box: AABB = mi.get_aabb()
		for c: int in 8:
			var p: Vector3 = mi.transform * box.get_endpoint(c)
			if p.length_squared() > best.length_squared():
				best = p
	var along: Vector3 = Vector3.ZERO
	var axis: int = best.abs().max_axis_index()
	along[axis] = best[axis]
	return along


func _build_smoke() -> void:
	var tex: GradientTexture2D = GradientTexture2D.new()
	var gr: Gradient = Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	gr.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.4), Color(1, 1, 1, 0)])
	tex.gradient = gr
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = tex
	mat.disable_receive_shadows = true
	mat.no_depth_test = true
	mat.render_priority = 2
	var quad: QuadMesh = QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = SMOKE_POOL
	_smoke = MultiMeshInstance3D.new()
	_smoke.name = "Smoke"
	_smoke.multimesh = mm
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_smoke.extra_cull_margin = 2.0
	add_child(_smoke)
	_write_puffs()


# --- Pose --------------------------------------------------------------------------------


## Lage der Hand (Modellwurzel) in Kamerakoordinaten zum Zustand [param b].
func pose_of(b: ConsumeFx.Beat) -> Transform3D:
	var l: Array = LIFTS[kind]
	var p: Vector3 = (l[0] as Vector3).lerp(l[2] as Vector3, b.lift)
	var rot: Vector3 = (l[1] as Vector3).lerp(l[3] as Vector3, b.lift)
	var bs: Basis = Basis.from_euler(rot * (PI / 180.0))
	var td: Vector2 = TILT_DEG[kind]
	bs = (
		Basis(Vector3.BACK, deg_to_rad(td.y * b.tilt))
		* Basis(Vector3.RIGHT, deg_to_rad(td.x * b.tilt))
		* bs
	)
	# Beim Kippen wandert die Hand zum Gesicht, damit die Flasche im Bild bleibt.
	p += TILT_SHIFT * b.tilt
	p += AWAY_OFFSET * smoothstep(0.0, 1.0, b.away)
	return Transform3D(bs, p)


func _apply(b: ConsumeFx.Beat) -> void:
	_last_beat = b
	if _holder == null:
		return
	_holder.transform = pose_of(b)
	_holder.visible = b.active and not b.stowed
	if _item != null:
		_item.visible = b.released < 0.0 and not b.empty
	if _item_empty != null:
		_item_empty.visible = b.empty and b.released < 0.0
	if _anim != null and _anim.has_animation(&"open"):
		var span: float = _anim.get_animation(&"open").length
		_anim.play(&"open")
		_anim.seek(b.open * span, true)
		_anim.pause()
	if _ember != null:
		var flick: float = 0.85 + 0.15 * sin(time * 23.0)
		var heat: float = (0.45 + 0.9 * b.draw) * flick
		_ember.visible = b.released < 0.0
		_ember_mat.emission_energy_multiplier = 1.4 + 2.2 * b.draw
		_glow.light_energy = heat * 0.5
		_ember.scale = Vector3.ONE * (1.0 + 0.5 * b.draw)
	if b.released >= 0.0 and not _dropped:
		_start_drop(b)


# --- Wegwerfen ---------------------------------------------------------------------------


## Der Gegenstand verlässt die Hand: Start an seiner Stelle, Schwung nach vorn unten (Flasche:
## sie rutscht aus der Hand und fällt), die Kippe wird nach vorn geschnippt.
func _start_drop(b: ConsumeFx.Beat) -> void:
	_dropped = true
	var src: Node3D = _item_empty if _item_empty != null else _item
	if src == null:
		return
	var at: Transform3D = _holder.transform * src.transform
	var clone: Node3D = src.duplicate() as Node3D
	for c: Node in _drop.get_children():
		_drop.remove_child(c)
		c.free()
	clone.visible = true
	var ember: Node3D = clone.get_node_or_null("Ember") as Node3D
	if ember != null:
		ember.visible = true
	clone.transform = Transform3D.IDENTITY
	_drop.add_child(clone)
	_drop.transform = at
	var ember_on: bool = kind == ConsumeFx.KIND_SMOKE
	var glow: Node = clone.get_node_or_null("Glow")
	if glow != null:
		glow.queue_free()
	if not ember_on:
		_drop_vel = Vector3(0.05, 0.0, -0.1)
		_drop_spin = Vector3(1.4, 0.4, 0.9)
	else:
		_drop_vel = Vector3(0.12, 0.45, -0.9)
		_drop_spin = Vector3(7.0, 3.0, 4.0)
	_drop.visible = true
	_last_beat = b


func _step_drop(dt: float) -> void:
	if not _drop.visible:
		return
	_drop_vel.y -= GRAVITY * dt
	var t: Transform3D = _drop.transform
	t.origin += _drop_vel * dt
	t.basis = Basis.from_euler(_drop_spin * dt) * t.basis
	_drop.transform = t
	if t.origin.y < -1.3:
		_drop.visible = false
		if not playing and not _puffs_alive():
			visible = false


# --- Rauch -------------------------------------------------------------------------------


func _emit(b: ConsumeFx.Beat, dt: float) -> void:
	_emit_acc += (b.exhale + b.wisp) * dt
	while _emit_acc >= 1.0:
		_emit_acc -= 1.0
		if b.exhale > 0.0 and (b.wisp <= 0.0 or _rng.randf() < b.exhale / (b.exhale + b.wisp)):
			_spawn_exhale()
		else:
			_spawn_wisp()


func _next_puff() -> Puff:
	var p: Puff = _puffs[_puff_next]
	_puff_next = (_puff_next + 1) % _puffs.size()
	return p


func _spawn_exhale() -> void:
	var p: Puff = _next_puff()
	p.pos = MOUTH + Vector3(_rng.randf_range(-0.03, 0.03), _rng.randf_range(-0.01, 0.02), 0.0)
	p.vel = Vector3(
		_rng.randf_range(-0.05, 0.08), _rng.randf_range(0.04, 0.12), -_rng.randf_range(0.12, 0.25)
	)
	p.age = 0.0
	p.size = _rng.randf_range(0.025, 0.045)
	p.grow = _rng.randf_range(0.08, 0.13)
	p.alpha = _rng.randf_range(0.1, 0.17)


func _spawn_wisp() -> void:
	var p: Puff = _next_puff()
	var tip: Vector3 = (
		_holder.transform * (_item.transform * _ember.position) if _ember != null else MOUTH
	)
	p.pos = tip + Vector3(_rng.randf_range(-0.004, 0.004), 0.005, _rng.randf_range(-0.004, 0.004))
	p.vel = Vector3(
		_rng.randf_range(-0.012, 0.02),
		_rng.randf_range(0.05, 0.08),
		_rng.randf_range(-0.015, 0.005)
	)
	p.age = 0.0
	p.size = _rng.randf_range(0.012, 0.02)
	p.grow = _rng.randf_range(0.07, 0.11)
	p.alpha = _rng.randf_range(0.2, 0.3)


func _step_puffs(dt: float) -> void:
	var any: bool = false
	for p: Puff in _puffs:
		if p.age >= PUFF_LIFE:
			continue
		any = true
		p.age += dt
		# Der Rauch verwirbelt leicht und steigt langsam.
		p.vel.x += sin(p.age * 3.1 + p.pos.y * 20.0) * 0.02 * dt
		p.vel *= 1.0 - minf(0.6 * dt, 1.0)
		p.pos += p.vel * dt
	if any or visible:
		_write_puffs()


func _write_puffs() -> void:
	var mm: MultiMesh = _smoke.multimesh
	for i: int in _puffs.size():
		var p: Puff = _puffs[i]
		var life: float = clampf(p.age / PUFF_LIFE, 0.0, 1.0)
		var alive: bool = p.age < PUFF_LIFE
		var s: float = (p.size + p.grow * life) if alive else 0.0001
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * s), p.pos))
		var a: float = p.alpha * sin(PI * minf(life * 1.2, 1.0)) if alive else 0.0
		mm.set_instance_color(i, Color(0.86, 0.85, 0.82, a))
