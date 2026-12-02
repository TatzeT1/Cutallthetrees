class_name PlantLayout
extends RefCounted
## Lage der Plantagen-Chunks für die Darstellung (M5.10 B5, `docs/FORTSCHRITT.md` 7.3). Reine
## Logik ohne Nodes. Von Hand gepflanzte Lose (`art` hand) liegen in ihrem echten Chunk; die
## Lose der Gärtner, Raupen und Erntetrupps ([constant Plantation.AGG_CX], virtuelle Chunks ohne
## Ort) werden der Reihe nach auf Kahlflächen-Chunks verteilt: von der Betriebsgelände-Grenze nach
## außen, nach Abstand und Winkel sortiert (stabil, solange die Front wächst).

## Randabstand (m) vom Betriebsgelände und von der Front, den ein Chunk mindestens hat.
const MARGIN_M: float = 30.0


## Kahlflächen-Chunks (cx, cz) zwischen den Radien [param r_min] und [param r_max] (m um den
## Ursprung), sortiert nach Abstand, dann Winkel. Chunks liegen mit ihrer Mitte im Ring.
static func ring_chunks(r_min: float, r_max: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	if not (r_max > r_min) or is_inf(r_max):
		return out
	var size: float = ForestCells.CHUNK_SIZE
	var lo: float = r_min + MARGIN_M
	var hi: float = r_max - MARGIN_M
	if hi <= lo:
		return out
	var span: int = ceili(hi / size) + 1
	var items: Array[Array] = []
	for cz: int in range(-span, span + 1):
		for cx: int in range(-span, span + 1):
			var c: Vector2 = Vector2((cx + 0.5) * size, (cz + 0.5) * size)
			var d: float = c.length()
			if d >= lo and d <= hi:
				items.append([d, atan2(c.y, c.x), cx, cz])
	items.sort_custom(func(a: Array, b: Array) -> bool: return _before(a, b))
	for it: Array in items:
		out.append(Vector2i(it[2] as int, it[3] as int))
	return out


static func _before(a: Array, b: Array) -> bool:
	var da: float = a[0] as float
	var db: float = b[0] as float
	if not is_equal_approx(da, db):
		return da < db
	return (a[1] as float) < (b[1] as float)


## Echter Chunk eines Loses: hand-gepflanzte liegen dort, wo sie sind; virtuelle Lose
## (cx = [constant Plantation.AGG_CX], cz = laufende Nummer) kommen aus [param ring]. Leer
## ([constant Vector2i.ZERO] mit `ok` false), wenn der Ring dafür zu klein ist.
static func chunk_of(lot: Array, ring: Array[Vector2i]) -> Array:
	var cx: int = lot[0] as int
	if cx != Plantation.AGG_CX:
		return [true, Vector2i(cx, lot[1] as int)]
	var n: int = lot[1] as int
	if n < 0 or n >= ring.size():
		return [false, Vector2i.ZERO]
	return [true, ring[n]]


## Wuchsfaktor 0..1 des Modells (Höhe in Anteilen der Endgröße) zum Alter [param age_s] mit den
## Wuchsgrenzen [param growth_s] (Sämling, hiebsreif, voll): 5 % → 12 % bis zum Ende der
## Sämlingszeit, → 55 % bis hiebsreif, → 100 % bis voll.
static func growth_scale(growth_s: PackedFloat64Array, age_s: float) -> float:
	if growth_s.size() < 3 or age_s < 0.0:
		return 0.05
	if age_s < growth_s[0]:
		return lerpf(0.05, 0.12, age_s / growth_s[0])
	if age_s < growth_s[1]:
		return lerpf(0.12, 0.55, (age_s - growth_s[0]) / (growth_s[1] - growth_s[0]))
	if age_s < growth_s[2]:
		return lerpf(0.55, 1.0, (age_s - growth_s[1]) / (growth_s[2] - growth_s[1]))
	return 1.0
