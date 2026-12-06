class_name BuildHudModel
extends RefCounted
## Zahlen des Bau-HUDs (M5.9 Paket UI; `docs/HOLZWIRTSCHAFT.md` 7.2): Kosten der Vorschau,
## Kapital, Teile-Zahl, Strom (φ aus dem Planungsrechner [FactoryPlan]) und Engpass. Der
## Planungsrechner läuft nur, wenn sich das Werk oder die Freischaltungen ändern
## ([method plan_for]), nicht in jedem Bild. Reine Logik ohne Nodes.

## Der Engpass-Text kommt aus [member FactoryPlan.Result.bottleneck]: "none", "intake", "power",
## "unpowered", "belt:<Segment>", "node:<Teil-ID>".
const BN_NONE: String = "none"
const BN_INTAKE: String = "intake"
const BN_POWER: String = "power"
const BN_UNPOWERED: String = "unpowered"
const BN_BELT: String = "belt"
const BN_NODE: String = "node"

var plan: FactoryPlan.Result = null
## Dasselbe ohne Strom-Engpass ([method capacity_for]).
var capacity: FactoryPlan.Result = null

var _key: String = ""


## Kennzahlen für die Anzeige.
class Stats:
	extends RefCounted
	var parts: int = 0
	var parts_max: int = 0
	var capital: float = 0.0
	## Kosten (netto) der Vorschau bzw. Erstattung beim Abriss.
	var cost: float = 0.0
	var refund: float = 0.0
	## φ des knappsten Stromnetzes (1 = voll versorgt) und ob es überhaupt Strom gibt.
	var phi: float = 1.0
	var has_power: bool = false
	var demand_mw: float = 0.0
	var supply_mw: float = 0.0
	## Engpass: Art (BN_*) und Argument (Teil-ID bzw. Segment-ID, −1 = keins).
	var bottleneck: String = BuildHudModel.BN_NONE
	var bottleneck_arg: int = -1
	## Fertig gerechnet (false ohne Werk).
	var solved: bool = false


## Gerechnetes Werk (zwischengespeichert, bis sich Karte, Netz oder Freischaltung ändern).
func plan_for(s: GameSession, w: FactoryWorks) -> FactoryPlan.Result:
	_solve(s, w)
	return plan


## Dasselbe Werk ohne Strom-Engpass (φ = 1): was das Layout bei reichlichem Zulauf schafft. Das
## ist die Soll-Rate der Werks-Karte; der Strom steht getrennt als φ im Bau-HUD. Ein Heizwerk, das
## sich aus den Spänen der eigenen Säge speist, kommt im Planungsrechner nicht von allein in Gang.
func capacity_for(s: GameSession, w: FactoryWorks) -> FactoryPlan.Result:
	_solve(s, w)
	return capacity


func _solve(s: GameSession, w: FactoryWorks) -> void:
	var open: PackedStringArray = FactoryUnlocks.of(s.defs, s.state)
	var key: String = "%d|%d|%s" % [w.map.rev, w.revision, ",".join(open)]
	if plan != null and key == _key:
		return
	_key = key
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	var ctx: FactoryPlanContext = FactoryUnlocks.plan_context(s.defs, s.state)
	# Soll = was das Werk bei reichlichem Zulauf schafft: ein Los je Sekunde und Annahme.
	ctx.intake_stems_s = float(fd.lot_stems * w.map.count_type("intake"))
	if s.defs.tube.enabled and w.has_chute():
		# Mit Schacht begrenzt der Durchsatz der Röhre den Zulauf (Lose/min -> Stämme/s).
		var lots_s: float = s.defs.tube.rate_at(s.state.base.tube.level) / 60.0
		ctx.intake_stems_s = lots_s * float(fd.lot_stems)
	for id: int in w.route_market:
		var trucks: int = w.route_trucks.get(id, 1)
		var path: FactoryLogistics.Path = w.route_path.get(id)
		ctx.routes[id] = FactoryLogistics.Route.make(id, w.route_market[id], trucks, path)
	plan = FactoryPlan.solve(fd, w.map, ctx)
	ctx.ignore_power = true
	capacity = FactoryPlan.solve(fd, w.map, ctx)


## Kennzahlen der Partie [param s] mit der Vorschau [param pv].
func stats(s: GameSession, w: FactoryWorks, pv: BuildPreview.Result) -> Stats:
	var st: Stats = Stats.new()
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	st.parts = w.map.count()
	st.parts_max = fd.limit("parts")
	st.capital = s.state.capital
	if pv != null:
		st.cost = pv.price if pv.kind != BuildPreview.KIND_DEMOLISH else 0.0
		st.refund = pv.refund
	if w.map.count() == 0:
		return st
	var r: FactoryPlan.Result = plan_for(s, w)
	st.solved = true
	st.phi = r.phi
	st.demand_mw = r.demand_mw
	st.supply_mw = r.supply_mw
	st.has_power = r.demand_mw > 0.0 or r.supply_mw > 0.0
	var parts: PackedStringArray = r.bottleneck.split(":")
	st.bottleneck = parts[0]
	st.bottleneck_arg = int(parts[1]) if parts.size() > 1 else -1
	return st


## Key des Engpass-Texts ([param kind] = BN_*).
static func bottleneck_key(kind: String) -> String:
	return "BUILD_BN_%s" % kind.to_upper()
