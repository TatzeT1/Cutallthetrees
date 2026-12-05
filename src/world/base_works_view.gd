class_name BaseWorksView
extends Node3D
## Das Werk in der Basis (Paket B8, `docs/PLAN_BASIS.md` 3.3): hält die [FactoryWorld] (Bauteile,
## Güter auf den Bändern, Statusleuchten, Maschinenanimation) auf dem ebenen Raumboden und gleicht
## sie mit `state.base.works` ab. Liefert dem Spieler Kollision ([method walls]) und begehbare
## Flächen ([method floors]) des Werks und beantwortet den Blick-Treffer ([method pick]).
## Koordinaten sind Basis-Koordinaten (Ursprung (0, 0), keine Verschiebung).

var view: FactoryWorld = FactoryWorld.new()

var _works: FactoryWorks = null
var _walls: PackedFloat32Array = PackedFloat32Array()
var _walls_rev: int = -1
var _flo: FactoryFloors.Result = null
var _flo_rev: int = -1


func _ready() -> void:
	name = "BaseWorksView"
	view.name = "WorksView"
	view.ground = Callable(self, "ground_at")
	view.visible = false
	view.set_process(false)
	add_child(view)


## Ebener Raumboden.
func ground_at(_wx: float, _wz: float) -> float:
	return 0.0


## Gleicht mit der Partie ab (je Bild; ohne Änderung fast kostenlos).
func sync(session: GameSession) -> void:
	if session == null or session.state == null or not FactoryPricing.f3(session.defs):
		_off()
		return
	var w: FactoryWorks = session.state.works
	if w == null:
		_off()
		return
	if w != _works:
		_works = w
		_walls_rev = -1
		_flo_rev = -1
		view.bind(w.map, w.sim)
	view.visible = true
	view.set_process(true)


## Das Werk der Ansicht (null ohne Werk).
func works() -> FactoryWorks:
	return _works if view.visible else null


## Kollisionsboxen der festen Teile und Geländer ([WallBoxes], Basis-Meter); nur bei geänderter
## Karte neu gebaut.
func walls() -> PackedFloat32Array:
	var w: FactoryWorks = works()
	if w == null:
		return PackedFloat32Array()
	if w.map.rev != _walls_rev:
		_walls_rev = w.map.rev
		_walls = FactoryLink.solid_walls(w)
		_walls.append_array(_floors(w).walls)
	return _walls


## Begehbare Flächen (Fundamente, Rampen, Treppen) in Basis-Metern ([WallBoxes.FLOOR_STRIDE]).
func floors() -> PackedFloat32Array:
	var w: FactoryWorks = works()
	if w == null:
		return PackedFloat32Array()
	return _floors(w).floors


func _floors(w: FactoryWorks) -> FactoryFloors.Result:
	if _flo == null or _flo_rev != w.map.rev:
		_flo_rev = w.map.rev
		_flo = FactoryFloors.build(w.fd, w.map, w.pads, Callable())
	return _flo


## Teil auf dem Blickstrahl ([param org] Basis-Meter, [param dir] normiert) bis [param max_t] m:
## {id, t}, id −1 ohne Treffer.
func pick(org: Vector3, dir: Vector3, max_t: float) -> Dictionary:
	var w: FactoryWorks = works()
	if w == null:
		return {"id": -1, "t": INF}
	return BuildPick.ray_part(w.fd, w.map, view.ground, org, dir, true, max_t)


func _off() -> void:
	if view.visible:
		view.visible = false
		view.set_process(false)
	_works = null
