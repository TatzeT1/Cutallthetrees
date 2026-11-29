class_name MachineExtras
extends RefCounted
## Maschinen-Statisten im Diorama (M5 Teil B, Plan M5 Schritt 3). Reine Logik, keine Nodes:
## Wie viele Statisten einer Art zu sehen sind (abhängig vom Produzentenbestand) und wo sie
## auf dem Rodungsmuster stehen. Die Darstellung (Modelle aus den CC0-Paketen, Rauchsäulen,
## Laserstrahlen) baut `MachineExtrasView` in `src/world/`.
##
## - **Anzahl** ([method count]): wächst logarithmisch mit dem Bestand des zugehörigen
##   Produzenten (gekauft + erzeugt), ab der ersten Einheit mindestens 1, höchstens
##   [member Kind.cap]; nur in den Aufstiegsstufen [member Kind.stage_min] …
##   [member Kind.stage_max] (aus großer Höhe wären Lkw kleiner als ein Bildpunkt, in
##   Bodennähe sind Orbitallaser unpassend).
## - **Größe** ([method stage_scale]): Diorama-Überhöhung je Stufe wie bei den
##   Baumgruppen-Kacheln, damit ein Statist aus jeder Höhe etwa gleich groß im Bild steht.
## - **Ort** ([method place]): deterministisch aus (Art, Index, seed) auf dem
##   [ClearingPattern]: an der Rodungsfront (knapp innerhalb des Waldrands), auf den
##   Hauptstraßen, am Betriebshof nahe der Mitte, schwebend über dem Waldrand oder als
##   Strahl in den Waldrand.

## Wo eine Art steht: FRONT = gerodeter Boden knapp vor dem Waldrand, ROAD = auf einer
## Hauptstraße, BASE = Betriebshof nahe der Mitte, AIR = schwebend über dem Waldrand,
## FIRE = im Waldrand (Rauchsäulen), BEAM = Strahl von oben in den Waldrand.
enum Placement { FRONT, ROAD, BASE, AIR, FIRE, BEAM }

const PLACEMENT_NAMES: PackedStringArray = ["front", "road", "base", "air", "fire", "beam"]
## Diorama-Überhöhung je Aufstiegsstufe (0-basiert). Aus der Höhe stünde ein 8-m-Lkw sonst
## als Bruchteil eines Bildpunkts im Bild (Stufe 4: 300 m Augenhöhe, Front in ~2 km).
const STAGE_SCALE: PackedFloat64Array = [1.0, 1.5, 4.0, 15.0, 50.0, 150.0, 450.0, 1400.0, 4000.0]
## Anteil des Rodungsradius, in dem die Statisten der Front stehen (innen … außen).
const FRONT_BAND: Vector2 = Vector2(0.55, 0.93)
## Straßen-Statisten: von … bis (Anteil des Rodungsradius; Straßen laufen bis 1,85 · ρ vor).
const ROAD_BAND: Vector2 = Vector2(0.3, 1.45)
## Betriebshof: Abstand von der Mitte (Anteil von ρ) und Breite des Sektors (rad).
const BASE_BAND: Vector2 = Vector2(0.4, 0.62)
const BASE_SECTOR: float = 0.9
## Schwebende Statisten und Rauchsäulen: Anteil von ρ (über bzw. im Waldrand).
const AIR_BAND: Vector2 = Vector2(0.98, 1.12)
const FIRE_BAND: Vector2 = Vector2(1.01, 1.1)
## Grundrichtung der Ego-Kamera (θ = −90°, Blick nach −Z): Die ersten Statisten jeder Art
## stehen dort, weitere abwechselnd links und rechts davon (beim Umsehen kommen alle ins
## Bild, aber schon der erste Blick zeigt den Betrieb).
const VIEW_THETA: float = -PI * 0.5
## Mindestabstand zur Mitte (m), damit in Stufe 1 nichts im Spieler steht.
const MIN_RADIUS: float = 9.0


## Art von Statisten (Daten aus data/asset_map.json, `machine_extras`).
class Kind:
	extends RefCounted
	var id: String = ""
	## Produzent, dessen Bestand die Anzahl bestimmt (z. B. "p3").
	var producer: String = ""
	## Darstellung: Rollen der Asset-Schicht (abwechselnd) oder ein prozedurales Modell
	## ("smoke", "laser"); das wertet nur die Welt aus.
	var roles: PackedStringArray = []
	var procedural: String = ""
	## Sichtbar in den Aufstiegsstufen stage_min … stage_max (0-basiert, inklusive).
	var stage_min: int = 0
	var stage_max: int = 8
	## Statisten je Verdopplung des Bestands und Höchstzahl.
	var per_doubling: float = 1.0
	var cap: int = 8
	var placement: Placement = Placement.FRONT
	## Größe vor der Überhöhung (m, größte Ausdehnung) und Schwebehöhe (Vielfaches davon).
	var size_m: float = 8.0
	var hover: float = 0.0
	## Drehung des Modells (rad), damit seine Front in Kursrichtung zeigt.
	var yaw_offset: float = 0.0
	## Obergrenze der Diorama-Überhöhung (Gebäude sollen nicht kilometergroß werden).
	var max_scale: float = 1.0e9


## Ein platzierter Statist: Bodenpunkt (x, z in m), Kurs (rad, wie rotation.y),
## Größenfaktor (Modell × Faktor), Höhe über dem Boden (m) und Index der Rolle.
class Spot:
	extends RefCounted
	var pos: Vector2 = Vector2.ZERO
	var heading: float = 0.0
	var scale: float = 1.0
	var lift: float = 0.0
	var role_index: int = 0


## Bestand eines Produzenten: gekaufte plus erzeugte Einheiten (P8 erzeugt P7).
static func owned_units(state: GameState, producer_id: String) -> float:
	if state == null:
		return 0.0
	return float(state.get_bought(producer_id)) + floorf(state.get_produced(producer_id))


## Anzahl der Statisten einer Art bei [param owned] Einheiten in Stufe [param stage].
static func count(kind: Kind, owned: float, stage: int) -> int:
	if kind == null or stage < kind.stage_min or stage > kind.stage_max or not owned >= 1.0:
		return 0
	var n: int = floori(kind.per_doubling * log(1.0 + owned) / log(2.0) + 0.5)
	return clampi(n, 1, maxi(kind.cap, 1))


## Anzahl je Art (gleiche Reihenfolge wie [param kinds]) für den Spielstand.
static func counts(kinds: Array[Kind], state: GameState, stage: int) -> PackedInt32Array:
	var out: PackedInt32Array = PackedInt32Array()
	for k: Kind in kinds:
		out.append(count(k, owned_units(state, k.producer), stage))
	return out


## Diorama-Überhöhung der Stufe [param stage] (0-basiert, außerhalb begrenzt).
static func stage_scale(stage: int) -> float:
	return STAGE_SCALE[clampi(stage, 0, STAGE_SCALE.size() - 1)]


## Platzierung von [param n] Statisten der Art [param kind] (Index [param kind_index] für
## eigene Zufallsfolgen) in Stufe [param stage] beim Rodungsradius [param rho] auf dem
## Muster [param pattern]. Deterministisch; Punkte außerhalb des Amazonas-Umrisses (nur in
## den letzten Stufen) entfallen bei Front, Feuer und Strahl.
static func place(
	kind: Kind, kind_index: int, n: int, stage: int, pattern: ClearingPattern, rho: float
) -> Array[Spot]:
	var out: Array[Spot] = []
	if kind == null or pattern == null or n <= 0 or not (rho > 0.0) or is_inf(rho):
		return out
	var s: float = minf(stage_scale(stage), kind.max_scale)
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = hash(["extras", kind.id, kind_index, pattern.seed_value])
	var base_angle: float = VIEW_THETA + rng.randf_range(-0.35, 0.35)
	var step: float = TAU / float(n)
	for i: int in n:
		var spot: Spot = Spot.new()
		spot.role_index = i % maxi(kind.roles.size(), 1)
		spot.scale = s * rng.randf_range(0.9, 1.1)
		# Abwechselnd rechts und links der Blickrichtung: 0, +1, −1, +2, −2 … Schritte.
		var slot: float = ceilf(i * 0.5) * (1.0 if i % 2 == 1 else -1.0)
		var theta: float = base_angle + step * (slot + rng.randf_range(-0.3, 0.3))
		var ok: bool = true
		match kind.placement:
			Placement.ROAD:
				var k: int = i % pattern.spoke_angles.size()
				theta = pattern.spoke_angles[k]
				var r_road: float = rho * rng.randf_range(ROAD_BAND.x, ROAD_BAND.y)
				r_road = maxf(r_road, MIN_RADIUS + kind.size_m * s)
				spot.pos = Vector2(cos(theta), sin(theta)) * r_road
				# Entlang der Straße, abwechselnd hin und zurück.
				spot.heading = _heading_toward(theta) + (PI if i % 2 == 1 else 0.0)
			Placement.BASE:
				theta = base_angle + rng.randf_range(-0.5, 0.5) * BASE_SECTOR
				var r_base: float = rho * rng.randf_range(BASE_BAND.x, BASE_BAND.y)
				spot.pos = Vector2(cos(theta), sin(theta)) * maxf(r_base, MIN_RADIUS + 4.0 * s)
				spot.heading = rng.randf() * TAU
			_:
				var band: Vector2 = _band(kind.placement)
				var f: float = rng.randf_range(band.x, band.y)
				spot.pos = front_point(pattern, theta, f * rho)
				ok = pattern.is_forest_land(spot.pos)
				# Zum Wald hin gewandt, etwas schräg.
				spot.heading = _heading_toward(theta) + rng.randf_range(-0.6, 0.6)
				if spot.pos.length() < MIN_RADIUS + kind.size_m * s * 0.5:
					spot.pos = spot.pos.normalized() * (MIN_RADIUS + kind.size_m * s * 0.5)
		# Am Boden nur auf gerodeter Fläche (zu Fuß ist die Start-Lichtung kleiner als ein Lkw).
		if kind.placement in [Placement.FRONT, Placement.ROAD, Placement.BASE]:
			ok = ok and pattern.effective_radius(spot.pos) < rho
		if kind.placement == Placement.AIR:
			spot.lift = kind.hover * kind.size_m * spot.scale * rng.randf_range(0.8, 1.25)
		if ok:
			out.append(spot)
	return out


## Bodenpunkt in Richtung [param theta], dessen wirksamer Radius [param r_eff] ist (der Punkt
## wird bei ρ = r_eff gerodet). Bisektion auf r / g(θ, r) = r_eff; Seitenstraßen machen die
## Funktion stückweise, dann gilt der erste gefundene Schnittpunkt.
static func front_point(pattern: ClearingPattern, theta: float, r_eff: float) -> Vector2:
	var dir: Vector2 = Vector2(cos(theta), sin(theta))
	var lo: float = r_eff * 0.2
	var hi: float = r_eff * 4.0
	if _excess(pattern, theta, lo, r_eff) > 0.0 or _excess(pattern, theta, hi, r_eff) < 0.0:
		return dir * r_eff
	for _k: int in 24:
		var mid: float = (lo + hi) * 0.5
		if _excess(pattern, theta, mid, r_eff) < 0.0:
			lo = mid
		else:
			hi = mid
	return dir * lo


static func _excess(pattern: ClearingPattern, theta: float, r: float, r_eff: float) -> float:
	return r / pattern.gain(r, theta) - r_eff


## Absenkung der Erdkugel (m) im Abstand [param r] (m) vom Ursprung (Boden-Shader und
## Picking rechnen auf der Kugel mit [param earth_radius]).
static func ground_drop(r: float, earth_radius: float) -> float:
	var rr: float = minf(absf(r), earth_radius)
	return earth_radius - sqrt(earth_radius * earth_radius - rr * rr)


## Kurs (rad, wie rotation.y: 0 = Blick nach −Z), mit dem man in Richtung [param theta]
## (Winkel in der x-z-Ebene, x = Osten, z = Süden) schaut.
static func _heading_toward(theta: float) -> float:
	return atan2(-cos(theta), -sin(theta))


static func _band(p: Placement) -> Vector2:
	match p:
		Placement.AIR:
			return AIR_BAND
		Placement.FIRE, Placement.BEAM:
			return FIRE_BAND
		_:
			return FRONT_BAND


## Platzierung zum Namen aus asset_map.json (-1 = unbekannt).
static func placement_from_name(p_name: String) -> int:
	return PLACEMENT_NAMES.find(p_name)
