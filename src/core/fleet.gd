class_name Fleet
extends RefCounted
## Fuhrpark (M5.5 Teil 3, Konzept `docs/FREIE_WELT.md` 2.2, 2.4, 4). Reine Logik ohne Nodes:
## Freischaltung und Kauf der Fahrzeuge aus balance.json (`vehicles`), Geschwindigkeit in der
## Höhe, schnellstes Reisetempo und Anfahrtszeit zur Front (Simulator-Assert „Anfahrt“),
## Passung „Blick von der Gipfelhöhe ↔ Stufenfläche“ und das Feldbüro mit Hysterese.
##
## Die Wirtschaft bleibt unangetastet: Fahrzeuge kosten nur Kapital und bringen keinen
## Multiplikator; ihre Werkzeuge sind die vorhandenen Klick-Upgrades (`tool_upgrade`).

## Zu Fuß (Konzept 2.2): Reisetempo ohne Fahrzeug = Sprint.
const WALK_SPEED: float = PlayerMotion.SPRINT_SPEED
## Feldbüro (Konzept 2.4): auf 0,9 · ρ; zieht um, sobald ρ um diesen Faktor gewachsen ist.
const OFFICE_RHO_FACTOR: float = 0.9
const OFFICE_MOVE_FACTOR: float = 1.25
## Kleinster Rodungsradius (m), ab dem es ein Feldbüro gibt (vorher genügt das Basislager).
const OFFICE_MIN_RHO: float = 400.0
## Simulator-Assert „Anfahrt“: Rodungsradius / Reisetempo höchstens so viele Sekunden.
const APPROACH_MAX_S: float = 180.0
## Blick von der Gipfelhöhe: die Stufenfläche muss bei einer Neigung in diesem Bereich (Grad
## unter der Waagerechten) ins Bild passen ([method ceiling_view_pitch]).
const CEILING_PITCH_MIN: float = -60.0
const CEILING_PITCH_MAX: float = -8.0


## true, wenn das Fahrzeug [param id] freigeschaltet ist (Produzent gekauft).
static func is_unlocked(defs: Defs, state: GameState, id: String) -> bool:
	var v: DefsVehicles.VehicleDef = defs.get_vehicle(id)
	return v != null and state.get_bought(v.req_producer) >= maxi(v.req_count, 1)


static func owns(state: GameState, id: String) -> bool:
	return state.fleet_owned.has(id)


## Kaufbar: freigeschaltet, noch nicht besessen, genug Kapital.
static func can_buy(defs: Defs, state: GameState, id: String) -> bool:
	var v: DefsVehicles.VehicleDef = defs.get_vehicle(id)
	return (
		v != null
		and not owns(state, id)
		and is_unlocked(defs, state, id)
		and state.capital >= v.cost
	)


## Kauft das Fahrzeug [param id]. false, wenn nicht möglich.
static func buy(defs: Defs, state: GameState, id: String) -> bool:
	if not can_buy(defs, state, id):
		return false
	state.capital -= defs.get_vehicle(id).cost
	state.fleet_owned.append(id)
	return true


## Fahrzeuge, die freigeschaltet, aber noch nicht gekauft sind (in Datenreihenfolge).
static func offers(defs: Defs, state: GameState) -> Array[DefsVehicles.VehicleDef]:
	var out: Array[DefsVehicles.VehicleDef] = []
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		if not owns(state, v.id) and is_unlocked(defs, state, v.id):
			out.append(v)
	return out


## Das nächste noch gesperrte Fahrzeug (Ausblick) oder null.
static func teaser(defs: Defs, state: GameState) -> DefsVehicles.VehicleDef:
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		if not owns(state, v.id) and not is_unlocked(defs, state, v.id):
			return v
	return null


## Höchstgeschwindigkeit (m/s) in der Höhe [param h] über Grund (Konzept 2.2), begrenzt auf
## die Gipfelhöhe.
static func v_max(v: DefsVehicles.VehicleDef, h: float) -> float:
	if v.speed_ref_height <= 0.0:
		return v.speed_ground
	var hh: float = clampf(h, 0.0, v.ceiling) if v.ceiling > 0.0 else maxf(h, 0.0)
	return v.speed_ground * (1.0 + hh / v.speed_ref_height)


## Reisetempo: am Boden bzw. an der Gipfelhöhe.
static func travel_speed(v: DefsVehicles.VehicleDef) -> float:
	return v_max(v, v.ceiling)


## Schnellstes Reisetempo des Fuhrparks (zu Fuß: [constant WALK_SPEED]).
static func fastest_speed(defs: Defs, owned: PackedStringArray) -> float:
	var best: float = WALK_SPEED
	for id: String in owned:
		var v: DefsVehicles.VehicleDef = defs.get_vehicle(id)
		if v != null:
			best = maxf(best, travel_speed(v))
	return best


## Rodungsradius (m) bei [param felled] gefällten Bäumen (flächengleicher Kreis).
static func front_radius(felled: float) -> float:
	return VantageMath.stage_radius(maxf(felled, 0.0))


## Anfahrtszeit (s) vom Basislager zur Front mit dem schnellsten Fahrzeug (Assert „Anfahrt“).
static func approach_time(defs: Defs, state: GameState) -> float:
	return front_radius(state.felled) / fastest_speed(defs, state.fleet_owned)


## true, wenn das Werkzeug des Fahrzeugs arbeitet (Klick-Upgrade gekauft).
static func has_tool(state: GameState, v: DefsVehicles.VehicleDef) -> bool:
	return v.tool != "none" and v.tool_upgrade != "" and state.has_upgrade(v.tool_upgrade)


## Stufe (Index in zoom_stages), deren Fläche zu einem Fahrzeug passt: die Stufe seines
## freischaltenden Produzenten (P5 → Stufe 5).
static func stage_index(defs: Defs, v: DefsVehicles.VehicleDef) -> int:
	return clampi(defs.producer_index(v.req_producer), 0, defs.zoom_stages.size() - 1)


## Neigung (Grad, negativ = nach unten), bei der die Fläche der Stufe mit [param trees]
## Bäumen genau ins Bild passt (Passung 1), aus der Gipfelhöhe [param ceiling]. NAN, wenn es
## zwischen [constant CEILING_PITCH_MIN] und [constant CEILING_PITCH_MAX] keine solche gibt.
static func ceiling_view_pitch(ceiling: float, trees: float) -> float:
	var fog: float = ViewEnvelope.at(ceiling).fog_density
	var lo: float = CEILING_PITCH_MIN
	var hi: float = CEILING_PITCH_MAX
	var r_lo: float = VantageMath.fit_ratio(ceiling, lo, ViewEnvelope.FOV, fog, trees)
	var r_hi: float = VantageMath.fit_ratio(ceiling, hi, ViewEnvelope.FOV, fog, trees)
	# Flacher Blick zeigt mehr Fläche: r_hi >= r_lo.
	if r_hi < 1.0 or r_lo > 1.0:
		return NAN
	for _i: int in 48:
		var mid: float = (lo + hi) * 0.5
		if VantageMath.fit_ratio(ceiling, mid, ViewEnvelope.FOV, fog, trees) >= 1.0:
			hi = mid
		else:
			lo = mid
	return (lo + hi) * 0.5


## Rodungsradius, an dem das Feldbüro steht, wenn die Front bei [param rho] liegt und es
## bisher bei [param current] stand (0 = keins): zieht erst um, wenn ρ um
## [constant OFFICE_MOVE_FACTOR] gewachsen ist (Hysterese).
static func office_rho(current: float, rho: float) -> float:
	if rho < OFFICE_MIN_RHO or not is_finite(rho):
		return current
	if current <= 0.0 or rho >= current * OFFICE_MOVE_FACTOR or rho < current:
		return rho
	return current


## Lage des Feldbüros (Weltmeter x, z) beim Anker [param anchor_rho] in Richtung
## [param angle] (rad, vom Ursprung aus; das Büro steht auf 0,9 · ρ).
static func office_position(anchor_rho: float, angle: float) -> Vector2:
	return Vector2(cos(angle), sin(angle)) * anchor_rho * OFFICE_RHO_FACTOR


## Richtung des Feldbüros: die Hauptstraße ([member ClearingPattern.spoke_angles]), die der
## Richtung [param angle] (rad, vom Ursprung zum Spieler) am nächsten liegt. Auf den
## Hauptstraßen ist bei 0,9 · ρ immer gerodet (sie laufen der Front voraus).
static func office_angle(spokes: PackedFloat64Array, angle: float) -> float:
	var best: float = angle
	var best_d: float = INF
	for s: float in spokes:
		var d: float = absf(wrapf(s - angle, -PI, PI))
		if d < best_d:
			best_d = d
			best = s
	return best
