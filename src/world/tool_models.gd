class_name ToolModels
extends RefCounted
## Werkzeuge der Ego-Sicht im Low-Poly-Stil der Quaternius-Pakete (M3 Teil C, M5 Teil B neu
## gebaut): kräftige, abgeschrägte Formen, flache Toon-Schattierung, wenige satte Farben.
## Die Pakete enthalten keine Axt und keine Säge (auch das Medieval-Kit nicht, siehe
## docs/CREDITS.md), deshalb prozedural mit [ToonMesh].
##
## Werkzeug je Aufstiegsstufe ([method ToolSwing.kind_for]):
## - zu Fuß je Klick-Werkzeug aus balance.json (M5.6b, Werkzeug-Leiter): Modell und Bewegung
##   stehen in `data/asset_map.json` (`held_tools`, [method held_scene]); fehlt das eigene
##   Modell, gibt es einen Platzhalter ([LadderToolModels]) bzw. für Axt und Kettensäge die
##   prozeduralen Modelle unten (Axt-Stil 0 matt mit Klebeband, 1 rostig, 2 Stahl);
## - Harvester-Kabine: Fällkopf am Kranarm ([method harvester_head], [method crane_boom]);
## - ab dem Hubsteiger: Tablet mit der Freigabe-App (das Management rodet per Fingertipp,
##   [method tablet]).
##
## Koordinaten (m): Axtgriff entlang +Y (Fuß bei y ≈ −0,33), Schneide nach +X, Dicke
## entlang Z. Der Axtkopf ist ein eigenes Mesh ([method axe_head]), damit er wackeln kann.

const WOOD: Color = Color(0.78, 0.52, 0.29)
const WOOD_DARK: Color = Color(0.52, 0.31, 0.17)
const WOOD_GRAIN: Color = Color(0.68, 0.43, 0.23)
const TAPE: Color = Color(0.84, 0.86, 0.82)
const STEEL_DULL: Color = Color(0.55, 0.58, 0.62)
const STEEL_RUST: Color = Color(0.72, 0.42, 0.24)
const RUST_SPOT: Color = Color(0.55, 0.27, 0.15)
const STEEL: Color = Color(0.7, 0.8, 0.9)
const EDGE_BRIGHT: Color = Color(0.95, 0.98, 1.0)
const PAINT_RED: Color = Color(0.88, 0.25, 0.22)
const STICKER: Color = Color(1.0, 0.84, 0.25)
const GRIP_BLACK: Color = Color(0.17, 0.18, 0.22)
const SAW_ORANGE: Color = Color(0.98, 0.55, 0.16)
const SAW_CREAM: Color = Color(0.98, 0.9, 0.74)
const SAW_DARK: Color = Color(0.2, 0.22, 0.27)
const SAW_BAR: Color = Color(0.72, 0.76, 0.8)
const HARVESTER_PAINT: Color = Color(0.95, 0.5, 0.2)
const HARVESTER_DARK: Color = Color(0.3, 0.34, 0.44)
const HARVESTER_STEEL: Color = Color(0.66, 0.7, 0.75)
const TABLET_SHELL: Color = Color(0.17, 0.2, 0.3)
const TABLET_SCREEN: Color = Color(0.86, 0.97, 0.92)
const TABLET_BUTTON: Color = Color(0.25, 0.8, 0.42)
const TABLET_ACCENT: Color = Color(0.98, 0.62, 0.3)
const TABLET_BARS: Color = Color(0.36, 0.64, 0.95)
## Eigene Ego-Werkzeuge des Users (M5.5b, `assets/models/tools/`, CC0): Ursprung am Griff, Werkzeug
## nach −Z, Echtmaßstab. [method user_tool] dreht sie in die Konvention oben (Griff +Y bzw.
## Schwert +X); fehlt ein Modell, bleibt das prozedurale.
const AXE_BASIC: String = "res://assets/models/tools/axe_basic.glb"
const AXE_STEEL: String = "res://assets/models/tools/axe_steel.glb"
const CHAINSAW: String = "res://assets/models/tools/chainsaw.glb"
const TABLET: String = "res://assets/models/tools/tablet.glb"
## Rostige Axt (Stufe 1): die einfache Axt, rostrot getönt.
const RUST_TINT: Color = Color(1.0, 0.72, 0.56)
## Höhe des Kopfes am Griff (m).
const HEAD_Y: float = 0.25
## Fällkopf: Abstand vom Kranarm-Ende (m) und Länge des Schwerts.
const HARVESTER_BAR: float = 0.95


## Material für alle Werkzeuge (Toon-Licht, Vertex-Farben, kein Nebel, keine Schatten).
static func material() -> Material:
	return ToonMesh.material()


## Eigenes Werkzeug-Modell (Szene, Toon-Material, ohne Schatten) für Axt-Stufe bzw. Art,
## gedreht in die Konvention dieser Klasse; null, wenn das Modell fehlt. [param kind]:
## "axe" (mit [param level] 0..2), "saw" oder "tablet". Die Animationen (Motorsäge Idle/Cut,
## Tablet Press) laufen als Schleife bzw. einmal ([method play]).
static func user_tool(kind: String, level: int = 0) -> Node3D:
	var path: String = AXE_STEEL if level >= 2 else AXE_BASIC
	var xf: Transform3D = Transform3D(
		(
			Basis(Vector3.UP, PI)
			* Basis(Vector3.RIGHT, PI * 0.5)
			* Basis.from_scale(Vector3.ONE * 0.85)
		),
		Vector3(0.0, -0.3, 0.0)
	)
	match kind:
		"saw":
			path = CHAINSAW
			# Schwert von −Z nach +X, Griff am Ursprung.
			xf = Transform3D(Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * 0.75), Vector3.ZERO)
		"tablet":
			path = TABLET
			# Griff rechts am Ursprung: auf die Mitte schieben und an die Größe anpassen.
			xf = Transform3D(Basis.from_scale(Vector3.ONE * 0.6), Vector3(0.1, 0.0, 0.0))
	if not ResourceLoader.exists(path):
		return null
	var model: Node3D = (load(path) as PackedScene).instantiate() as Node3D
	AssetMeshes.toonify(model)
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if kind == "axe" and level == 1:
			_tint(mi, RUST_TINT)
	var adapter: Node3D = Node3D.new()
	adapter.name = "Model_" + kind
	adapter.transform = xf
	adapter.add_child(model)
	for ap: Node in model.find_children("*", "AnimationPlayer", true, false):
		for anim_name: StringName in (ap as AnimationPlayer).get_animation_list():
			var a: Animation = (ap as AnimationPlayer).get_animation(anim_name)
			a.loop_mode = Animation.LOOP_NONE if anim_name == "Press" else Animation.LOOP_LINEAR
	return adapter


## Spielt [param anim] am eigenen Werkzeug [param root] (falls vorhanden und nicht schon
## aktiv; [param restart]: von vorn, z. B. Tablet-Tipp).
static func play(root: Node, anim: String, restart: bool = false) -> void:
	if root == null:
		return
	var list: Array[Node] = root.find_children("*", "AnimationPlayer", true, false)
	if list.is_empty():
		return
	var ap: AnimationPlayer = list[0] as AnimationPlayer
	if not ap.has_animation(anim):
		return
	if restart or ap.current_animation != anim:
		ap.stop()
		ap.play(anim)


## Eigenes Modell eines Leiter-Werkzeugs ([param def] aus `asset_map.json` `held_tools`) in der
## Konvention dieser Klasse (Griff am Ursprung, Werkzeug +Y bzw. Schwert +X bei der Säge);
## null, wenn die Datei fehlt. Die Ruhe-Animation läuft als Schleife, Schlag und Begutachten
## einmal (bei der Kettensäge läuft der Schlag als Schleife, solange geschnitten wird, und am
## Empty `exhaust` qualmt der Auspuff, [method exhaust_smoke]).
static func held_scene(def: AssetMap.HeldToolDef) -> Node3D:
	if def == null or not ResourceLoader.exists(def.model):
		return null
	var xf: Transform3D = Transform3D(Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, PI * 0.5))
	if def.motion == "motor":
		xf = Transform3D(Basis(Vector3.UP, -PI * 0.5).scaled(Vector3.ONE * 0.75), Vector3.ZERO)
	elif def.model == AXE_BASIC or def.model == AXE_STEEL:
		xf = Transform3D(xf.basis * Basis.from_scale(Vector3.ONE * 0.85), Vector3(0.0, -0.3, 0.0))
	var model: Node3D = (load(def.model) as PackedScene).instantiate() as Node3D
	AssetMeshes.toonify(model)
	for n: Node in model.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if def.tint == "rust":
			_tint(mi, RUST_TINT)
	var adapter: Node3D = Node3D.new()
	adapter.name = "Model_" + def.tool
	adapter.transform = xf
	adapter.add_child(model)
	var strike: String = def.actions.get("strike", "")
	var idle: String = def.actions.get("idle", "")
	for ap: Node in model.find_children("*", "AnimationPlayer", true, false):
		for anim_name: StringName in (ap as AnimationPlayer).get_animation_list():
			var a: Animation = (ap as AnimationPlayer).get_animation(anim_name)
			var looped: bool = (
				String(anim_name) == idle or (def.motion == "motor" and String(anim_name) == strike)
			)
			a.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
	var exhaust: Node3D = model.find_child("exhaust", true, false) as Node3D
	if def.motion == "motor" and exhaust != null:
		exhaust.add_child(exhaust_smoke())
	return adapter


## Leichte Abgasfahne am Auspuff der Kettensäge (Empty `exhaust` im Modell, M5.6b): kleine,
## graue Wölkchen, die in der Welt stehen bleiben und nach oben treiben.
static func exhaust_smoke() -> CPUParticles3D:
	var p: CPUParticles3D = CPUParticles3D.new()
	p.name = "ExhaustSmoke"
	p.amount = 10
	p.lifetime = 0.9
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 0.08
	p.initial_velocity_max = 0.2
	p.gravity = Vector3(0.0, 0.25, 0.0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var puff: SphereMesh = SphereMesh.new()
	puff.radius = 0.012
	puff.height = 0.024
	puff.radial_segments = 6
	puff.rings = 3
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	puff.material = mat
	p.mesh = puff
	var fade: Gradient = Gradient.new()
	fade.colors = PackedColorArray([Color(0.75, 0.75, 0.72, 0.55), Color(0.85, 0.85, 0.82, 0.0)])
	p.color_ramp = fade
	var grow: Curve = Curve.new()
	grow.add_point(Vector2(0.0, 0.5))
	grow.add_point(Vector2(1.0, 1.0))
	p.scale_amount_curve = grow
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p


## Hat die Szene [param root] die Animation [param anim]?
static func has_animation(root: Node, anim: String) -> bool:
	if root == null or anim == "":
		return false
	for ap: Node in root.find_children("*", "AnimationPlayer", true, false):
		if (ap as AnimationPlayer).has_animation(anim):
			return true
	return false


static func _tint(mi: MeshInstance3D, tint: Color) -> void:
	for si: int in mi.mesh.get_surface_count():
		var m: ShaderMaterial = mi.get_active_material(si) as ShaderMaterial
		if m != null:
			var t: ShaderMaterial = m.duplicate() as ShaderMaterial
			var c: Color = t.get_shader_parameter("albedo")
			t.set_shader_parameter("albedo", c * tint)
			mi.set_surface_override_material(si, t)


## Griff der Axt für [param level] (0..2): leicht geschwungener Stiel mit Maserung und
## Knauf; stumpfe Axt mit Klebeband, Stahlaxt rot lackiert mit Griffband.
static func axe_handle(level: int) -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var l: int = clampi(level, 0, 2)
	var wood: Color = WOOD if l < 2 else PAINT_RED
	var pts: Array[Vector3] = []
	for i: int in 8:
		var u: float = float(i) / 7.0
		pts.append(Vector3(sin(u * PI) * 0.014 - u * 0.01, lerpf(-0.33, HEAD_Y + 0.06, u), 0.0))
	for i: int in pts.size() - 1:
		var r0: float = lerpf(0.022, 0.018, float(i) / 7.0)
		var r1: float = lerpf(0.022, 0.018, float(i + 1) / 7.0)
		var c: Color = wood if i % 2 == 0 else (WOOD_GRAIN if l < 2 else wood.darkened(0.06))
		m.tube(pts[i], pts[i + 1], r0, r1, 8, c)
	# Knauf (verdickt, abgeschrägt).
	m.tube(pts[0] + Vector3(0, -0.03, 0), pts[0] + Vector3(0, 0.005, 0), 0.03, 0.025, 8, WOOD_DARK)
	match l:
		0:
			# Geflickt: zwei schiefe Lagen Klebeband in der Mitte.
			m.tube(Vector3(0.01, -0.01, 0.0), Vector3(0.014, 0.035, 0.0), 0.026, 0.025, 8, TAPE)
			m.tube(Vector3(0.014, 0.04, 0.0), Vector3(0.016, 0.07, 0.0), 0.025, 0.025, 8, TAPE)
		1:
			# Abgegriffene Stelle.
			m.tube(pts[1], pts[2], 0.0235, 0.022, 8, WOOD_DARK.lightened(0.1))
		2:
			m.tube(
				pts[0] + Vector3(0, 0.004, 0),
				pts[0] + Vector3(0.004, 0.17, 0),
				0.026,
				0.024,
				8,
				GRIP_BLACK
			)
			m.tube(
				pts[0] + Vector3(0.004, 0.17, 0),
				pts[0] + Vector3(0.005, 0.185, 0),
				0.027,
				0.027,
				8,
				EDGE_BRIGHT
			)
	return m.commit()


## Kopf der Axt für [param level] (0..2), Ursprung im Auge (auf dem Griff bei
## [constant HEAD_Y]).
static func axe_head(level: int) -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var l: int = clampi(level, 0, 2)
	var body: Color = [STEEL_DULL, STEEL_RUST, STEEL][l]
	var edge: Color = [STEEL_DULL.lightened(0.2), STEEL_RUST.lightened(0.3), EDGE_BRIGHT][l]
	# Auge um den Griff und Nacken (abgeschrägt).
	m.bevel_box(Vector3(-0.006, 0.0, 0.0), Vector3(0.08, 0.095, 0.056), 0.012, body.darkened(0.06))
	m.bevel_box(Vector3(-0.058, 0.0, 0.0), Vector3(0.04, 0.078, 0.05), 0.01, body.darkened(0.14))
	# Blatt: verjüngt sich zur Schneide, die oben und unten ausschwingt (Bart).
	var x0: float = 0.032
	var x1: float = 0.14
	var x2: float = 0.19
	_blade(m, x0, x1, Vector2(-0.038, 0.038), Vector2(-0.072, 0.058), 0.023, 0.008, body)
	_blade(m, x1, x2, Vector2(-0.072, 0.058), Vector2(-0.088, 0.07), 0.008, 0.0018, edge)
	match l:
		0:
			# Scharten in der Schneide: dunkle Kerben. Dazu ein runder Sonderangebots-Aufkleber
			# (ohne Text) auf beiden Seiten – gekauft wurde beim Discounter.
			for y: float in [-0.045, 0.008, 0.05]:
				m.box(Vector3(x2 - 0.007, y, 0.0), Vector3(0.016, 0.014, 0.01), body.darkened(0.4))
			for sz: float in [1.0, -1.0]:
				var c: Vector3 = Vector3(0.075, -0.012, 0.0185 * sz)
				m.disc(c, Vector3(0, 0, sz), 0.022, STICKER, 12)
				m.disc(c + Vector3(0, 0, 0.0008 * sz), Vector3(0, 0, sz), 0.012, PAINT_RED, 10)
		1:
			for p: Vector3 in [
				Vector3(0.07, 0.02, 0.0), Vector3(0.11, -0.04, 0.0), Vector3(0.05, -0.02, 0.0)
			]:
				m.bevel_box(p, Vector3(0.028, 0.02, 0.024), 0.004, RUST_SPOT)
		2:
			# Polierter Streifen auf beiden Seiten und ein Firmenpunkt in Koralle.
			m.box(Vector3(0.085, 0.03, 0.0), Vector3(0.07, 0.007, 0.034), EDGE_BRIGHT)
			for sz: float in [1.0, -1.0]:
				m.disc(Vector3(0.06, -0.015, 0.0185 * sz), Vector3(0, 0, sz), 0.012, PAINT_RED, 10)
	# Keil oben im Auge.
	m.box(Vector3(-0.006, 0.05, 0.0), Vector3(0.05, 0.012, 0.014), WOOD_DARK)
	return m.commit()


## Motorsäge: abgerundetes Gehäuse, Bügelgriff, Handschutz, Anwerfgriff, Schwert mit
## Kettenzähnen; Griff unten am Ursprung, Schwert nach +X.
static func chainsaw() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	m.bevel_box(Vector3(0.0, 0.025, 0.0), Vector3(0.22, 0.14, 0.12), 0.03, SAW_ORANGE)
	m.bevel_box(Vector3(-0.015, 0.1, 0.0), Vector3(0.16, 0.04, 0.1), 0.015, SAW_CREAM)
	m.bevel_box(Vector3(-0.075, -0.025, 0.0), Vector3(0.08, 0.07, 0.125), 0.015, SAW_DARK)
	# Kühlrippen.
	for k: int in 3:
		m.box(Vector3(0.03 + 0.03 * k, 0.025, 0.061), Vector3(0.012, 0.08, 0.006), SAW_DARK)
	# Bügelgriff oben und hinterer Griff.
	m.path(
		[
			Vector3(-0.07, 0.11, 0.0),
			Vector3(-0.04, 0.21, 0.0),
			Vector3(0.05, 0.215, 0.0),
			Vector3(0.085, 0.13, 0.0)
		],
		0.016,
		6,
		SAW_DARK
	)
	m.bevel_box(Vector3(-0.17, 0.005, 0.0), Vector3(0.12, 0.04, 0.04), 0.012, SAW_DARK)
	m.bevel_box(Vector3(-0.17, 0.005, 0.0), Vector3(0.05, 0.045, 0.045), 0.01, SAW_ORANGE)
	# Handschutz vorn (schwarzer Bügel).
	m.bevel_box(Vector3(0.115, 0.13, 0.0), Vector3(0.018, 0.12, 0.13), 0.006, SAW_DARK)
	# Anwerfgriff.
	m.tube(Vector3(-0.02, 0.06, -0.065), Vector3(-0.02, 0.06, -0.085), 0.012, 0.012, 6, SAW_DARK)
	m.bevel_box(Vector3(-0.02, 0.06, -0.095), Vector3(0.05, 0.014, 0.014), 0.004, SAW_CREAM)
	# Schwert mit Kette (nach +X), Spitze rund.
	m.bevel_box(Vector3(0.29, 0.0, 0.0), Vector3(0.38, 0.062, 0.012), 0.005, SAW_BAR)
	m.tube(Vector3(0.48, 0.0, -0.006), Vector3(0.48, 0.0, 0.006), 0.031, 0.031, 10, SAW_BAR)
	for k: int in 14:
		var x: float = 0.11 + 0.027 * k
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(x, 0.036 * s, 0.0), Vector3(0.014, 0.012, 0.016), SAW_DARK)
	return m.commit()


## Fällkopf des Harvesters (Kabine): Rahmen mit Vorschubwalzen, Entastungsmessern und
## Kettenschwert; Aufhängung oben am Ursprung, Schwert nach unten (−Y), Kopf schaut nach −Z.
static func harvester_head() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	# Rotator und Aufhängung.
	m.tube(Vector3(0, 0.0, 0), Vector3(0, -0.18, 0), 0.09, 0.11, 10, HARVESTER_DARK)
	m.bevel_box(Vector3(0, -0.3, 0), Vector3(0.26, 0.16, 0.22), 0.04, HARVESTER_DARK)
	# Hauptrahmen.
	m.bevel_box(Vector3(0, -0.72, 0.0), Vector3(0.62, 0.72, 0.46), 0.09, HARVESTER_PAINT)
	m.bevel_box(Vector3(0, -0.72, 0.22), Vector3(0.5, 0.62, 0.08), 0.03, HARVESTER_DARK)
	# Warnstreifen dezent: zwei helle Bänder.
	for y: float in [-0.48, -0.96]:
		m.box(Vector3(0, y, -0.235), Vector3(0.5, 0.05, 0.01), SAW_CREAM)
	# Vorschubwalzen links und rechts (mit Stollen).
	for sx: float in [-1.0, 1.0]:
		var c: Vector3 = Vector3(0.38 * sx, -0.78, -0.18)
		m.tube(c + Vector3(0, 0.2, 0), c - Vector3(0, 0.2, 0), 0.15, 0.15, 10, HARVESTER_DARK)
		for k: int in 8:
			var a: float = TAU * float(k) / 8.0
			var d: Vector3 = Vector3(cos(a), 0.0, sin(a))
			m.box(c + d * 0.16, Vector3(0.05, 0.36, 0.05), HARVESTER_STEEL, Basis(Vector3.UP, a))
		# Entastungsmesser: gebogene Arme vorn.
		(
			m
			. path(
				[
					Vector3(0.22 * sx, -0.42, -0.2),
					Vector3(0.36 * sx, -0.36, -0.42),
					Vector3(0.16 * sx, -0.32, -0.6),
				],
				0.035,
				6,
				HARVESTER_STEEL
			)
		)
	# Kettenschwert unten, nach vorn zeigend.
	var bar_y: float = -1.12
	m.bevel_box(Vector3(0.0, bar_y, -0.52), Vector3(0.1, 0.035, HARVESTER_BAR), 0.01, SAW_BAR)
	m.tube(
		Vector3(-0.02, bar_y, -0.52 - HARVESTER_BAR * 0.5),
		Vector3(0.02, bar_y, -0.52 - HARVESTER_BAR * 0.5),
		0.05,
		0.05,
		10,
		SAW_BAR
	)
	for k: int in 16:
		var z: float = -0.1 - 0.056 * k
		for s: float in [-1.0, 1.0]:
			m.box(Vector3(0.055 * s, bar_y, z), Vector3(0.02, 0.03, 0.026), SAW_DARK)
	m.bevel_box(Vector3(0, bar_y + 0.06, -0.08), Vector3(0.3, 0.1, 0.26), 0.03, HARVESTER_DARK)
	return m.commit()


## Kranarm des Harvesters von [param base] zum Fällkopf bei [param tip] (Kabinen-
## koordinaten): Säule, Hauptausleger, Knickausleger mit Hydraulikzylindern.
static func crane_boom(base: Vector3, elbow: Vector3, tip: Vector3) -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	m.tube(base - Vector3(0, 0.4, 0), base, 0.2, 0.17, 10, HARVESTER_DARK)
	_beam(m, base, elbow, 0.13, HARVESTER_PAINT)
	_beam(m, elbow, tip, 0.1, HARVESTER_PAINT)
	m.sphere(elbow, 0.16, HARVESTER_DARK, 10, 6)
	m.sphere(tip, 0.12, HARVESTER_DARK, 10, 6)
	# Hydraulikzylinder (blank) unter den Auslegern.
	var off: Vector3 = Vector3(0, -0.2, 0)
	m.tube(base.lerp(elbow, 0.12) + off, base.lerp(elbow, 0.7) + off, 0.05, 0.05, 6, SAW_BAR)
	m.tube(elbow.lerp(tip, 0.1) + off, elbow.lerp(tip, 0.6) + off, 0.04, 0.04, 6, SAW_BAR)
	# Schläuche.
	m.path([base + Vector3(0.12, 0.1, 0), elbow + Vector3(0.12, 0.12, 0)], 0.022, 5, GRIP_BLACK)
	return m.commit()


## Tablet mit der „Freigabe“-App (ab dem Hubsteiger): abgerundete Hülle, Bildschirm mit
## großem grünem Knopf, Balkendiagramm und Statuszeile (ohne Text, i18n). Bildschirm in der
## XY-Ebene, Vorderseite +Z, Mitte am Ursprung.
static func tablet() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	var w: float = 0.2
	var h: float = 0.138
	m.bevel_box(Vector3.ZERO, Vector3(w, h, 0.016), 0.012, TABLET_SHELL)
	var z: float = 0.0085
	var n: Vector3 = Vector3.BACK
	m.poly(
		[
			Vector3(-w * 0.44, -h * 0.42, z),
			Vector3(w * 0.44, -h * 0.42, z),
			Vector3(w * 0.44, h * 0.42, z),
			Vector3(-w * 0.44, h * 0.42, z)
		],
		TABLET_SCREEN,
		n
	)
	# Kopfzeile (Firmenfarbe) und Balken (Quartalszahlen steigen).
	z += 0.0008
	m.poly(
		[
			Vector3(-w * 0.44, h * 0.3, z),
			Vector3(w * 0.44, h * 0.3, z),
			Vector3(w * 0.44, h * 0.42, z),
			Vector3(-w * 0.44, h * 0.42, z)
		],
		TABLET_ACCENT,
		n
	)
	for k: int in 4:
		var x: float = -w * 0.38 + k * w * 0.075
		var top: float = -h * 0.3 + h * (0.12 + 0.11 * k)
		m.poly(
			[
				Vector3(x, -h * 0.3, z),
				Vector3(x + w * 0.05, -h * 0.3, z),
				Vector3(x + w * 0.05, top, z),
				Vector3(x, top, z)
			],
			TABLET_BARS,
			n
		)
	return m.commit()


## Großer runder Knopf des Tablets (eigenes Mesh, damit er beim Tippen einsinkt).
static func tablet_button() -> ArrayMesh:
	var m: ToonMesh = ToonMesh.new()
	m.tube(Vector3(0, 0, 0), Vector3(0, 0, 0.006), 0.028, 0.026, 16, TABLET_BUTTON.darkened(0.2))
	m.disc(Vector3(0, 0, 0.0062), Vector3.BACK, 0.0245, TABLET_BUTTON, 16)
	m.disc(Vector3(-0.007, 0.007, 0.0065), Vector3.BACK, 0.007, TABLET_BUTTON.lightened(0.45), 8)
	return m.commit()


## Kastenträger von [param a] nach [param b] mit Fase (Kranarm).
static func _beam(m: ToonMesh, a: Vector3, b: Vector3, thick: float, col: Color) -> void:
	var d: Vector3 = b - a
	var length: float = d.length()
	if length < 1e-4:
		return
	var z: Vector3 = d / length
	var ref: Vector3 = Vector3.UP if absf(z.dot(Vector3.UP)) < 0.95 else Vector3.RIGHT
	var x: Vector3 = ref.cross(z).normalized()
	var y: Vector3 = z.cross(x).normalized()
	m.bevel_box(
		(a + b) * 0.5, Vector3(thick, thick * 1.3, length), thick * 0.25, col, Basis(x, y, z)
	)


## Blattstück zwischen [param xa] und [param xb]: Höhe (unten, oben) [param ya] bzw.
## [param yb], halbe Dicke [param za] bzw. [param zb].
static func _blade(
	m: ToonMesh, xa: float, xb: float, ya: Vector2, yb: Vector2, za: float, zb: float, col: Color
) -> void:
	var a_lo_f: Vector3 = Vector3(xa, ya.x, za)
	var a_hi_f: Vector3 = Vector3(xa, ya.y, za)
	var b_lo_f: Vector3 = Vector3(xb, yb.x, zb)
	var b_hi_f: Vector3 = Vector3(xb, yb.y, zb)
	var a_lo_b: Vector3 = Vector3(xa, ya.x, -za)
	var a_hi_b: Vector3 = Vector3(xa, ya.y, -za)
	var b_lo_b: Vector3 = Vector3(xb, yb.x, -zb)
	var b_hi_b: Vector3 = Vector3(xb, yb.y, -zb)
	m.quad(a_lo_f, b_lo_f, b_hi_f, a_hi_f, col, Vector3.BACK)
	m.quad(b_lo_b, a_lo_b, a_hi_b, b_hi_b, col.darkened(0.05), Vector3.FORWARD)
	m.quad(a_hi_f, b_hi_f, b_hi_b, a_hi_b, col.lightened(0.07), Vector3.UP)
	m.quad(b_lo_f, a_lo_f, a_lo_b, b_lo_b, col.darkened(0.09), Vector3.DOWN)
	m.quad(b_lo_f, b_lo_b, b_hi_b, b_hi_f, col.lightened(0.12), Vector3.RIGHT)
