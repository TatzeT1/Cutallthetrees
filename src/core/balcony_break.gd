class_name BalconyBreak
extends RefCounted
## „Frischluft-Pause“ auf dem Balkon des 1. Obergeschosses: Wer [member
## DefsUpper.BalconyDef.dwell_s] Sekunden auf dem Balkon steht, kann per Befehl `balcony_break`
## eine kurze Pause nehmen. Das gibt den Buff aus [member DefsUpper.BalconyDef.buff] (schnellere
## Erholung der Ausdauer, etwas mehr Tempo) für [member DefsUpper.BalconyDef.buff_s] Sekunden.
## Danach gilt eine Abklingzeit je Spieler ([member BaseState.balcony_ready]), damit niemand
## dauerhaft dort steht. Die Wartezeit zählt der Client ([Dwell]); der Kern prüft Lage,
## Freischaltung und Abklingzeit. Reine Logik, koop-tauglich (nur Befehle, kein Zufall).

const NO_BALCONY: String = "no_balcony"
const NOT_OPEN: String = "not_open"
const OFF_BALCONY: String = "off_balcony"
const COOLDOWN: String = "cooldown"
const NO_PLAYER: String = "no_player"


## Zählt die Wartezeit auf dem Balkon (Ansicht, je Bild). Verlassen setzt zurück; nach dem
## Auslösen zählt sie neu, bis die Abklingzeit vorbei ist (der Kern lehnt zu frühe Pausen ab).
class Dwell:
	extends RefCounted
	var seconds: float = 0.0
	var need_s: float = 6.0

	func _init(p_need_s: float = 6.0) -> void:
		need_s = p_need_s

	## [param dt] Sekunden weiter; true genau einmal, wenn die Wartezeit erreicht wird.
	func advance(dt: float, on_balcony: bool) -> bool:
		if not on_balcony:
			seconds = 0.0
			return false
		var was: float = seconds
		seconds += maxf(dt, 0.0)
		return was < need_s and seconds >= need_s

	## Anteil der Wartezeit (0..1) für die Anzeige.
	func fraction() -> float:
		return clampf(seconds / maxf(need_s, 0.001), 0.0, 1.0)


## Grund, warum [param p] keine Pause nehmen kann ("" = geht).
static func problem(defs: Defs, state: GameState, p: PlayerState) -> String:
	var u: DefsUpper.UpperDef = defs.base.upper
	if u == null or p == null:
		return NO_BALCONY if p != null else NO_PLAYER
	if not state.base.rooms.has(u.room):
		return NOT_OPEN
	if not UpperFloor.on_balcony(defs, Vector2(p.x, p.z)):
		return OFF_BALCONY
	if cooldown_left_s(defs, state, p) > 0.0:
		return COOLDOWN
	return ""


## Restliche Abklingzeit (s); 0, wenn eine Pause möglich ist.
static func cooldown_left_s(_defs: Defs, state: GameState, p: PlayerState) -> float:
	var ready: int = state.base.balcony_ready.get(p.id, 0)
	return maxf(float(ready - state.sim_tick) / float(Character.TICKS_PER_S), 0.0)


## Nimmt die Pause: Buff vergeben, Abklingzeit setzen; "" bei Erfolg, sonst der Grund.
static func run(defs: Defs, state: GameState, p: PlayerState, data: Dictionary) -> String:
	var why: String = problem(defs, state, p)
	if why != "":
		return why
	var b: DefsUpper.BalconyDef = defs.base.upper.balcony
	var now: int = state.sim_tick
	var ticks: int = roundi(b.buff_s * float(Character.TICKS_PER_S))
	if b.buff != "":
		Character.add_buff(defs, p, b.buff, now, now + ticks)
	state.base.balcony_ready[p.id] = now + roundi(b.cooldown_s * float(Character.TICKS_PER_S))
	data["buff"] = b.buff
	data["seconds"] = b.buff_s
	return ""
