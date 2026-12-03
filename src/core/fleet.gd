class_name Fleet
extends RefCounted
## Fuhrpark (M5.5 Teil 3, Konzept `docs/FREIE_WELT.md` 2.2, 2.4, 4). Reine Logik ohne Nodes:
## Freischaltung und Kauf der Fahrzeuge aus balance.json (`vehicles`), Geschwindigkeit in der
## Höhe, schnellstes Reisetempo und Anfahrtszeit zur Front (Simulator-Assert „Anfahrt“),
## Passung „Blick von der Gipfelhöhe ↔ Stufenfläche“ und das Feldbüro mit Hysterese.
##
## Die Wirtschaft bleibt unangetastet: Fahrzeuge kosten nur Kapital und bringen keinen
## Multiplikator; ihre Werkzeuge arbeiten ab Kauf mit eigenem h (`tool_trees`, M5.8).

## Zu Fuß (Konzept 2.2): Reisetempo ohne Fahrzeug = Sprint.
## Größte Stufe (Index), deren Fläche ein Fahrzeug aus seiner Gipfelhöhe ganz zeigen muss.
const MAX_VIEW_STAGE: int = 6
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
## Spieler je Partie höchstens (Koop 2–4, `docs/MULTIPLAYER.md` 1.1) und Obergrenzen beim Laden
## (alle, die je in der Partie waren, R10).
const MAX_PLAYERS: int = 4
const MAX_PLAYERS_SAVED: int = 64
const MAX_INSTANCES: int = 1024
## Basislager (Weltmeter): erster Parkplatz, Abstand der Plätze, Blickrichtung der Fahrzeuge,
## Landeplätze der Schweber, Flugfeld (Mitte, Länge; gestartet wird nach −Z) und der Abstand
## der Flügler quer zur Bahn. Aus [FleetView] in den Core gezogen (M5.6: die Instanzen stehen
## im Spielstand und werden hier an ihren Heimatplatz gestellt).
const BASE_PARK: Vector2 = Vector2(-16.0, 14.0)
const PARK_SPACING: float = 10.0
const PARK_HEADING: float = 0.0
const HELIPAD_START: Vector2 = Vector2(-66.0, 4.0)
const HELIPAD_SPACING: float = 30.0
## Die Piste liegt auf dem ebenen Streifen der Karte („runway_reserve“, X −320…80, Z 200…220,
## Höhe 0 ± 0,3 m), westlich der Werkssiedlung und der Straße „road_southwest“; gestartet wird
## nach Westen (Kurs [constant RUNWAY_HEADING], Richtung −X).
const BASE_RUNWAY: Vector2 = Vector2(-240.0, 210.0)
const RUNWAY_LENGTH: float = 160.0
## Rodungsradius (m), ab dem die Piste sichtbar ist (Fabrik-Umbau Paket C: auch ab dann erst
## auf der Karte markiert).
const RUNWAY_MIN_RHO: float = 400.0
const RUNWAY_HEADING: float = PI * 0.5
## Startrichtung (−sin Kurs, −cos Kurs) und „rechts“ (cos Kurs, −sin Kurs) der Bahn.
const RUNWAY_DIR: Vector2 = Vector2(-1.0, 0.0)
const RUNWAY_RIGHT: Vector2 = Vector2(0.0, -1.0)
const WING_SPACING: float = 42.0
## Weitere Spieler (Platz-Index 1..3) bekommen eigene Reihen, bemessen nach der Modellgröße:
## Flügler hintereinander entlang der Bahn ([constant WING_ROW], länger als der Frachtjet),
## Schweber eine Landeplatz-Reihe weiter nach −Z ([constant HELIPAD_SPACING]), Bodenfahrzeuge
## eine Parkreihe aus drei Plätzen weiter nach +Z ([constant PARK_ROW]). Ab dem fünften
## gespeicherten Spieler wiederholen sich die Reihen (gleichzeitig sind höchstens vier da).
const WING_ROW: float = 50.0
const PARK_ROW: float = 3.0 * PARK_SPACING
## Befestigte Flächen des Basislagers (Weltmeter, Mitte und halbe Kanten): Parkplatz und
## Flugfeld. Dort liegen keine Stümpfe, Steine oder Grasbüschel ([method on_base_pad]).
const PARK_PAD_CENTER: Vector2 = BASE_PARK + Vector2(-PARK_SPACING, PARK_SPACING * 0.5)
const PARK_PAD_HALF: Vector2 = Vector2(PARK_SPACING * 1.7, PARK_SPACING * 1.3)
const RUNWAY_HALF_WIDTH: float = 9.0


## true, wenn der Weltpunkt auf dem Parkplatz oder dem Flugfeld des Basislagers liegt (plus
## [param margin] m).
static func on_base_pad(wx: float, wz: float, margin: float = 0.0) -> bool:
	if (
		absf(wx - PARK_PAD_CENTER.x) <= PARK_PAD_HALF.x + margin
		and absf(wz - PARK_PAD_CENTER.y) <= PARK_PAD_HALF.y + margin
	):
		return true
	return (
		absf(wx - BASE_RUNWAY.x) <= RUNWAY_LENGTH * 0.5 + margin
		and absf(wz - BASE_RUNWAY.y) <= RUNWAY_HALF_WIDTH + margin
	)


## true, wenn das Fahrzeug [param id] freigeschaltet ist (M5.8: voriges Fahrzeug der Reihe im
## Besitz; Gate Vorgänger + Preis, `docs/FORTSCHRITT.md` 2).
static func is_unlocked(defs: Defs, state: GameState, id: String) -> bool:
	var v: DefsVehicles.VehicleDef = defs.get_vehicle(id)
	return v != null and (v.req == "" or owns(state, v.req))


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
	ensure_instances(defs, state)
	return true


## Platz am Basislager (Weltmeter x, z, Kurs): Flügler nebeneinander am Anfang der Bahn
## (Echtmaßstab, M5.5b: der Frachtjet hat 40 m Spannweite), Schweber auf den Landeplätzen, die
## übrigen auf dem Parkplatz.
static func home_slot(defs: Defs, id: String, slot: int = 0) -> PackedFloat64Array:
	var row: float = float(posmod(slot, MAX_PLAYERS))
	var v: DefsVehicles.VehicleDef = defs.get_vehicle(id) if defs != null else null
	if v != null and v.controller == "wing":
		var w: int = 0
		for d: DefsVehicles.VehicleDef in defs.vehicles:
			if d.id == id:
				break
			if d.controller == "wing":
				w += 1
		var start: Vector2 = (
			BASE_RUNWAY - RUNWAY_DIR * RUNWAY_LENGTH * 0.42 + RUNWAY_RIGHT * WING_SPACING * float(w)
		)
		start += RUNWAY_DIR * WING_ROW * row
		return PackedFloat64Array([start.x, start.y, RUNWAY_HEADING])
	var hover: bool = v != null and v.controller == "hover"
	var i: int = 0
	if defs != null:
		for d: DefsVehicles.VehicleDef in defs.vehicles:
			if d.id == id:
				break
			if (d.controller == "hover") == hover and d.controller != "wing":
				i += 1
	if hover:
		var hp: Vector2 = (
			HELIPAD_START + Vector2(-HELIPAD_SPACING * float(i), -HELIPAD_SPACING * row)
		)
		return PackedFloat64Array([hp.x, hp.y, PARK_HEADING])
	var p: Vector2 = (
		BASE_PARK + Vector2(-PARK_SPACING * float(i % 3), PARK_SPACING * float(floori(i / 3.0)))
	)
	p.y += PARK_ROW * row
	return PackedFloat64Array([p.x, p.y, PARK_HEADING])


## Die Instanz des Modells [param model], die für Spieler [param player_id] bereitsteht (oder null).
static func instance_of(state: GameState, player_id: String, model: String) -> VehicleInstance:
	for id: String in state.vehicle_ids():
		var v: VehicleInstance = state.vehicles[id]
		if v.owner == player_id and v.model == model:
			return v
	return null


## Legt für jeden Spieler und jedes besessene Modell eine Instanz am Heimatplatz an, falls sie
## fehlt (Entscheidung: eigene Fahrzeug-Instanz je Spieler). Gibt die Zahl neuer Instanzen zurück.
static func ensure_instances(defs: Defs, state: GameState) -> int:
	var made: int = 0
	var pids: PackedStringArray = PackedStringArray(state.players.keys())
	pids.sort()
	# Der Host zuerst: seine Instanzen stehen genau am Heimatplatz.
	if pids.has(state.host_player):
		pids.remove_at(pids.find(state.host_player))
		pids.insert(0, state.host_player)
	for pi: int in pids.size():
		for model: String in state.fleet_owned:
			if instance_of(state, pids[pi], model) != null:
				continue
			if state.vehicles.size() >= MAX_INSTANCES:
				return made
			var v: VehicleInstance = VehicleInstance.new()
			v.id = "v%d" % state.next_vehicle
			state.next_vehicle += 1
			v.model = model
			v.owner = pids[pi]
			var h: PackedFloat64Array = home_slot(defs, model, pi)
			v.set_pose(h[0], h[1], h[2])
			state.vehicles[v.id] = v
			made += 1
	return made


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


## Rodungsradius (m) der Erstrodung im Konzessionsgebiet bei [param felled] Statistik-Bäumen
## (flächengleicher Kreis; kompakte Welt, M5.5b Teil 3).
static func front_radius(defs: Defs, felled: float, plant_world: float = 0.0) -> float:
	var k: Concession = Concession.from_defs(defs)
	k.offset = plant_world
	return k.front_radius(maxf(felled, 0.0))


## Anfahrtszeit (s) vom Basislager zur Front mit dem schnellsten Fahrzeug (Assert „Anfahrt“).
static func approach_time(defs: Defs, state: GameState) -> float:
	return (
		front_radius(defs, state.felled, state.progress.plant_world)
		/ fastest_speed(defs, state.fleet_owned)
	)


## true, wenn das Fahrzeug ein Werkzeug hat (M5.8: arbeitet ab Kauf). [param state] bleibt für
## die Aufrufer der Welt erhalten.
static func has_tool(state: GameState, v: DefsVehicles.VehicleDef) -> bool:
	return state != null and v.tool != "none" and v.tool_trees > 0.0


## Stufe (Index in zoom_stages), deren Fläche zu einem Fahrzeug passt: seine Stelle in der
## Fahrzeug-Reihe + 1 (Pick-up → 1, Hubschrauber → 4, wie vor M5.8 die Stufe des Produzenten),
## höchstens [constant MAX_VIEW_STAGE]: Wasserflugzeug und Lasten-Hubschrauber (2026-12-02, ohne
## Raumfahrt) sind Arbeitsfahrzeuge mit niedriger Gipfelhöhe und überblicken keine größere Fläche
## als der Frachtjet.
static func stage_index(defs: Defs, v: DefsVehicles.VehicleDef) -> int:
	return clampi(defs.vehicles.find(v) + 1, 0, mini(MAX_VIEW_STAGE, defs.zoom_stages.size() - 1))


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


## Feldbüro im Core (M5.6, `docs/MULTIPLAYER.md` Abschnitt 3 Punkt 9): Anker nach der
## Hysterese aus dem Rodungsradius von [param forest]; die Richtung folgt der Hauptstraße, die
## dem Bezugspunkt (Weltmeter [param ref_x], [param ref_z]; im Koop der Host) am nächsten
## liegt. true, wenn das Büro dabei umgezogen ist (nicht beim ersten Aufstellen).
static func update_office(
	state: GameState, forest: ForestState, ref_x: float, ref_z: float
) -> bool:
	forest.conc.offset = state.progress.plant_world
	# Unter dem Mindestradius gibt es noch kein Büro; der teure Musteraufbau entfällt.
	if (
		forest.conc.front_radius(state.felled) < OFFICE_MIN_RHO * 0.5
		and state.field_office_rho <= 0.0
	):
		return false
	var rho: float = forest.clear_radius(state)
	var anchor: float = office_rho(state.field_office_rho, rho)
	if anchor == state.field_office_rho:
		return false
	var moved: bool = state.field_office_rho > 0.0
	var away: bool = Vector2(ref_x, ref_z).length() > 50.0
	var angle: float = atan2(ref_z, ref_x) if away else 0.6
	state.field_office_angle = office_angle(forest.pattern().spoke_angles, angle)
	state.field_office_rho = anchor
	return moved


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
