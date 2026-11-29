class_name FallWave
extends RefCounted
## Fall-Welle (M5.5 Teil 4, Konzept 5.3): Bäume an der Rodungsfront kippen im Vertex-Shader um,
## ohne CPU-Kosten je Baum. Reine Logik, keine Nodes; der Shader-Teil steht in
## [code]AssetMeshes.FALL_CODE[/code].
##
## - Jede Instanz eines Baum-MultiMeshes trägt in INSTANCE_CUSTOM.a ihren **Listenplatz** j in
##   der nach Rang absteigend sortierten Liste dieses MultiMeshes als −j / [constant
##   INDEX_SCALE] (exakt darstellbar auch als Halbfloat; der Compatibility-Renderer speichert
##   Instanzdaten womöglich so).
## - Je MultiMesh zwei Werte ([method params], als `instance uniform`): A = −p(f) / INDEX_SCALE,
##   B = (p(f − w) − p(f)) / INDEX_SCALE mit p = stetiger Listenplatz einer Rang-Schwelle
##   ([method position]), f = gefällt (wirksam), w = Fensterbreite ([method window]).
##   Der Shader rechnet den Fall-Fortschritt eines Baums als clamp((A − v) / B, 0, 1): 0 genau
##   dann, wenn f seinen Rang erreicht, 1 genau dann, wenn f − w ihn erreicht.
## - Sichtbar bleiben Bäume bis Rang ≥ [method count_threshold] (f − w − kleiner Puffer), damit
##   der Fall zu Ende läuft, bevor die Instanz aus der Liste fällt.
## - Bei Sprüngen (Laden, Offline, Debug) ist das Fenster 0: keine Animation.

## Darstellungs-Varianten (Konzept 5.3): Kippen, Verkohlen (Brandrodung), Zerfall (Nanobots).
enum Style { TILT = 0, CHAR = 1, DUST = 2 }

## Dauer eines Falls (s) bei konstanter Rate: Fensterbreite = Rate × DURATION_S.
const DURATION_S: float = 1.4
## Listenplatz-Skala für INSTANCE_CUSTOM.a (j < 2048 bleibt auch als Halbfloat exakt).
const INDEX_SCALE: float = 1024.0
## Puffer (s), um den die Zähl-Schwelle hinter dem Fenster liegt (Takt der Simulation 0,1 s).
const COUNT_MARGIN_S: float = 0.15
## Anteil des Fortschritts für das Kippen; danach liegt der Baum kurz und schrumpft weg.
const TILT_END: float = 0.7
const SHRINK_FROM: float = 0.82


## Fensterbreite (Bäume) bei [param rate] Bäumen/s; 0 bei Sprung oder ohne Produktion.
static func window(rate: float, jumped: bool = false) -> float:
	if jumped or not (rate > 0.0) or is_inf(rate):
		return 0.0
	return rate * DURATION_S


## Rang-Schwelle, ab der Instanzen gezählt (sichtbar) sind.
static func count_threshold(felled: float, win: float, rate: float) -> float:
	if win <= 0.0:
		return felled
	return felled - win - maxf(rate, 0.0) * COUNT_MARGIN_S


## Stetiger Listenplatz der Schwelle [param x] in der absteigend sortierten Liste
## [param desc]: p(desc[j]) = j, dazwischen linear, vor dem ersten Eintrag bis −1, nach dem
## letzten bis size.
static func position(desc: PackedFloat64Array, x: float) -> float:
	var n: int = desc.size()
	if n == 0:
		return 0.0
	var ge: int = ForestCells.ChunkData._count_at_least(desc, x)
	if ge == 0:
		var gap0: float = desc[0] - desc[1] if n > 1 else 1.0
		return -minf((x - desc[0]) / maxf(gap0, 1e-9), 1.0)
	if ge >= n:
		var gap1: float = desc[n - 2] - desc[n - 1] if n > 1 else 1.0
		return minf(float(n - 1) + (desc[n - 1] - x) / maxf(gap1, 1e-9), float(n))
	var hi: float = desc[ge - 1]
	var lo: float = desc[ge]
	return float(ge - 1) + (hi - x) / maxf(hi - lo, 1e-9)


## Shader-Werte (A, B) für die Liste [param desc] bei gefällt [param felled] und Fenster
## [param win]. B = 0 schaltet die Welle für dieses MultiMesh ab.
static func params(desc: PackedFloat64Array, felled: float, win: float) -> Vector2:
	if win <= 0.0 or desc.is_empty():
		return Vector2.ZERO
	var p0: float = position(desc, felled)
	var p1: float = position(desc, felled - win)
	var b: float = maxf(p1 - p0, 1e-4)
	return Vector2(-p0 / INDEX_SCALE, b / INDEX_SCALE)


## true, wenn in [param desc] ein Baum gerade fällt (Rang zwischen f − w und f).
static func has_falling(desc: PackedFloat64Array, felled: float, win: float) -> bool:
	if win <= 0.0 or desc.is_empty():
		return false
	var a: int = ForestCells.ChunkData._count_at_least(desc, felled)
	var b: int = ForestCells.ChunkData._count_at_least(desc, felled - win)
	return b > a


## Instanzwert (INSTANCE_CUSTOM.a) für Listenplatz [param j].
static func instance_value(j: int) -> float:
	return -float(j) / INDEX_SCALE


## Fall-Fortschritt 0..1 einer Instanz (wie im Shader).
static func progress(value: float, p: Vector2) -> float:
	if p.y <= 0.0:
		return 0.0
	return clampf((p.x - value) / p.y, 0.0, 1.0)


## Kippwinkel (rad) zum Fortschritt [param prog] (wie im Shader; beschleunigt wie ein Fall).
static func tilt(prog: float, style: int = Style.TILT) -> float:
	var t: float = clampf(prog / TILT_END, 0.0, 1.0)
	var full: float = PI * 0.5 * (0.5 if style == Style.CHAR else 1.0)
	return 0.0 if style == Style.DUST else full * t * t


## Größe (0..1) zum Fortschritt: am Ende schrumpft der liegende Baum weg.
static func shrink(prog: float) -> float:
	return 1.0 - smoothstep(SHRINK_FROM, 1.0, clampf(prog, 0.0, 1.0))


## Fallrichtung (waagerecht, Welt) eines Baums mit Drehung [param yaw]: Modell-+X wie im
## Shader und wie die liegenden Stämme.
static func fall_direction(yaw: float) -> Vector3:
	return Vector3(cos(yaw), 0.0, -sin(yaw))


## Für die Anzeige geglättetes „gefällt“ zwischen zwei Takten: von [param prev] (letzter Takt)
## nach [param now] in [param tick_dt] s, [param since] s nach dem Takt.
static func display_felled(prev: float, now: float, since: float, tick_dt: float) -> float:
	if now <= prev or tick_dt <= 0.0:
		return now
	return lerpf(prev, now, clampf(since / tick_dt, 0.0, 1.0))
