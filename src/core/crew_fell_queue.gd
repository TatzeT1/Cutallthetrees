class_name CrewFellQueue
extends RefCounted
## Warteliste fälliger Bäume im Sichtkreis der Crews (Paket K3, Ursache F9). Reine Logik.
##
## Prinzip: **Was die Simulation im Blick des Spielers fällt, fällt durch eine Figur.** Die
## Simulation bleibt Autorität über die Zahl (`f`); die Darstellung bestimmt nur, **welcher**
## sichtbare Baum fällt. Wird ein Baum im Sichtkreis fällig ([method advance_window] liefert das
## Rang-Fenster, [method offer] bekommt die Bäume darin), steht er hier als **wartend**, bis eine
## Figur ihn nimmt ([method take_nearest]). Bäume, die niemand rechtzeitig nimmt, verschwinden
## still ([method expire]) – nie kippt ein Baum neben untätigen Figuren.
##
## **Optisches Bündeln:** Ein sichtbarer Baum steht für [member bundle] gezählte Bäume. Der Faktor
## wächst mit der Rate, mit der Bäume im Sichtkreis fällig werden, geteilt durch die Leistung der
## Figuren ([method capacity]): Von den fälligen Bäumen bleibt nur jeder [member bundle]-te
## ([method shown], fester Hash des Zellen-Schlüssels) für eine Figur stehen, die übrigen
## verschwinden mit der Fall-Welle. Zählung und Balancing bleiben unberührt (reine Darstellung).

## Höchstzahl wartender Bäume, Höchstwartezeit (s) ab Fälligkeit und Höchstfaktor des Bündels.
const MAX_PENDING: int = 48
## Höchstzahl wartender Bäume, solange der Spieler sie sieht.
const SEEN_PENDING_MAX: int = 192
const MAX_WAIT_S: float = 300.0
const BUNDLE_MAX: float = 64.0
## Leistung einer Figur (Bäume/s) und Glättungszeit (s) der gemessenen Fälligkeits-Rate.
const CAPACITY_PER_UNIT: float = 0.1
const RATE_SMOOTH_S: float = 5.0
## Ein Sprung des Rang-Fensters (Laden, Offline, Debug) über diese Weite hinaus startet neu.
const JUMP_RANK: float = 5000.0
## Wie weit (s der Welt-Rate) vor der Fälligkeit ein Baum schon als wartend zählt und von der
## Crew gezeichnet wird (kein Aufblitzen beim Wechsel vom Wald zur Crew).
const LOOKAHEAD_S: float = 2.5
const LOOKAHEAD_MIN: float = 2.0

## Aktueller Bündelfaktor (1 = jeder fällige Baum bleibt für eine Figur stehen).
var bundle: float = 1.0
## Zähler (Tests, Diagnose): genommen, still verschwunden (Überlauf), ausgeblendet (gebündelt).
var taken: int = 0
var dropped: int = 0
var bundled_away: int = 0
## Gemessene Fälligkeits-Rate (Bäume/s im Sichtkreis, geglättet).
var due_rate: float = 0.0
var pending: Dictionary[int, Item] = {}

var _last_hi: float = NAN


## Ein wartender Baum und der Zeitpunkt, ab dem er wartet.
class Item:
	extends RefCounted
	var tree: ForestCells.TreeInfo
	var since: float = 0.0


## Leistung der Figuren (Bäume/s) bei [param claimers] Einheiten, die Bäume fällen.
static func capacity(claimers: int) -> float:
	return float(maxi(claimers, 1)) * CAPACITY_PER_UNIT


## Bündelfaktor für die Fälligkeits-Rate [param rate] und die Leistung [param cap].
static func factor(rate: float, cap: float) -> float:
	if not (rate > 0.0) or not (cap > 0.0) or is_inf(rate):
		return 1.0
	return clampf(ceilf(rate / cap), 1.0, BUNDLE_MAX)


## true, wenn der Baum [param key] beim Bündelfaktor [param b] sichtbar bleibt (jeder b-te).
static func shown(key: int, b: float) -> bool:
	var n: int = int(b)
	if n <= 1:
		return true
	var h: int = (key * 73856093 + (key >> 11) * 19349663) & 0x7fffffff
	return h % n == 0


## Vorlauf in Rängen vor „gefällt“ bei der Welt-Rate [param rate] (Bäume/s).
static func lookahead(rate: float) -> float:
	return maxf(LOOKAHEAD_MIN, rate * LOOKAHEAD_S) if is_finite(rate) else LOOKAHEAD_MIN


## Bäume mit Rang in [[param lo], [param hi]) aus der nach Rang aufsteigend sortierten Liste.
static func due_between(
	sorted: Array[ForestCells.TreeInfo], lo: float, hi: float
) -> Array[ForestCells.TreeInfo]:
	var out: Array[ForestCells.TreeInfo] = []
	var a: int = 0
	var b: int = sorted.size()
	while a < b:
		var mid: int = (a + b) >> 1
		if sorted[mid].rank < lo:
			a = mid + 1
		else:
			b = mid
	while a < sorted.size() and sorted[a].rank < hi:
		out.append(sorted[a])
		a += 1
	return out


## Rang-Fenster (lo, hi) seit dem letzten Aufruf. Beim ersten Aufruf, bei Rückschritt oder
## Sprung (Laden, Offline) ist es leer (lo = hi) und die Warteliste wird geleert.
func advance_window(hi: float) -> Vector2:
	var lo: float = _last_hi
	_last_hi = hi
	if is_nan(lo) or hi < lo or hi - lo > JUMP_RANK:
		pending.clear()
		return Vector2(hi, hi)
	return Vector2(lo, hi)


## Neu fällige Bäume ([param candidates], ohne Doppelte) im Sichtkreis nach [param dt] s: misst die
## Rate, setzt den Bündelfaktor ([param cap] = [method capacity]) und nimmt jeden
## [member bundle]-ten auf (nicht, was in [param skip] steht). Gibt die neu wartenden zurück.
func offer(
	candidates: Array[ForestCells.TreeInfo],
	dt: float,
	now: float,
	cap: float,
	skip: Dictionary[int, bool] = {},
	is_seen: Callable = Callable()
) -> Array[ForestCells.TreeInfo]:
	var added: Array[ForestCells.TreeInfo] = []
	if dt > 0.0:
		due_rate += (float(candidates.size()) / dt - due_rate) * minf(dt / RATE_SMOOTH_S, 1.0)
		bundle = factor(due_rate, cap)
	for t: ForestCells.TreeInfo in candidates:
		var key: int = t.key()
		if skip.has(key) or pending.has(key):
			continue
		if not shown(key, bundle):
			bundled_away += 1
			continue
		# Gesehene Bäume warten auch über die Höchstzahl hinaus (bis [constant SEEN_PENDING_MAX]).
		var seen_now: bool = is_seen.is_valid() and is_seen.call(t) as bool
		if pending.size() >= (SEEN_PENDING_MAX if seen_now else MAX_PENDING):
			dropped += 1
			continue
		var item: Item = Item.new()
		item.tree = t
		item.since = now
		pending[key] = item
		added.append(t)
	return added


## Der nächste wartende Baum zu [param pos] (Welt-x/z) und höchstens [param max_dist] m entfernt;
## er verlässt die Liste. null, wenn keiner wartet.
func take_nearest(pos: Vector2, max_dist: float = INF) -> ForestCells.TreeInfo:
	var best: Item = null
	var best_d: float = max_dist * max_dist
	for item: Item in pending.values():
		var d: float = Vector2(item.tree.wx, item.tree.wz).distance_squared_to(pos)
		if d <= best_d:
			best_d = d
			best = item
	if best == null:
		return null
	pending.erase(best.tree.key())
	taken += 1
	return best.tree


## Wartende Bäume, die länger als [constant MAX_WAIT_S] auf eine Figur warten und nicht gesehen
## werden (verlassen die Liste).
func expire(now: float, is_seen: Callable = Callable()) -> Array[ForestCells.TreeInfo]:
	var out: Array[ForestCells.TreeInfo] = []
	for key: int in pending.keys():
		var item: Item = pending[key]
		if now - item.since > MAX_WAIT_S:
			# Was der Spieler sieht, wartet weiter (nie still verschwinden).
			if is_seen.is_valid() and is_seen.call(item.tree) as bool:
				continue
			out.append(item.tree)
			pending.erase(key)
			dropped += 1
	return out


## Alles vergessen (Teleport, Laden).
func clear() -> void:
	pending.clear()
	_last_hi = NAN
	due_rate = 0.0
	bundle = 1.0
