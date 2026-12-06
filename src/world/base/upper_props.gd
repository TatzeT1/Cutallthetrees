class_name UpperProps
extends RefCounted
## Einrichtung des 1. Obergeschosses (Vorstandsetage, `docs/PLAN_BASIS.md` Abschnitt 9) im Stil
## der Starträume: Lounge mit Teppich, Sofa, Ledersesseln, Bar samt Flaschenregal, Kunst an der
## Wand, Stehlampen und Pflanzen; Büro mit Schreibtisch, Regalwand und Besprechungstisch. Dazu
## lesbare Wandschilder ([method plaque]): Tafel mit großer Schrift statt kleiner Beschriftung.
## Reine Optik, ohne Kollision.

## Schriftgröße und Pixelgröße der Schilder: Buchstaben von etwa 0,2 m Höhe.
const PLAQUE_FONT: int = 56
const PLAQUE_PIXEL: float = 0.0036
const PLAQUE_DEPTH_M: float = 0.05


## Lounge und Büro auf dem Boden [param y0]; Lichter hängen unter [param root].
static func build(b: RoomBatch, root: Node3D, y0: float) -> void:
	var sofa: Material = RoomMats.flat(Color(0.12, 0.3, 0.33), 0.9)
	var cushion: Material = RoomMats.flat(Color(0.16, 0.4, 0.43), 0.95)
	var leather: Material = RoomMats.flat(Color(0.3, 0.14, 0.08), 0.55)
	var wood: Material = RoomMats.flat(Color(0.3, 0.17, 0.1), 0.6)
	var dark: Material = RoomMats.flat(Color(0.08, 0.08, 0.09), 0.7)
	_lounge(b, root, y0, [sofa, cushion, leather], wood, dark)
	_office(b, root, y0, wood, dark)


static func _lounge(
	b: RoomBatch, root: Node3D, y0: float, seats: Array, wood: Material, dark: Material
) -> void:
	var sofa: Material = seats[0]
	var cushion: Material = seats[1]
	var leather: Material = seats[2]
	# Teppich unter der Sitzgruppe (heller Rand, dunkles Rot innen).
	b.box(
		RoomMats.flat(Color(0.5, 0.52, 0.5), 0.95),
		Vector3(45.0, y0 + 0.008, 10.7),
		Vector3(4.1, 0.016, 3.5)
	)
	b.box(
		RoomMats.flat(Color(0.32, 0.12, 0.12), 0.95),
		Vector3(45.0, y0 + 0.016, 10.7),
		Vector3(3.7, 0.016, 3.1)
	)
	# Sitzgruppe: Sofa an der Westwand, zwei Ledersessel, Couchtisch.
	_sofa(b, sofa, cushion, Vector3(39.4, y0, 11.5), 2.4, true)
	_sofa(b, leather, leather, Vector3(44.0, y0, 12.6), 1.0, false)
	_sofa(b, leather, leather, Vector3(46.0, y0, 12.6), 1.0, false)
	b.box(wood, Vector3(45.0, y0 + 0.2, 10.6), Vector3(1.8, 0.4, 0.9))
	b.box(dark, Vector3(45.0, y0 + 0.41, 10.6), Vector3(1.6, 0.02, 0.7))
	_bar(b, y0, wood, dark, leather)
	# Kunst: großes Bild über dem Sofa, Bild an der Trennwand, Weltkarte neben dem Durchgang.
	_art(b, "poster_b", Vector3(38.3, y0 + 1.95, 11.5), Vector2(1, 0), 1.7, 1.1)
	_art(b, "poster_a", Vector3(39.7, y0 + 1.85, 14.88), Vector2(0, -1), 1.5, 1.0)
	_art(b, "map", Vector3(46.6, y0 + 1.85, 14.88), Vector2(0, -1), 2.0, 0.9)
	# Stehlampen und Pflanzen.
	_floor_lamp(b, root, Vector3(39.0, y0, 13.8))
	_floor_lamp(b, root, Vector3(47.2, y0, 9.0))
	RoomKit.plant(b, Vector3(47.1, y0, 13.9), 1.3)
	RoomKit.plant(b, Vector3(39.1, y0, 8.0), 1.1)
	RoomKit.plant(b, Vector3(47.1, y0, 25.0), 1.3)


## Bar an der Südwand: Theke mit Platte, Hocker, Regal mit Flaschen und Gläsern.
static func _bar(
	b: RoomBatch, y0: float, wood: Material, dark: Material, leather: Material
) -> void:
	b.box(wood, Vector3(45.6, y0 + 0.55, 7.7), Vector3(3.6, 1.1, 0.7))
	b.box(dark, Vector3(45.6, y0 + 1.12, 7.7), Vector3(3.7, 0.05, 0.8))
	for x: float in [44.5, 45.6, 46.7]:
		b.box(dark, Vector3(x, y0 + 0.62, 8.5), Vector3(0.05, 0.62, 0.05))
		b.box(leather, Vector3(x, y0 + 0.66, 8.5), Vector3(0.36, 0.08, 0.36))
	b.box(wood, Vector3(45.6, y0 + 1.4, 6.3), Vector3(3.6, 2.8, 0.12))
	var cols: Array[Color] = [
		Color(0.1, 0.35, 0.18),
		Color(0.55, 0.3, 0.08),
		Color(0.25, 0.1, 0.3),
		Color(0.7, 0.62, 0.3),
		Color(0.4, 0.08, 0.08)
	]
	for row: int in 2:
		var sy: float = y0 + 1.35 + 0.55 * float(row)
		b.box(dark, Vector3(45.6, sy, 6.45), Vector3(3.4, 0.04, 0.22))
		for i: int in 11:
			var col: Color = cols[(i + row * 2) % cols.size()]
			b.box(
				RoomMats.flat(col, 0.3, 0.1),
				Vector3(44.0 + 0.3 * float(i), sy + 0.17, 6.45),
				Vector3(0.08, 0.3, 0.08)
			)
	var glass: Material = RoomMats.flat(Color(0.8, 0.9, 0.95), 0.1)
	for x: float in [44.4, 45.3, 46.2, 47.0]:
		b.box(glass, Vector3(x, y0 + 1.2, 7.6), Vector3(0.07, 0.1, 0.07))


static func _office(b: RoomBatch, root: Node3D, y0: float, wood: Material, dark: Material) -> void:
	b.box(
		RoomMats.flat(Color(0.14, 0.2, 0.26), 0.95),
		Vector3(43.0, y0 + 0.008, 21.8),
		Vector3(3.6, 0.016, 3.2)
	)
	b.box(wood, Vector3(43.0, y0 + 0.72, 21.5), Vector3(2.6, 0.06, 1.2))
	b.box(wood, Vector3(41.9, y0 + 0.36, 21.5), Vector3(0.1, 0.72, 1.1))
	b.box(wood, Vector3(44.1, y0 + 0.36, 21.5), Vector3(0.1, 0.72, 1.1))
	b.box(dark, Vector3(43.0, y0 + 0.5, 23.0), Vector3(0.7, 0.9, 0.7))
	b.box(dark, Vector3(39.1, y0 + 1.1, 20.5), Vector3(0.5, 2.2, 6.0))
	b.box(wood, Vector3(40.6, y0 + 0.74, 17.8), Vector3(2.0, 0.06, 1.0))
	b.box(dark, Vector3(40.6, y0 + 0.36, 17.8), Vector3(0.2, 0.72, 0.2))
	_floor_lamp(b, root, Vector3(46.8, y0, 19.0))


## Ein Sofa oder Sessel: Sitzkörper, Lehne und Sitzkissen; [param along_z]: Rücken zur Westwand.
static func _sofa(
	b: RoomBatch, mat: Material, cushion: Material, at: Vector3, length: float, along_z: bool
) -> void:
	var size: Vector3 = Vector3(0.9, 0.45, length) if along_z else Vector3(length, 0.45, 0.9)
	b.box(mat, at + Vector3(0.0, 0.225, 0.0), size)
	var back: Vector3 = Vector3(0.2, 0.5, length) if along_z else Vector3(length, 0.5, 0.2)
	var off: Vector3 = Vector3(-0.35, 0.65, 0.0) if along_z else Vector3(0.0, 0.65, 0.35)
	b.box(mat, at + off, back)
	var seat: Vector3 = (
		Vector3(0.6, 0.12, length - 0.2) if along_z else Vector3(length - 0.2, 0.12, 0.6)
	)
	b.box(cushion, at + Vector3(0.1 if along_z else 0.0, 0.5, 0.0 if along_z else -0.1), seat)
	if not along_z:
		# Armlehnen der Sessel.
		for sx: float in [-1.0, 1.0]:
			b.box(mat, at + Vector3(sx * (length * 0.5 - 0.07), 0.55, 0.0), Vector3(0.14, 0.3, 0.9))


## Gerahmtes Bild: dunkler Rahmen und das Bild davor.
static func _art(
	b: RoomBatch, pic: String, at: Vector3, normal: Vector2, w: float, h: float
) -> void:
	var n: Vector3 = Vector3(normal.x, 0.0, normal.y)
	var frame: Vector3 = Vector3(w + 0.12, h + 0.12, 0.05)
	if absf(normal.x) > 0.5:
		frame = Vector3(0.05, h + 0.12, w + 0.12)
	b.box(RoomMats.flat(Color(0.1, 0.08, 0.06), 0.5), at, frame)
	b.panel(RoomMats.picture(pic), at + n * 0.03, normal, w, h)


## Stehlampe: Fuß, Stange, warmer Schirm und ein schwaches Licht (Gruppe `base_lamp`).
static func _floor_lamp(b: RoomBatch, root: Node3D, at: Vector3) -> void:
	var metal: Material = RoomMats.flat(Color(0.14, 0.13, 0.12), 0.4, 0.5)
	b.box(metal, at + Vector3(0.0, 0.02, 0.0), Vector3(0.34, 0.04, 0.34))
	b.box(metal, at + Vector3(0.0, 0.8, 0.0), Vector3(0.035, 1.6, 0.035))
	var shade: Material = RoomMats.glow(Color(1.0, 0.86, 0.6), 1.6)
	b.box(shade, at + Vector3(0.0, 1.72, 0.0), Vector3(0.36, 0.3, 0.36))
	RoomProps.light(root, at + Vector3(0.0, 1.6, 0.0), Color(1.0, 0.82, 0.58), 0.7, 5.0)


## Lesbares Wandschild: dunkle Tafel mit Messingrand und großer Schrift. [param at]: Mitte der
## Tafel, [param normal]: Blickrichtung der Schrift (Grundriss), [param size]: Breite und Höhe.
## Die Rückseite zeigt nur die Tafel (kein Spiegeltext).
static func plaque(
	root: Node3D, text: String, at: Vector3, normal: Vector2, size: Vector2, color: Color
) -> void:
	var b: RoomBatch = RoomBatch.new()
	var n: Vector3 = Vector3(normal.x, 0.0, normal.y).normalized()
	var yaw: float = atan2(normal.x, normal.y)
	b.box(
		RoomMats.flat(Color(0.74, 0.58, 0.28), 0.35, 0.6),
		at,
		Vector3(size.x + 0.06, size.y + 0.06, PLAQUE_DEPTH_M * 0.8),
		yaw
	)
	b.box(
		RoomMats.flat(Color(0.07, 0.08, 0.09), 0.6),
		at + n * 0.012,
		Vector3(size.x, size.y, PLAQUE_DEPTH_M),
		yaw
	)
	b.flush(root, "Plaque")
	var l: Label3D = Label3D.new()
	l.name = "Plaque_Label"
	l.text = text
	l.pixel_size = PLAQUE_PIXEL
	l.font_size = PLAQUE_FONT
	l.outline_size = 0
	l.modulate = color
	l.double_sided = false
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.width = (size.x - 0.16) / PLAQUE_PIXEL
	l.position = at + n * (PLAQUE_DEPTH_M * 0.5 + 0.02)
	l.rotation.y = yaw
	root.add_child(l)
