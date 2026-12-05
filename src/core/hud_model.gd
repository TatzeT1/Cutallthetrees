class_name HudModel
extends RefCounted
## Cartoon-HUD (M5.5 Teil 5, Konzept 8.2): welche Hinweise und Kompass-Marken gerade gelten.
## Reine Logik ohne Nodes, damit die Regeln ohne UI testbar sind.
##
## Dauerhaft sichtbar sind höchstens sechs Elemente ([constant PERMANENT]); alles andere
## (Kontext-Hinweis, Ticker-Blase, Ereignis-Karten, Toasts, Maßstab, Wärmelast) erscheint nur
## bei Anlass und geht wieder.

## Die dauerhaft sichtbaren HUD-Elemente (Namen der Knoten in hud.gd).
const PERMANENT: PackedStringArray = [
	"CapitalBadge", "CompassBar", "StumpBar", "Crosshair", "TreeButton", "Minimap"
]
const MAX_PERMANENT: int = 6
## Kurze Meldung ohne Taste (z. B. „Kein Bestand in Reichweite.“): steht so lange.
const HINT_SECONDS: float = 3.0
## Zahlen „hüpfen“ bei Sprüngen über diesem Anteil.
const BUMP_SHARE: float = 0.1
## Dauer des Hochzählens (s).
const COUNT_SECONDS: float = 0.3
## Quartalsbericht öffnet sich von selbst nur zu Fuß und nach so viel Sekunden ohne Eingabe.
const REPORT_IDLE_S: float = 5.0
## Ticker-Blase: eine Meldung steht so lange.
const TICKER_SECONDS: float = 8.0
## Kurze Einführung (M5.5 Teil 6, Konzept Teil 6): drei Kontext-Hinweise in den ersten
## [constant INTRO_SECONDS] Spielzeit, nacheinander, bis der Spieler sie befolgt hat.
const INTRO_SECONDS: float = 120.0
## So weit (m) muss man gelaufen sein, damit „Laufen“ als erledigt gilt.
const INTRO_WALK_M: float = 6.0

const MARK_BASE: String = "base"
const MARK_OFFICE: String = "office"
const MARK_VEHICLE: String = "vehicle"
const MARK_FRONT: String = "front"
const MARK_INSPECTOR: String = "inspector"
## Holzhändler (M5.7 Teil 2): Marke mit Entfernung, solange Handholz zählt.
const MARK_TRADER: String = "trader"
## Laden „Holzhandel & Bedarf Gebr. Ast“ bzw. Mobiler Verkaufsstand (M5.10 B3).
const MARK_SHOP: String = "shop"


## Lage der Welt für die Kontext-Hinweise.
class Situation:
	extends RefCounted
	## Fahrzeug in Reichweite zum Einsteigen (Name-Key, "" = keins).
	var near_vehicle_key: String = ""
	## Steuerungsart: "" zu Fuß, "drive", "hover", "wing", "parachute".
	var control_mode: String = ""
	## Umweltprüfer in Werkzeug-Reichweite (zu Fuß bestechen).
	var inspector_in_reach: bool = false
	## Umweltprüfer sichtbar (im Fahrzeug: per Funk mit F).
	var inspector_visible: bool = false
	## Laufender Widerstand, der sich bezahlen lässt.
	var resistance_affordable: bool = false
	## Ein Quartalsbericht wartet (Taste J).
	var report_pending: bool = false
	## Ein Baum liegt in Reichweite im Fadenkreuz.
	var target_in_reach: bool = false
	## Einführung (M5.5 Teil 6): Spielzeit der Partie (s), seit dem Laden gelaufene Strecke
	## (m), eigene Axthiebe und ob die Wachstumsstrategie schon einmal offen war.
	var play_time_s: float = INF
	var walked_m: float = 0.0
	var strikes: int = 0
	var tree_opened: bool = false
	## Skilltree im Tab-Menü freigeschaltet (M5.10 B3); vorher gibt es keinen Tab-Hinweis.
	var tree_unlocked: bool = true
	## Skill „Mobiler Verkaufsstand“ gekauft und noch kein Stand aufgestellt (Taste K).
	var stand_placeable: bool = false
	## Fabrik-Umbau Paket B: Pfad „Bauholz“ gekauft, aber der Bau-Modus (Taste B) war noch nie
	## offen und noch keine Annahme gebaut ([FactoryTasks] Schritt 1).
	var build_hint: bool = false


## Ein Kontext-Hinweis: Tasten-Kappe + Text-Key (+ optionaler Name-Key für %s).
class Hint:
	extends RefCounted
	var cap: String = ""
	var key: String = ""
	var arg_key: String = ""

	func is_empty() -> bool:
		return key == ""

	func same_as(o: Hint) -> bool:
		return o != null and o.cap == cap and o.key == key and o.arg_key == arg_key


## Eine Marke auf der Kompass-Leiste.
class Marker:
	extends RefCounted
	var id: String = ""
	## Lage auf der Leiste (−1 … +1), an den Rand geheftet.
	var x: float = 0.0
	## Entfernung (m) oder −1, wenn keine angezeigt wird.
	var distance: float = -1.0
	## true, wenn die Marke außerhalb der Leiste liegt (am Rand angeheftet).
	var pinned: bool = false


## Der Hinweis mit der höchsten Priorität (leer = keiner): Einsteigen, Bestechen, Ereignis-
## Aktion (F), Aussteigen/Absprung im Fahrzeug, Quartalsbericht (J).
static func context_hint(s: Situation) -> Hint:
	var h: Hint = Hint.new()
	if s.near_vehicle_key != "":
		return _hint(h, "E", "HINT_CAP_ENTER", s.near_vehicle_key)
	if s.inspector_in_reach and s.control_mode == "":
		return _hint(h, "LMB", "HINT_CAP_BRIBE")
	if s.resistance_affordable:
		return _hint(h, "F", "HINT_CAP_SETTLE")
	if s.inspector_visible and s.control_mode != "":
		return _hint(h, "F", "HINT_CAP_RADIO")
	match s.control_mode:
		"drive", "hover":
			return _hint(h, "E", "HINT_CAP_EXIT")
		"wing":
			return _hint(h, "E", "HINT_CAP_BAIL")
	if s.report_pending:
		return _hint(h, "J", "HINT_CAP_REPORT")
	# Der mobile Stand liegt auf K (Aktion place_stand), der Bau-Modus auf B (toggle_build).
	if s.stand_placeable and s.control_mode == "":
		return _hint(h, "K", "HINT_PLACE_STAND")
	if s.build_hint and s.control_mode == "":
		return _hint(h, "B", "HINT_BUILD_MODE")
	return intro_hint(s)


## Einführung in den ersten zwei Minuten (niedrigste Priorität, nur zu Fuß): erst Laufen,
## dann Fällen (hingehen, Fadenkreuz auf einen Stamm), dann die Wachstumsstrategie (Tab).
## Jeder Schritt verschwindet, sobald er befolgt ist; nach [constant INTRO_SECONDS] ist Schluss.
static func intro_hint(s: Situation) -> Hint:
	var h: Hint = Hint.new()
	if s.control_mode != "" or s.play_time_s >= INTRO_SECONDS:
		return h
	if s.walked_m < INTRO_WALK_M and s.strikes == 0:
		return _hint(h, "WASD", "HINT_CAP_INTRO_WALK")
	if s.strikes == 0:
		if s.target_in_reach:
			# „Linksklick – Fällen“ steht schon neben dem Fadenkreuz ([Interaction]); hier nur
			# der Zusatz (Playtest-Runde 2, Paket A).
			return _hint(h, "", "HINT_CAP_INTRO_HOLD")
		return _hint(h, "", "HINT_CAP_INTRO_FIND")
	if s.tree_unlocked and not s.tree_opened:
		return _hint(h, "Tab", "HINT_CAP_INTRO_TREE")
	return h


static func _hint(h: Hint, cap: String, key: String, arg: String = "") -> Hint:
	h.cap = cap
	h.key = key
	h.arg_key = arg
	return h


## Kompass-Marken. [param player] und alle Ziele in Welt-x/z; NAN-Ziele fehlen. Die Front
## zeigt ihre Entfernung, ebenso das eigene Fahrzeug und das Feldbüro ab 50 m.
static func compass_markers(
	player: Vector2,
	heading: float,
	targets: Dictionary[String, Vector2],
	front_distance: float = -1.0
) -> Array[Marker]:
	var out: Array[Marker] = []
	for id: String in [
		MARK_FRONT, MARK_TRADER, MARK_SHOP, MARK_BASE, MARK_OFFICE, MARK_VEHICLE, MARK_INSPECTOR
	]:
		if not targets.has(id):
			continue
		var t: Vector2 = targets[id]
		if is_nan(t.x) or is_nan(t.y):
			continue
		var m: Marker = Marker.new()
		m.id = id
		var rel: float = CompassMath.relative(CompassMath.bearing(player, t), heading)
		var raw: float = CompassMath.strip_x(rel)
		m.pinned = is_nan(raw)
		m.x = CompassMath.strip_x(rel, true)
		var d: float = player.distance_to(t)
		if id == MARK_FRONT and front_distance >= 0.0:
			d = front_distance
		if id == MARK_FRONT or id == MARK_TRADER or id == MARK_SHOP or d >= 50.0:
			m.distance = d
		out.append(m)
	return out


## Kompass-Marke zum Händler (M5.7 Teil 2): mit Stämmen auf Trage oder Pritsche immer, ohne
## Ladung nur bis zum Abholservice (danach ist Tragen freiwillig).
static func trader_marker_wanted(carried: int, truck: int, service: bool) -> bool:
	return carried > 0 or truck > 0 or not service


## Trage-Anzeige (M5.7 Teil 2): sichtbar, sobald Stämme auf Trage oder Pritsche liegen.
## Text-Teile: Stämme/Kapazität der Trage und (falls beladen) der Pritsche.
static func carry_parts(carried: int, capacity: int, truck: int, bed: int) -> PackedStringArray:
	var out: PackedStringArray = []
	if carried > 0:
		out.append("%d/%d" % [carried, capacity])
	if truck > 0:
		out.append("%d/%d" % [truck, bed])
	return out


## Soll die Zahl beim Wechsel von [param old] auf [param new] hüpfen?
static func wants_bump(old: float, new: float) -> bool:
	if old <= 0.0:
		return new > 0.0
	return absf(new - old) / old > BUMP_SHARE


## Zwischenwert beim Hochzählen: geometrisch, wenn sich die Größenordnung stark ändert
## (sonst sähe man fast nur die Endzahl), sonst linear. [param t] in 0..1.
static func count_value(from: float, to: float, t: float) -> float:
	var k: float = clampf(t, 0.0, 1.0)
	if k >= 1.0:
		return to
	if from > 0.0 and to > 0.0 and (to / from > 100.0 or from / to > 100.0):
		return exp(lerpf(log(from), log(to), k))
	return lerpf(from, to, k)


## Öffnet sich ein wartender Quartalsbericht von selbst?
static func report_auto_open(on_foot: bool, idle_s: float, building: bool = false) -> bool:
	return on_foot and not building and idle_s >= REPORT_IDLE_S
