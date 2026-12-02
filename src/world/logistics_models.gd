class_name LogisticsModels
extends RefCounted
## Low-Poly-Modelle der Werks-Logistik (M5.11 Teil 1, ohne Asset-Dateien; Baukasten [ToonMesh],
## Vertex-Farben im Stil des Mobilen Verkaufsstands [StandModel]): Händler-Bucht (Laderampe mit
## Dach und Holzstapeln), Überseekai (Betonplatte, Holzsteg auf Pfählen, Kran, Lagerhalle,
## Container), Frachtschiff, Kranausleger und Haken. Alle Maße in Metern, Fuß auf y = 0.
##
## - Bucht: lange Achse x, Vorderseite (Wagenseite) +z, Rampe am linken Ende.
## - Kai: +z zeigt ins Wasser, x entlang des Ufers; y = 0 ist die Oberkante der Betonplatte.
## - Schiff: Bug +x, Wasserlinie y = 0, Deck bei y = 1,5.

const WOOD: Color = Color(0.8, 0.56, 0.32)
const WOOD_DARK: Color = Color(0.5, 0.34, 0.2)
const PLANK: Color = Color(0.88, 0.72, 0.46)
const CREAM: Color = Color(0.96, 0.92, 0.8)
const RED: Color = Color(0.95, 0.32, 0.26)
const CONCRETE: Color = Color(0.66, 0.65, 0.62)
const GRAVEL: Color = Color(0.58, 0.52, 0.42)
const STEEL: Color = Color(0.36, 0.46, 0.56)
const YELLOW: Color = Color(0.97, 0.78, 0.2)
const BLACK: Color = Color(0.16, 0.16, 0.18)
const TEAL: Color = Color(0.2, 0.55, 0.58)
const NAVY: Color = Color(0.17, 0.25, 0.4)
const GLASS: Color = Color(0.45, 0.7, 0.85)
## Container-Farben (Reihe von Ladungen).
const BOX_COLORS: Array[Color] = [
	Color(0.2, 0.55, 0.58), Color(0.93, 0.55, 0.22), Color(0.95, 0.9, 0.78), Color(0.78, 0.3, 0.28)
]

## Schiff: Spantenpunkte (x, halbe Breite) von hinten nach vorn.
const HULL_X: Array[float] = [-13.0, -11.5, 6.0, 9.5, 12.0, 14.0]
const HULL_B: Array[float] = [2.0, 2.3, 2.3, 1.9, 1.0, 0.0]
const DECK_Y: float = 1.5
const KEEL_Y: float = -1.0
## Container-Plätze auf dem Schiff (x, z).
const SHIP_SLOTS: Array[Vector2] = [
	Vector2(-4.5, -1.1),
	Vector2(-4.5, 1.1),
	Vector2(-1.5, -1.1),
	Vector2(-1.5, 1.1),
	Vector2(1.5, -1.1),
	Vector2(1.5, 1.1),
	Vector2(4.5, -1.1),
	Vector2(4.5, 1.1)
]
## Kranausleger: Drehpunkt am Turm (Modell Kai) und Ausladung.
const CRANE_AT: Vector3 = Vector3(-3.4, 5.6, 2.4)
const CRANE_REACH: float = 7.6

static var _material: ShaderMaterial = null


## Toon-Material für Bauwerke im Gelände: Vertex-Farbe, Toon-Licht, Nebel, empfängt Schatten.
static func material() -> ShaderMaterial:
	if _material == null:
		var sh: Shader = Shader.new()
		sh.code = ToonMesh.SHADER_CODE.replace(", fog_disabled, shadows_disabled", "")
		_material = ShaderMaterial.new()
		_material.shader = sh
		_material.set_shader_parameter("toon_lit", 0.62)
		_material.set_shader_parameter("toon_shadow_level", 0.55)
		_material.set_shader_parameter("toon_rim", 0.22)
	return _material


static func _mesh(t: ToonMesh) -> ArrayMesh:
	t.st.generate_normals()
	var m: ArrayMesh = t.st.commit()
	if m.get_surface_count() > 0:
		m.surface_set_material(0, material())
	return m


# --- Händler-Bucht -------------------------------------------------------------------------------


## Warenannahme-Bucht des Holzhändlers: Platte mit Rampe, rot-cremefarbenes Dach, Annahmeluke und
## Holzstapel. Die Wagen stehen vor der +z-Kante.
static func bay() -> ArrayMesh:
	var t: ToonMesh = ToonMesh.new()
	# Platz und Platte.
	t.box(Vector3(0.0, -0.25, 1.0), Vector3(15.0, 0.5, 13.0), GRAVEL)
	t.bevel_box(Vector3(0.0, 0.5, -0.3), Vector3(8.6, 1.0, 3.6), 0.06, CONCRETE)
	t.box(Vector3(0.0, 0.55, 1.55), Vector3(8.7, 0.9, 0.16), WOOD_DARK)
	for x: float in [-3.6, 0.0, 3.6]:
		t.box(Vector3(x, 0.42, 1.78), Vector3(0.5, 0.3, 0.16), BLACK)
	# Rampe am linken Ende (drei Stufen).
	for i: int in 3:
		var h: float = 0.32 * float(3 - i)
		t.box(
			Vector3(-5.2 - float(i) * 0.7, h * 0.5, 0.4),
			Vector3(0.7, h, 2.2),
			CONCRETE.darkened(0.05)
		)
	# Rückwand mit Annahmeluke, Theke und Laterne.
	t.box(Vector3(0.0, 2.2, -1.95), Vector3(8.6, 2.4, 0.16), WOOD)
	for i: int in 9:
		t.box(Vector3(-4.0 + float(i), 2.2, -1.85), Vector3(0.05, 2.4, 0.04), WOOD_DARK)
	t.box(Vector3(1.4, 2.2, -1.86), Vector3(2.4, 1.1, 0.06), BLACK)
	t.box(Vector3(1.4, 1.6, -1.55), Vector3(2.7, 0.1, 0.6), WOOD_DARK)
	t.box(Vector3(1.4, 2.85, -1.55), Vector3(2.8, 0.06, 0.5), RED)
	t.box(Vector3(-2.4, 1.7, -1.7), Vector3(0.9, 1.4, 0.2), CREAM.darkened(0.1))
	t.sphere(Vector3(3.3, 3.1, -1.6), 0.18, Color(1.0, 0.86, 0.5), 6, 4)
	# Pfosten und Dach (Streifen wie am Verkaufsstand).
	for sx: float in [-4.1, 4.1]:
		t.tube(Vector3(sx, 1.0, 1.4), Vector3(sx, 3.6, 1.4), 0.09, 0.09, 6, WOOD_DARK)
	var w: float = 9.4 / 8.0
	for i: int in 8:
		t.box(
			Vector3(-4.7 + w * (float(i) + 0.5), 3.75, -0.3),
			Vector3(w, 0.09, 4.4),
			RED if i % 2 == 0 else CREAM,
			Basis(Vector3.RIGHT, deg_to_rad(-6.0))
		)
	t.box(Vector3(0.0, 3.45, 1.85), Vector3(9.4, 0.5, 0.08), CREAM)
	t.box(Vector3(0.0, 3.45, 1.88), Vector3(9.0, 0.34, 0.05), RED)
	# Waren: Bretterstapel, Kisten, Fässer.
	_planks(t, Vector3(-2.7, 1.0, -0.2), 4)
	_planks(t, Vector3(-0.2, 1.0, 0.0), 3)
	for i: int in 3:
		var cy: float = 1.2 + 0.4 * float(i)
		t.box(Vector3(3.0, cy, 0.4), Vector3(0.9, 0.4, 0.9), WOOD.lightened(0.1 * float(i)))
		t.box(Vector3(3.0, cy, 0.4), Vector3(0.95, 0.06, 0.95), WOOD_DARK)
	for k: int in 2:
		var bx: float = 4.7 + 0.2 * float(k)
		var bz: float = -0.6 + float(k) * 0.9
		t.tube(Vector3(bx, 1.0, bz), Vector3(bx, 1.8, bz), 0.32, 0.32, 8, TEAL)
		t.tube(Vector3(bx, 1.4, bz), Vector3(bx, 1.5, bz), 0.34, 0.34, 8, BLACK, false)
	# Waage und Schild auf dem Platz.
	t.box(Vector3(-5.3, 0.05, 3.9), Vector3(1.3, 0.12, 1.1), STEEL)
	t.box(Vector3(-5.3, 0.14, 3.9), Vector3(1.0, 0.04, 0.8), CREAM)
	t.tube(Vector3(6.6, 0.0, 4.2), Vector3(6.6, 2.4, 4.2), 0.06, 0.06, 6, WOOD_DARK)
	# Schild: Holzrahmen, cremefarbene Tafel mit drei Brettern als Zeichen.
	t.box(Vector3(6.6, 2.2, 4.2), Vector3(1.4, 0.85, 0.08), WOOD_DARK)
	t.box(Vector3(6.6, 2.2, 4.25), Vector3(1.25, 0.7, 0.05), CREAM)
	for i: int in 3:
		t.box(
			Vector3(6.6, 2.0 + 0.2 * float(i), 4.29),
			Vector3(0.9, 0.13, 0.04),
			PLANK.darkened(0.08 * float(i))
		)
	return _mesh(t)


## Bretterstapel: [param layers] Lagen mit Zwischenhölzern, Fuß bei [param at].
static func _planks(t: ToonMesh, at: Vector3, layers: int) -> void:
	for i: int in layers:
		var y: float = at.y + 0.13 + 0.26 * float(i)
		t.box(Vector3(at.x, y, at.z), Vector3(2.0, 0.2, 1.1), PLANK.darkened(0.04 * float(i % 2)))
		t.box(Vector3(at.x - 0.8, y - 0.12, at.z), Vector3(0.12, 0.06, 1.1), WOOD_DARK)
		t.box(Vector3(at.x + 0.8, y - 0.12, at.z), Vector3(0.12, 0.06, 1.1), WOOD_DARK)
	t.box(Vector3(at.x, at.y + 0.06, at.z), Vector3(1.9, 0.1, 1.0), WOOD_DARK)


# --- Überseekai ----------------------------------------------------------------------------------


## Kai mit Betonplatte (z −8 … 0), Holzsteg über dem Wasser (z 0 … 6,6) auf Pfählen
## ([param pile_m] tief), Lagerhalle, Containerstapel, Pollern, Reifenfendern, Kranturm und
## Fahnenmast. Der Kranausleger ist ein eigenes Mesh ([method crane_boom]).
static func quay(pile_m: float = 5.0) -> ArrayMesh:
	var t: ToonMesh = ToonMesh.new()
	# Platte (reicht tief hinab, damit sie am Hang verwächst) und Holzsteg.
	t.box(
		Vector3(0.0, -pile_m * 0.5 - 0.03, -4.0),
		Vector3(20.0, pile_m, 8.0),
		CONCRETE.darkened(0.12)
	)
	# Spundwand an der Wasserkante: Stahlbohlen, die bis zum Flussbett reichen.
	for i: int in 25:
		var wx: float = -9.6 + 0.8 * float(i)
		t.box(
			Vector3(wx, -pile_m * 0.5, 0.06),
			Vector3(0.74, pile_m, 0.12),
			STEEL.darkened(0.25 + 0.08 * float(i % 2))
		)
	t.box(Vector3(0.0, -0.1, 0.02), Vector3(20.2, 0.3, 0.3), STEEL.darkened(0.45))
	t.box(Vector3(0.0, -0.06, -4.0), Vector3(20.0, 0.12, 8.0), CONCRETE)
	for i: int in 5:
		var jx: float = -9.0 + 4.5 * float(i)
		t.box(Vector3(jx, 0.011, -4.0), Vector3(0.06, 0.02, 8.0), CONCRETE.darkened(0.12))
	t.box(Vector3(0.0, -0.18, 3.3), Vector3(20.0, 0.36, 6.6), WOOD_DARK)
	for i: int in 22:
		var px0: float = -9.9 + 0.9 * float(i)
		t.box(Vector3(px0, 0.0, 3.3), Vector3(0.05, 0.02, 6.6), BLACK.lightened(0.1))
	# Kante, Pfähle, Fender, Poller.
	t.box(Vector3(0.0, 0.12, 6.55), Vector3(20.0, 0.4, 0.2), WOOD_DARK.darkened(0.15))
	for i: int in 7:
		var px: float = -9.5 + 19.0 * float(i) / 6.0
		for pz: float in [0.6, 6.2]:
			var base: Vector3 = Vector3(px, -pile_m, pz)
			t.tube(base, Vector3(px, 0.25, pz), 0.2, 0.2, 6, WOOD_DARK.darkened(0.2))
	for i: int in 6:
		var fx: float = -8.0 + 3.2 * float(i)
		t.tube(Vector3(fx, -0.45, 6.82), Vector3(fx, -0.45, 7.1), 0.32, 0.32, 8, BLACK, true)
	for bx: float in [-7.0, 0.5, 8.0]:
		t.tube(Vector3(bx, 0.0, 6.0), Vector3(bx, 0.55, 6.0), 0.17, 0.2, 8, YELLOW)
		t.tube(Vector3(bx, 0.55, 6.0), Vector3(bx, 0.62, 6.0), 0.26, 0.26, 8, YELLOW.darkened(0.15))
	# Lagerhalle (Satteldach, Rolltor) rechts, Container und Bretter links.
	_shed(t, Vector3(6.0, 0.0, -4.6))
	_container(t, Vector3(-6.3, 0.0, -2.6), 0, 0.0)
	_container(t, Vector3(-6.3, 1.3, -2.6), 1, 0.0)
	_container(t, Vector3(-3.9, 0.0, -6.0), 3, deg_to_rad(90.0))
	_planks(t, Vector3(-1.0, 0.0, -4.2), 4)
	_planks(t, Vector3(-1.0, 0.0, -6.6), 3)
	# Kranturm (Portal) mit Drehkranz; der Ausleger sitzt auf [constant CRANE_AT].
	for sx: float in [-0.7, 0.7]:
		for sz: float in [-0.7, 0.7]:
			var foot: Vector3 = Vector3(CRANE_AT.x + sx, 0.0, CRANE_AT.z + sz)
			var top: Vector3 = Vector3(
				CRANE_AT.x + sx * 0.6, CRANE_AT.y - 0.3, CRANE_AT.z + sz * 0.6
			)
			t.tube(foot, top, 0.12, 0.09, 6, YELLOW)
	for h: float in [1.6, 3.4]:
		var e: float = 1.5 - h * 0.1
		t.box(Vector3(CRANE_AT.x, h, CRANE_AT.z), Vector3(e, 0.1, e), STEEL)
	t.box(Vector3(CRANE_AT.x, CRANE_AT.y - 0.15, CRANE_AT.z), Vector3(1.4, 0.35, 1.4), STEEL)
	t.box(Vector3(CRANE_AT.x - 0.9, 0.55, CRANE_AT.z), Vector3(0.5, 1.1, 0.5), YELLOW.darkened(0.1))
	# Fahnenmast mit Konzernflagge (ohne Schrift) und zwei Laternen.
	t.tube(Vector3(-9.0, 0.0, -0.8), Vector3(-9.0, 7.0, -0.8), 0.09, 0.07, 6, STEEL)
	t.box(Vector3(-8.2, 6.4, -0.8), Vector3(1.5, 0.9, 0.04), TEAL)
	t.box(Vector3(-8.2, 6.4, -0.78), Vector3(1.5, 0.22, 0.05), CREAM)
	for lx: float in [-9.2, 9.2]:
		t.tube(Vector3(lx, 0.0, 5.2), Vector3(lx, 3.6, 5.2), 0.06, 0.06, 6, STEEL)
		t.sphere(Vector3(lx, 3.7, 5.2), 0.22, Color(1.0, 0.9, 0.6), 6, 4)
	return _mesh(t)


## Lagerhalle: Wände, Satteldach, Rolltor, Fenster; [param at] = Mitte des Fußes.
static func _shed(t: ToonMesh, at: Vector3) -> void:
	t.box(at + Vector3(0.0, 1.6, 0.0), Vector3(6.4, 3.2, 8.0), CREAM.darkened(0.08))
	t.box(at + Vector3(0.0, 0.4, 0.0), Vector3(6.5, 0.8, 8.1), STEEL.darkened(0.1))
	for i: int in 2:
		var sg: float = -1.0 + 2.0 * float(i)
		t.box(
			at + Vector3(sg * 1.75, 3.75, 0.0),
			Vector3(3.7, 0.12, 8.8),
			RED.darkened(0.05),
			Basis(Vector3.BACK, sg * deg_to_rad(-20.0))
		)
	t.box(at + Vector3(0.0, 3.55, 0.0), Vector3(0.5, 0.2, 8.8), RED.darkened(0.2))
	# Rolltor und Fenster zur Wasserseite (+z).
	t.box(at + Vector3(0.0, 1.35, 4.02), Vector3(3.2, 2.7, 0.08), YELLOW.darkened(0.05))
	for i: int in 6:
		var ly: float = 0.3 + 0.45 * float(i)
		t.box(at + Vector3(0.0, ly, 4.07), Vector3(3.2, 0.04, 0.04), YELLOW.darkened(0.3))
	t.box(at + Vector3(-2.2, 2.1, 4.03), Vector3(0.7, 0.7, 0.06), GLASS)
	t.box(at + Vector3(2.2, 2.1, 4.03), Vector3(0.7, 0.7, 0.06), GLASS)
	t.box(
		at + Vector3(0.0, 2.95, 4.5),
		Vector3(4.0, 0.08, 1.0),
		RED,
		Basis(Vector3.RIGHT, deg_to_rad(8.0))
	)


## Container (4,4 × 1,9 × 1,3 m, Rippen): [param at] = Mitte des Fußes, [param idx] Farbe.
static func _container(t: ToonMesh, at: Vector3, idx: int, yaw: float) -> void:
	var b: Basis = Basis(Vector3.UP, yaw)
	var col: Color = BOX_COLORS[idx % BOX_COLORS.size()]
	t.box(at + b * Vector3(0.0, 0.65, 0.0), Vector3(4.4, 1.3, 1.9), col, b)
	for i: int in 9:
		var rx: float = -1.9 + 0.475 * float(i)
		t.box(at + b * Vector3(rx, 0.65, 0.0), Vector3(0.07, 1.22, 1.96), col.darkened(0.14), b)
	t.box(at + b * Vector3(0.0, 1.3, 0.0), Vector3(4.46, 0.06, 1.96), col.darkened(0.2), b)


## Kranausleger (Drehpunkt am Turm, zeigt nach +z): Träger, Gegengewicht, Seilrolle.
static func crane_boom() -> ArrayMesh:
	var t: ToonMesh = ToonMesh.new()
	var mid: float = CRANE_REACH * 0.5 - 1.2
	var seg_len: float = CRANE_REACH + 1.2
	t.box(Vector3(0.0, 0.0, mid), Vector3(0.5, 0.45, seg_len), YELLOW)
	t.box(Vector3(0.0, 0.3, mid), Vector3(0.1, 0.2, seg_len), YELLOW.darkened(0.2))
	t.box(Vector3(0.0, 0.0, -1.7), Vector3(1.0, 0.9, 1.4), STEEL.darkened(0.1))
	t.box(Vector3(0.0, 0.45, -0.2), Vector3(0.9, 0.5, 0.9), STEEL)
	t.box(Vector3(0.0, -0.1, CRANE_REACH), Vector3(0.35, 0.35, 0.35), BLACK)
	return _mesh(t)


## Seil: Einheitsstab von y = 0 nach unten (Länge 1), wird in y skaliert.
static func crane_cable() -> ArrayMesh:
	var t: ToonMesh = ToonMesh.new()
	t.box(Vector3(0.0, -0.5, 0.0), Vector3(0.05, 1.0, 0.05), BLACK)
	return _mesh(t)


## Haken (y = 0 oben), optional mit einer Holzkiste als Last.
static func crane_hook(with_load: bool) -> ArrayMesh:
	var t: ToonMesh = ToonMesh.new()
	t.box(Vector3(0.0, -0.15, 0.0), Vector3(0.3, 0.3, 0.3), YELLOW.darkened(0.15))
	if with_load:
		t.box(Vector3(0.0, -1.25, 0.0), Vector3(1.5, 0.9, 1.1), WOOD)
		t.box(Vector3(0.0, -1.25, 0.0), Vector3(1.55, 0.12, 1.15), WOOD_DARK)
		t.box(Vector3(0.0, -1.25, 0.0), Vector3(0.12, 0.95, 1.15), WOOD_DARK)
		for sx: float in [-0.3, 0.3]:
			t.box(Vector3(sx, -0.62, 0.0), Vector3(0.03, 0.8, 0.03), BLACK)
	return _mesh(t)


## Ein Container auf dem Schiff (Farbe [param idx]), Fuß bei y = 0.
static func ship_box(idx: int) -> ArrayMesh:
	var t: ToonMesh = ToonMesh.new()
	_container(t, Vector3.ZERO, idx, 0.0)
	return _mesh(t)


# --- Schiff --------------------------------------------------------------------------------------


## Frachtschiff (27 m, Länge zu Breite etwa 5:1): Rumpf mit Spantenlinie, Aufbau und Brücke
## achtern, Schornstein, Luken,
## Mast. Bug +x, Wasserlinie y = 0.
static func ship() -> ArrayMesh:
	var t: ToonMesh = ToonMesh.new()
	# Rumpf in Bändern (Unterwasser rot, darüber nachtblau, Reling cremefarben).
	_hull_band(t, KEEL_Y, 0.45, 0.78, 1.0, Color(0.62, 0.2, 0.18))
	_hull_band(t, 0.45, DECK_Y - 0.12, 1.0, 1.0, NAVY)
	_hull_band(t, DECK_Y - 0.12, DECK_Y, 1.0, 1.0, CREAM)
	# Deck, Boden und Heck.
	var deck: Array[Vector3] = []
	var bottom: Array[Vector3] = []
	for i: int in HULL_X.size():
		deck.append(Vector3(HULL_X[i], DECK_Y, HULL_B[i]))
		bottom.append(Vector3(HULL_X[i], KEEL_Y, HULL_B[i] * 0.78))
	for i: int in range(HULL_X.size() - 1, -1, -1):
		deck.append(Vector3(HULL_X[i], DECK_Y, -HULL_B[i]))
		bottom.append(Vector3(HULL_X[i], KEEL_Y, -HULL_B[i] * 0.78))
	t.poly(deck, Color(0.62, 0.5, 0.36), Vector3.UP)
	t.poly(bottom, Color(0.4, 0.14, 0.13), Vector3.DOWN)
	var hw: float = HULL_B[0]
	t.quad(
		Vector3(HULL_X[0], KEEL_Y, -hw * 0.78),
		Vector3(HULL_X[0], KEEL_Y, hw * 0.78),
		Vector3(HULL_X[0], DECK_Y, hw),
		Vector3(HULL_X[0], DECK_Y, -hw),
		NAVY,
		Vector3.LEFT
	)
	# Aufbau achtern: Haus, Brücke mit Fensterband, Dach, Schornstein.
	t.box(Vector3(-9.2, DECK_Y + 1.0, 0.0), Vector3(3.2, 2.0, 3.6), CREAM)
	t.box(Vector3(-9.2, DECK_Y + 2.45, 0.0), Vector3(2.4, 0.9, 3.9), CREAM.darkened(0.04))
	t.box(Vector3(-8.0, DECK_Y + 2.5, 0.0), Vector3(0.06, 0.45, 3.5), GLASS)
	t.box(Vector3(-9.2, DECK_Y + 2.95, 0.0), Vector3(2.7, 0.12, 4.2), RED)
	t.tube(Vector3(-10.4, DECK_Y + 2.0, 0.0), Vector3(-10.4, DECK_Y + 4.3, 0.0), 0.55, 0.5, 8, RED)
	t.tube(
		Vector3(-10.4, DECK_Y + 3.3, 0.0), Vector3(-10.4, DECK_Y + 3.65, 0.0), 0.56, 0.56, 8, CREAM
	)
	t.tube(
		Vector3(-10.4, DECK_Y + 4.3, 0.0), Vector3(-10.4, DECK_Y + 4.45, 0.0), 0.52, 0.52, 8, BLACK
	)
	for sz: float in [-1.0, 1.0]:
		t.box(Vector3(-8.7, DECK_Y + 1.1, sz * 1.82), Vector3(1.8, 0.5, 0.05), GLASS)
	# Luken (Mitte), Mast samt Radar.
	for hx: float in [-4.5, -1.5, 1.5, 4.5]:
		t.box(Vector3(hx, DECK_Y + 0.12, 0.0), Vector3(2.0, 0.24, 2.7), TEAL.darkened(0.25))
		t.box(Vector3(hx, DECK_Y + 0.28, 0.0), Vector3(1.8, 0.1, 2.5), BLACK)
	t.tube(Vector3(-9.2, DECK_Y + 3.0, 0.0), Vector3(-9.2, DECK_Y + 4.8, 0.0), 0.06, 0.05, 6, STEEL)
	t.box(Vector3(-9.2, DECK_Y + 4.7, 0.0), Vector3(0.9, 0.08, 0.2), STEEL)
	# Bug: Winde und Poller.
	t.box(Vector3(10.0, DECK_Y + 0.25, 0.0), Vector3(0.9, 0.5, 1.0), STEEL)
	for sz2: float in [-0.9, 0.9]:
		t.tube(Vector3(10.6, DECK_Y, sz2), Vector3(10.6, DECK_Y + 0.5, sz2), 0.14, 0.14, 6, YELLOW)
	return _mesh(t)


## Rumpfband zwischen den Höhen [param y0] und [param y1]; [param k0]/[param k1] skalieren die
## halbe Breite unten bzw. oben (Neigung der Bordwand).
static func _hull_band(t: ToonMesh, y0: float, y1: float, k0: float, k1: float, col: Color) -> void:
	for i: int in HULL_X.size() - 1:
		for side: float in [-1.0, 1.0]:
			var a0: Vector3 = Vector3(HULL_X[i], y0, side * HULL_B[i] * k0)
			var a1: Vector3 = Vector3(HULL_X[i + 1], y0, side * HULL_B[i + 1] * k0)
			var b1: Vector3 = Vector3(HULL_X[i + 1], y1, side * HULL_B[i + 1] * k1)
			var b0: Vector3 = Vector3(HULL_X[i], y1, side * HULL_B[i] * k1)
			var nrm: Vector3 = Vector3(0.0, 0.2, side).normalized()
			t.quad(a0, a1, b1, b0, ToonMesh.shade(col, nrm), nrm)
