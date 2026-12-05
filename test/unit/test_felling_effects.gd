extends GutTest
## Fäll-Effekte, Werkzeug in der Hand und fliehende Tiere (M3 Teil C) als einzelne Nodes.

## Leiter-Stufen (M5.6b, Reihenfolge aus balance.json): rostige Axt, Axt, Kettensäge.
const RUSTY_AXE: int = 7
const AXE: int = 8
const CHAINSAW: int = 10

var map: AssetMap


func before_all() -> void:
	map = AssetMap.shared()


func _tree_mesh() -> Mesh:
	return AssetMeshes.mesh_for("tree_canopy_a_mid", map)


func test_tree_falls_bounces_and_vanishes() -> void:
	var fx: FellingEffects = FellingEffects.new()
	add_child_autofree(fx)
	var basis: Basis = Basis(Vector3.UP, 0.4).scaled(Vector3(1.1, 1.2, 1.1))
	assert_true(
		fx.fall_tree(_tree_mesh(), Color.GREEN, Vector3(5, 0, 3), basis, Vector3.RIGHT, 14.0)
	)
	assert_eq(fx.falling_count(), 1)
	assert_almost_eq(fx.oldest_fall_time(), 0.0, 1e-9)
	watch_signals(fx)
	fx.seek((FallMotion.WINDUP + FallMotion.IMPACT) * 0.5)
	var pivot: Node3D = null
	for n: Node in fx.get_children():
		if n.name.begins_with("Falling"):
			pivot = n as Node3D
	var up: Vector3 = pivot.basis.y.normalized()
	assert_gt(up.x, 0.05, "kippt in Fallrichtung")
	assert_almost_eq(up.z, 0.0, 1e-4, "nur um die Kippachse")
	gut.simulate(fx, 14, 0.05)
	assert_signal_emitted(fx, "impact")
	var params: Array = get_signal_parameters(fx, "impact")
	var hit: Vector3 = params[0]
	assert_gt(hit.x, 5.0, "Staub dort, wo die Krone aufschlägt")
	var expect: Vector3 = Vector3(5, 0, 3) + Vector3.RIGHT * 14.0 * FellingEffects.IMPACT_REACH
	assert_almost_eq(hit, expect, Vector3.ONE * 1e-3, "Skalierung nicht doppelt")
	gut.simulate(fx, 60, 0.05)
	assert_eq(fx.falling_count(), 0, "verschwindet")
	assert_eq(fx.oldest_fall_time(), -1.0)


func test_falling_is_capped_and_cleared() -> void:
	var fx: FellingEffects = FellingEffects.new()
	add_child_autofree(fx)
	for i: int in FellingEffects.MAX_FALLING:
		assert_true(
			fx.fall_tree(_tree_mesh(), Color.GREEN, Vector3(i, 0, 0), Basis(), Vector3.BACK, 12.0)
		)
	assert_false(fx.fall_tree(_tree_mesh(), Color.GREEN, Vector3.ZERO, Basis(), Vector3.BACK, 12.0))
	assert_false(fx.fall_tree(null, Color.GREEN, Vector3.ZERO, Basis(), Vector3.BACK, 12.0))
	fx.clear()
	assert_eq(fx.falling_count(), 0)


func test_chips_and_dust_emit_from_pools() -> void:
	var fx: FellingEffects = FellingEffects.new()
	add_child_autofree(fx)
	fx.chips(Vector3(1, 1, 1), Vector3.BACK)
	fx.chips(Vector3(1, 1, 1), Vector3.BACK, 30.0)
	fx.dust(Vector3(2, 0, 2))
	fx.dust(Vector3(2, 0, 2), 40.0, true)
	var emitting: int = 0
	var big: float = 0.0
	for n: Node in fx.get_children():
		var p: CPUParticles3D = n as CPUParticles3D
		if p != null and p.emitting:
			emitting += 1
			big = maxf(big, p.scale_amount_max)
	# Je Treffer Splitter, Staubflocke und Blitz; dazu zweimal Staub.
	assert_eq(emitting, 8, "Späne und Staub aus den Pools")
	assert_gt(big, 20.0, "aus der Höhe in Bildgröße")
	fx.clear()


## Treffer-Effekte (2026-11-30): dünne Splitter statt Kisten, je Werkzeug skaliert, mit
## Staubflocke und kurzem Blitz; Meshes geteilt, für Screenshots anhaltbar.
func test_hit_uses_thin_shards_scaled_per_tool() -> void:
	var fx: FellingEffects = FellingEffects.new()
	add_child_autofree(fx)
	var pick: HitFx.Profile = HitFx.profile(ToolSwing.Style.POKE)
	var axe: HitFx.Profile = HitFx.profile(ToolSwing.Style.AXE)
	fx.hit(Vector3(0, 1, 0), Vector3.BACK, pick)
	fx.hit(Vector3(0, 1, 0), Vector3.BACK, axe)
	var shards: Array[CPUParticles3D] = []
	var meshes: Dictionary[Mesh, bool] = {}
	for n: Node in fx.get_children():
		var p: CPUParticles3D = n as CPUParticles3D
		if p == null:
			continue
		if not String(p.name).begins_with("Dust"):
			assert_false(p.mesh is BoxMesh, "keine Kisten (%s)" % p.name)
			meshes[p.mesh] = true
		if String(p.name).begins_with("Chips") and p.emitting:
			shards.append(p)
	assert_eq(meshes.size(), 3, "Splitter, Flocke und Blitz teilen sich je ein Mesh")
	assert_eq(shards.size(), 2)
	assert_lt(shards[0].amount, shards[1].amount, "Zahnstocher: weniger Splitter")
	assert_lt(shards[0].scale_amount_max, shards[1].scale_amount_max, "Zahnstocher: winzig")
	assert_true(shards[0].particle_flag_align_y, "Splitter zeigen in Flugrichtung")
	var box: AABB = FellingEffects.shard_mesh().get_aabb()
	assert_gt(box.size.y, box.size.x * 3.0, "länglich")
	assert_gt(box.size.y, box.size.z * 3.0, "dünn")
	fx.seek_hits(0.1)
	assert_true(shards[1].emitting, "angehalten, nicht beendet")
	fx.clear()
	for p: CPUParticles3D in shards:
		assert_false(p.emitting)


## Fällkerbe (2026-11-30): flache V-Kerbe auf der sichtbaren Rinde statt eines Keils, der als
## Kasten aus dem Stamm ragte; wächst mit dem Fortschritt, sitzt auf der Seite des Treffers.
func test_notch_follows_bark_and_grows() -> void:
	var mesh: Mesh = _tree_mesh()
	var basis: Basis = Basis(Vector3.UP, 0.7).scaled(Vector3(1.2, 1.1, 1.2))
	var toward: Vector3 = Vector3(1, 0, 1).normalized()
	var r: float = NotchShape.surface_radius(mesh, basis, toward, 0.8, -1.0)
	assert_gt(r, 0.05, "Rinde gefunden (kein Ersatzwert)")
	var small: ArrayMesh = NotchShape.build(mesh, basis, toward, 0.8, 0.1, 0.5)
	var big: ArrayMesh = NotchShape.build(mesh, basis, toward, 0.8, 0.9, 0.5)
	assert_gt(big.get_aabb().size.length(), small.get_aabb().size.length(), "wächst")
	var verts: PackedVector3Array = big.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var center: Vector3 = Vector3.ZERO
	for v: Vector3 in verts:
		center += v
		var flat: Vector3 = Vector3(v.x, 0.0, v.z)
		var bark: float = NotchShape.surface_radius(mesh, basis, flat.normalized(), v.y, -1.0)
		assert_lte(flat.length(), bark + NotchShape.LIFT + 1e-3, "ragt nicht aus der Rinde")
		if is_failing():
			return
	center /= verts.size()
	assert_gt(Vector3(center.x, 0.0, center.z).normalized().dot(toward), 0.9, "Seite des Treffers")
	var cols: PackedColorArray = big.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var dark: bool = false
	var sap: bool = false
	for c: Color in cols:
		# Vertex-Farben liegen als 8 bit vor.
		dark = dark or _near(c, NotchShape.COLOR_DARK)
		sap = sap or _near(c, NotchShape.COLOR_SAP)
	assert_true(dark, "dunkle Öffnung")
	assert_true(sap, "Splintholz-Rand")
	assert_eq(NotchShape.surface_radius(null, basis, toward, 0.8, 0.42), 0.42, "Ersatzradius")


func _near(a: Color, b: Color) -> bool:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() < 0.01


func test_hit_profiles_grow_along_the_tool_ladder() -> void:
	var order: Array[ToolSwing.Style] = [
		ToolSwing.Style.POKE,
		ToolSwing.Style.SLICE,
		ToolSwing.Style.CHOP,
		ToolSwing.Style.AXE,
		ToolSwing.Style.HEAVY
	]
	for i: int in order.size() - 1:
		var a: HitFx.Profile = HitFx.profile(order[i])
		var b: HitFx.Profile = HitFx.profile(order[i + 1])
		assert_lt(a.length, b.length, "Splitter wachsen (%d)" % i)
		assert_lte(a.shards, b.shards)
		assert_lt(a.speed, b.speed)
		assert_lt(a.flash_size, b.flash_size)
	var saw: HitFx.Profile = HitFx.profile(ToolSwing.Style.SAW)
	assert_true(saw.stream, "Kettensäge: Sägemehl-Strahl")
	assert_gt(saw.shards, HitFx.profile(ToolSwing.Style.HEAVY).shards)
	assert_lt(saw.length, HitFx.profile(ToolSwing.Style.AXE).length, "feines Mehl")
	assert_lte(saw.shards, HitFx.MAX_SHARDS)
	var kinds: HitFx.Profile = HitFx.for_strike(ToolSwing.Kind.HARVESTER, ToolSwing.Style.POKE)
	assert_eq(kinds, saw, "Fällkopf sägt")
	assert_eq(
		HitFx.for_strike(ToolSwing.Kind.AXE, ToolSwing.Style.POKE),
		HitFx.profile(ToolSwing.Style.POKE)
	)


func test_held_tool_levels_swing_and_wobble() -> void:
	var tool: HeldTool = HeldTool.new()
	add_child_autofree(tool)
	assert_eq(String(tool.name), "Tool")
	assert_eq(tool.level, 0)
	assert_eq(tool.tool_id, "toothpick", "Start mit dem Zahnstocher")
	assert_eq(tool.style, ToolSwing.Style.POKE)
	assert_not_null(tool.find_child("Head", true, false), "Werkzeug als eigenes Teil")
	var rest: Basis = tool.basis
	tool.swing()
	assert_true(tool.is_swinging())
	tool.advance(ToolSwing.duration(ToolSwing.Style.POKE) * 0.4, 0.0, 0.0)
	assert_false(tool.basis.is_equal_approx(rest), "Stochern bewegt den Zahnstocher")
	assert_eq(tool.wobble_angle(), 0.0, "der Zahnstocher wackelt nicht")
	tool.advance(1.0, 0.0, 0.0)
	assert_false(tool.is_swinging())
	tool.set_level(RUSTY_AXE)
	assert_eq(tool.tool_id, "rusty_axe")
	assert_eq(tool.style, ToolSwing.Style.AXE)
	tool.swing()
	tool.advance(ToolSwing.AXE_HIT + 0.04, 0.0, 0.0)
	assert_ne(tool.wobble_angle(), 0.0, "rostige Axt: Kopf schlackert")
	tool.set_level(AXE)
	tool.swing()
	tool.advance(0.3, 0.0, 0.0)
	assert_eq(tool.wobble_angle(), 0.0, "die Axt sitzt fest")
	tool.set_level(CHAINSAW)
	assert_eq(tool.style, ToolSwing.Style.SAW)
	assert_eq(tool.kind, ToolSwing.Kind.SAW)
	assert_true(tool.has_user_model(), "eigene Kettensäge")
	# M5.6b: Kettensäge der Werkzeug-Leiter; gehalten läuft der Motor („idle_running“), beim
	# Sägen „strike“, am Auspuff qualmt es.
	var saw_ap: AnimationPlayer = (
		tool.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	)
	tool.advance(0.01, 0.0, 0.0)
	assert_eq(saw_ap.current_animation, "idle_running")
	assert_not_null(tool.find_child("ExhaustSmoke", true, false), "Abgas am Auspuff")
	tool.swing()
	tool.advance(0.01, 0.0, 0.0)
	assert_eq(saw_ap.current_animation, "strike", "Kette läuft beim Sägen")
	tool.advance(ToolSwing.SAW_DURATION + 0.1, 0.0, 0.0)
	tool.inspect()
	tool.advance(0.01, 0.0, 0.0)
	assert_eq(saw_ap.current_animation, "inspect", "Begutachten nicht vom Motor überspielt")
	tool.advance(ToolSwing.INSPECT_DURATION, 0.0, 0.0)
	tool.set_level(99)
	assert_eq(tool.level, HeldTool.levels() - 1, "begrenzt")
	var rest_z: float = tool.rest_transform().origin.z
	tool.seek_swing(ToolSwing.SAW_DURATION * 0.5)
	assert_lt(tool.position.z, rest_z, "Säge drückt nach vorn")


## M5.6b: jede Leiter-Stufe hat ihr Ego-Werkzeug (Platzhalter oder eigenes Modell) und ihre
## eigene Bewegung; Scheren schnappen auf und zu, nach dem Kauf wird begutachtet.
func test_ladder_tools_have_own_models_and_motions() -> void:
	var defs: Defs = Defs.load_file()
	var am: AssetMap = AssetMap.shared()
	assert_eq(am.held_tools.size(), defs.tools.size(), "ein Ego-Werkzeug je Stufe")
	var tool: HeldTool = HeldTool.new()
	add_child_autofree(tool)
	for i: int in defs.tools.size():
		assert_eq(am.held_tools[i].tool, defs.tools[i].id, "Reihenfolge wie balance.json")
		tool.set_level(i)
		assert_eq(tool.tool_id, defs.tools[i].id)
		var meshes: Array[Node] = tool.find_children("*", "MeshInstance3D", true, false)
		assert_false(meshes.is_empty(), "%s sichtbar" % defs.tools[i].id)
		var start: Transform3D = tool.transform
		tool.swing()
		tool.advance(ToolSwing.duration(tool.style) * 0.45, 0.0, 0.0)
		assert_false(tool.transform.is_equal_approx(start), "%s schlägt" % defs.tools[i].id)
		tool.advance(2.0, 0.0, 0.0)
	tool.set_level(1)
	assert_eq(tool.style, ToolSwing.Style.SNIP, "Bastelschere schnippelt")
	if tool.has_user_model():
		# Eigenes Modell: die Schneiden bewegt die Aktion „strike“.
		var ap: AnimationPlayer = (
			tool.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		)
		assert_false(tool.has_jaw(), "eigenes Modell ohne Platzhalter-Hälfte")
		tool.swing()
		tool.advance(0.01, 0.0, 0.0)
		assert_eq(ap.current_animation, "strike", "Schere schnappt per Aktion")
	else:
		assert_true(tool.has_jaw(), "Schere mit beweglicher Hälfte")
		var rest_open: float = tool.jaw_open()
		tool.swing()
		tool.advance(ToolSwing.duration(ToolSwing.Style.SNIP) * 0.38, 0.0, 0.0)
		assert_gt(tool.jaw_open(), rest_open, "geht auf")
		tool.advance(ToolSwing.duration(ToolSwing.Style.SNIP) * 0.17, 0.0, 0.0)
		assert_lt(tool.jaw_open(), 0.1, "schnappt zu")
	tool.advance(1.0, 0.0, 0.0)
	var placeholder: Node3D = LadderToolModels.build("craft_scissors")
	assert_not_null(placeholder.get_node_or_null("Jaw"), "Platzhalter-Schere mit Hälfte")
	placeholder.free()
	var rest: Vector3 = tool.position
	tool.inspect()
	assert_true(tool.is_inspecting())
	tool.advance(ToolSwing.INSPECT_DURATION * 0.4, 0.0, 0.0)
	assert_gt(tool.position.distance_to(rest), 0.03, "ins Bild gehoben")
	tool.advance(ToolSwing.INSPECT_DURATION, 0.0, 0.0)
	assert_false(tool.is_inspecting())
	assert_almost_eq(tool.position, rest, Vector3.ONE * 0.02, "zurück in der Ruhe")


func test_tool_models_are_low_poly() -> void:
	for l: int in 3:
		var tris: int = AssetMeshes.triangle_count(ToolModels.axe_handle(l))
		tris += AssetMeshes.triangle_count(ToolModels.axe_head(l))
		assert_between(tris, 40, 1500, "Axt %d" % l)
	assert_between(AssetMeshes.triangle_count(ToolModels.chainsaw()), 40, 1500)
	for id: String in LadderToolModels.IDS:
		var n: Node3D = LadderToolModels.build(id)
		assert_not_null(n, id)
		var tris: int = 0
		for mi: Node in n.find_children("*", "MeshInstance3D", true, false):
			tris += AssetMeshes.triangle_count((mi as MeshInstance3D).mesh)
		assert_between(tris, 20, 1500, "Platzhalter %s" % id)
		n.free()
	assert_null(LadderToolModels.build("unbekannt"))


func test_animals_flee_with_animation_and_despawn() -> void:
	var animals: FleeingAnimals = FleeingAnimals.new()
	add_child_autofree(animals)
	assert_true(animals.notice_felling(Vector3.ZERO, Vector3.FORWARD, 30.0), "erstes Fällen")
	assert_eq(animals.alive_count(), 1)
	assert_false(animals.notice_felling(Vector3.ZERO, Vector3.FORWARD, 30.0), "Pause dazwischen")
	var node: Node3D = null
	for n: Node in animals.get_children():
		node = n as Node3D
	var ap: AnimationPlayer = node.find_children("*", "AnimationPlayer", true, false)[0]
	assert_true(ap.is_playing(), "Galopp läuft")
	assert_eq(ap.get_animation(ap.current_animation).loop_mode, Animation.LOOP_LINEAR)
	var start: Vector3 = node.position
	assert_almost_eq(Vector2(start.x, start.z).length(), 30.0 + FleePath.EDGE_OFFSET, 0.01)
	assert_lt(start.z, 0.0, "vor dem Spieler")
	gut.simulate(animals, 10, 0.1)
	assert_gt(Vector2(node.position.x, node.position.z).length(), 30.0 + FleePath.EDGE_OFFSET)
	assert_between(node.scale.x, 0.05, 2.0, "auf Zielhöhe normiert")
	gut.simulate(animals, 60, 0.1)
	assert_eq(animals.alive_count(), 0, "im Wald verschwunden")
	assert_true(animals.spawn(Vector3.ZERO, Vector3.FORWARD, 20.0))
	animals.seek(1.0)
	animals.clear()
	assert_eq(animals.alive_count(), 0)
