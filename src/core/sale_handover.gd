class_name SaleHandover
extends RefCounted
## Zeitplan der sichtbaren Übergabe beim Holzankauf (Playtest-Runde 2, Paket A, Teil 3;
## User-Feedback 2026-11-30: „Stämme verschwinden einfach aus der Trage“). Reine Darstellung:
## Abgerechnet hat der Kern schon beim Befehl `hand_drop` (trader); hier steht nur, wann welcher
## Stamm von der Trage (bzw. Pritsche) abhebt, auf der Waage landet, wann die Waage wiegt und
## wann das Geld zum Spieler fliegt.
##
## Ablauf für n Stämme: Stamm i hebt bei i × [member stagger] ab und fliegt [constant FLIGHT_S]
## auf einem Bogen ([method arc]) zur Waagschale; nach dem letzten wiegt die Waage
## ([constant WEIGH_S]), dann fliegen die Münzen ([constant PAY_S]).

enum Phase { FLYING, WEIGHING, PAYING, DONE }

## Flugzeit eines Stamms (s) und Abstand der Abflüge (s; bei vielen Stämmen enger, damit die
## Übergabe nie länger als [constant MAX_TRAIN_S] dauert).
const FLIGHT_S: float = 0.55
const STAGGER_S: float = 0.16
const MAX_TRAIN_S: float = 1.4
## Wiegen (s) und Geldflug (s).
const WEIGH_S: float = 0.9
const PAY_S: float = 0.7
## Bogenhöhe über der höheren Endhöhe: Grundwert plus Anteil der Strecke (m).
const ARC_BASE: float = 0.25
const ARC_PER_M: float = 0.08
## So viele Münzen fliegen höchstens.
const MAX_COINS: int = 8

## Stämme von der Trage bzw. von der Pritsche.
var from_carry: int = 0
var from_truck: int = 0
## Erlös ($) für die schwebende Anzeige.
var money: float = 0.0
## Abstand der Abflüge (s).
var stagger: float = STAGGER_S


static func of(p_carry: int, p_truck: int, p_money: float) -> SaleHandover:
	var h: SaleHandover = SaleHandover.new()
	h.from_carry = maxi(p_carry, 0)
	h.from_truck = maxi(p_truck, 0)
	h.money = p_money
	var n: int = h.count()
	if n > 1:
		h.stagger = minf(STAGGER_S, MAX_TRAIN_S / float(n - 1))
	return h


## Zahl der fliegenden Stämme (erst die Trage, dann die Pritsche).
func count() -> int:
	return from_carry + from_truck


## true, wenn Stamm [param i] von der Trage kommt (sonst von der Pritsche).
func is_carry(i: int) -> bool:
	return i < from_carry


## Abflug von Stamm [param i] (s).
func depart_at(i: int) -> float:
	return float(i) * stagger


## Landung von Stamm [param i] auf der Waage (s).
func land_at(i: int) -> float:
	return depart_at(i) + FLIGHT_S


## Letzte Landung (s); ohne Stämme 0.
func last_landing() -> float:
	return land_at(count() - 1) if count() > 0 else 0.0


## Beginn des Geldflugs (s).
func pay_at() -> float:
	return last_landing() + WEIGH_S


## Ende der Übergabe (s).
func duration() -> float:
	return pay_at() + PAY_S


## Abschnitt zur Zeit [param t] (s seit dem Verkauf).
func phase(t: float) -> Phase:
	if t < last_landing():
		return Phase.FLYING
	if t < pay_at():
		return Phase.WEIGHING
	if t < duration():
		return Phase.PAYING
	return Phase.DONE


## Stämme, die zur Zeit [param t] schon abgehoben haben.
func departed(t: float) -> int:
	if count() == 0 or t < 0.0:
		return 0
	return mini(floori(t / stagger + 1e-6) + 1, count()) if stagger > 0.0 else count()


## Stämme von der Trage, die zur Zeit [param t] noch auf der Trage liegen (für die Anzeige).
func carry_left(t: float) -> int:
	return maxi(from_carry - mini(departed(t), from_carry), 0)


## Stämme, die zur Zeit [param t] schon auf der Waage liegen.
func landed(t: float) -> int:
	if count() == 0:
		return 0
	return clampi(departed(t - FLIGHT_S), 0, count())


## Flug-Anteil von Stamm [param i] zur Zeit [param t]: −1 vor dem Abflug, 0..1 im Flug, > 1
## gelandet.
func flight(i: int, t: float) -> float:
	var u: float = (t - depart_at(i)) / FLIGHT_S
	return -1.0 if u < 0.0 else u


## Punkt auf dem Bogen von [param from] nach [param to] beim Anteil [param u] (0..1): waagerecht
## gleichmäßig, senkrecht eine Parabel über der höheren Endhöhe.
static func arc(from: Vector3, to: Vector3, u: float) -> Vector3:
	var s: float = clampf(u, 0.0, 1.0)
	var p: Vector3 = from.lerp(to, s)
	var flat: float = Vector2(to.x - from.x, to.z - from.z).length()
	var top: float = maxf(from.y, to.y) + ARC_BASE + ARC_PER_M * flat
	# Parabel durch (0, from.y), (0.5, top), (1, to.y).
	var a: float = 2.0 * from.y + 2.0 * to.y - 4.0 * top
	var b: float = 4.0 * top - 3.0 * from.y - to.y
	p.y = a * s * s + b * s + from.y
	return p


## Zahl der Münzen beim Geldflug (mindestens eine, mehr bei mehr Stämmen).
func coins() -> int:
	return clampi(count(), 1, MAX_COINS) if count() > 0 else 0


## Flug-Anteil der Münze [param k] zur Zeit [param t] (−1 vorher, 0..1, > 1 angekommen); die
## Münzen fliegen versetzt in der ersten Hälfte von [constant PAY_S] los.
func coin_flight(k: int, t: float) -> float:
	var n: int = maxi(coins(), 1)
	var start: float = pay_at() + PAY_S * 0.45 * float(k) / float(n)
	var u: float = (t - start) / (PAY_S * 0.55)
	return -1.0 if u < 0.0 else u
