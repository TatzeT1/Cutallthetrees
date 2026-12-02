class_name MapTexture
extends RefCounted
## Kartenbilder des Geländes für die große Karte und die Minimap (M6 Teil 4): zwei einmal
## gerechnete Texturen aus [MapBake], im Hintergrund auf mehreren Threads ([WorkerThreadPool]),
## damit kein Bild einbricht. Die Übersicht deckt die ganze Karte ab (8 m je Pixel), der Detail-
## Ausschnitt die Mitte um das Basislager (±1536 m, 2 m je Pixel, dort spielt sich alles ab).
## Ablauf: [method request] beim Spielstart, [method poll] jedes Bild (billig), danach liefern
## [member overview] und [member detail] ihre Texturen. Vor der Fertigstellung ist beides null
## (die Zeichner nehmen dann eine ruhige Grundfarbe).

const OVERVIEW_N: int = 1024
const DETAIL_N: int = 1536
const DETAIL_HALF_M: float = 1536.0
## Bänder je Bild (Aufgaben für die Threads).
const BANDS: int = 16
## Pixelzeilen je Band (BANDS · Zeilen = Kantenlänge des Bildes).
const OVERVIEW_ROWS: int = 64
const DETAIL_ROWS: int = 96

## Aus: es wird nicht gerechnet (Tests, die nur die Oberfläche prüfen).
static var enabled: bool = true
static var overview: ImageTexture = null
static var detail: ImageTexture = null
static var map_half: float = 4096.0

static var _task: int = -1
static var _map: TerrainMap = null
static var _bands: Array[PackedByteArray] = []
static var _mutex: Mutex = Mutex.new()


## Fertig gerechnet?
static func is_ready() -> bool:
	return overview != null and detail != null


## Wird gerade gerechnet?
static func is_baking() -> bool:
	return _task != -1


## Startet die Berechnung im Hintergrund (nur einmal; ohne Gelände-Karte passiert nichts).
static func request() -> void:
	if not enabled or is_ready() or _task != -1:
		return
	_map = TerrainMap.shared()
	if _map == null:
		return
	map_half = _map.half
	_bands.clear()
	_bands.resize(BANDS * 2)
	_task = WorkerThreadPool.add_group_task(_job, BANDS * 2, -1, true, "MapBake")


## Prüft, ob die Threads fertig sind, und baut dann die Texturen (Hauptthread). true, sobald
## beide Texturen stehen.
static func poll() -> bool:
	if is_ready():
		return true
	if _task == -1 or not WorkerThreadPool.is_group_task_completed(_task):
		return false
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_task = -1
	_finish()
	return is_ready()


## Rechnet beide Bilder sofort auf dem Hauptthread (Screenshots, Tests; dauert einige Sekunden).
static func bake_now() -> void:
	request()
	if _task != -1:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
		_finish()


## Wartet, bis eine laufende Berechnung fertig ist (vor dem Beenden: Threads dürfen nicht
## mitten in der Aufgabe stehen bleiben).
static func wait_done() -> void:
	if _task == -1:
		return
	WorkerThreadPool.wait_for_group_task_completion(_task)
	_task = -1
	_finish()


## Vergisst die Texturen (Tests).
static func reset() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_group_task_completion(_task)
		_task = -1
	overview = null
	detail = null
	_map = null
	_bands.clear()


## Textur und Bildausschnitt (UV, 0..1) für das Quadrat um [param center] mit Halbkante
## [param half_m]: das feinere Detailbild, wenn es das Quadrat ganz enthält, sonst die Übersicht.
## Leere Rückgabe (Textur null), solange nichts fertig ist.
static func pick(center: Vector2, half_m: float) -> Array:
	if detail != null and half_m <= DETAIL_HALF_M:
		var lo: Vector2 = center - Vector2(half_m, half_m)
		var hi: Vector2 = center + Vector2(half_m, half_m)
		if absf(lo.x) <= DETAIL_HALF_M and absf(lo.y) <= DETAIL_HALF_M:
			if absf(hi.x) <= DETAIL_HALF_M and absf(hi.y) <= DETAIL_HALF_M:
				return [detail, DETAIL_HALF_M]
	return [overview, map_half]


## Bildausschnitt einer Textur mit Halbkante [param tex_half] m (Mitte bei 0/0) für das Quadrat
## um [param center] mit Halbkante [param half_m]: [Anfang (UV), Größe (UV)].
static func uv_rect(center: Vector2, half_m: float, tex_half: float) -> Rect2:
	var k: float = 1.0 / (2.0 * tex_half)
	return Rect2(
		(center - Vector2(half_m, half_m) + Vector2(tex_half, tex_half)) * k,
		Vector2(half_m, half_m) * 2.0 * k
	)


## Aufgabe der Threads: Band [param i] (erste Hälfte: Übersicht, zweite: Detail).
static func _job(i: int) -> void:
	var detail_part: bool = i >= BANDS
	var band: int = i - (BANDS if detail_part else 0)
	var n: int = DETAIL_N if detail_part else OVERVIEW_N
	var rows: int = DETAIL_ROWS if detail_part else OVERVIEW_ROWS
	var half: float = DETAIL_HALF_M if detail_part else _map.half
	var bytes: PackedByteArray = MapBake.bake_rows(
		_map, 0.0, 0.0, half, n, band * rows, (band + 1) * rows
	)
	_mutex.lock()
	_bands[i] = bytes
	_mutex.unlock()


static func _finish() -> void:
	var ov: PackedByteArray = PackedByteArray()
	var dt: PackedByteArray = PackedByteArray()
	for i: int in BANDS:
		ov.append_array(_bands[i])
		dt.append_array(_bands[BANDS + i])
	_bands.clear()
	overview = _texture(ov, OVERVIEW_N)
	detail = _texture(dt, DETAIL_N)


static func _texture(bytes: PackedByteArray, n: int) -> ImageTexture:
	var img: Image = Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, bytes)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)
