class_name ScreenshotFactory
extends RefCounted
## Screenshot-Zustände für das Werk in der Welt (M5.7 Holzwirtschaft Teil 3). Argument
## `--werk=<art>` (in `tools/screenshot.gd` an [ScreenshotHand] als `werk:<art>` gereicht):
## - `p2`, `p3`, `p4`, `p9`  Musterwerke bis zu dieser Phase (Veredelung 1, 2, 3, 8), Blick aus der
##   Ego-Sicht auf das Musterwerk der Phase (P9: alle),
## - `jam`     P2-Werk und eine Linie ohne Rampe: die Säge meldet „Ausgang voll“, das Band davor
##   staut (Lose übereinander, Engpass-Schild),
## - `spill`   P2-Werk ohne erstes Heizwerk: die Späne kippen auf den Reststoff-Haufen,
## - `plant`   P4-Werk, Blick auf das Kohlekraftwerk mit Rauch,
## - `far`     P9-Werk aus 300 m Entfernung (Fern-Modelle),
## - `docks`   P4-Werk von schräg oben auf die Rampen: Rampen-Lkw mit dem Heck an der Rampe, ohne
##   in Maschinen zu ragen; Ladetore im Zaun (Playtest-Runde 2, A2).

## Spalte der Stau-Linie (Felder; das P2-Musterwerk liegt bei x 0 … 14, y 30 … 36).
const JAM_X: int = 20
## Mindestabstand (m) des Kamera-Standorts zu Wänden (Paket Q, H8).
const CLEAR_M: float = 3.0
## Phase -> Veredelungsstufe.
const LEVELS: Dictionary[String, int] = {
	"p2": 1, "p3": 2, "p4": 3, "p9": 8, "jam": 1, "spill": 1, "plant": 3, "far": 8, "docks": 3
}

## Datenwert `factory3.active` vor dem ersten Umschalten (−1: noch nicht gemerkt).
static var _f3_data: int = -1


## Stellt `factory3.active` nach einem Zustand der alten Musterwerke wieder her.
static func restore() -> void:
	if _f3_data >= 0 and GameManager.defs != null:
		GameManager.defs.factory3.active = _f3_data == 1


## Spielstand vor dem Start: Veredelung setzen, Musterwerke kostenlos übergeben, ggf. ein Teil
## entfernen.
static func prepare_state(spec: String, st: GameState) -> void:
	var defs: Defs = GameManager.defs
	# Die alten Musterwerke (F2) zeichnet nur der alte FactoryView, also mit ausgeschalteter F3;
	# [method restore] stellt die Daten für die folgenden Zustände des Batches wieder her.
	if _f3_data < 0:
		_f3_data = 1 if defs.factory3.active else 0
	defs.factory3.active = ScreenshotWerk.handles(spec) and _f3_data == 1
	if ScreenshotWerk.handles(spec):
		return
	st.refinement_level = LEVELS.get(spec, 1)
	Factory.grant(defs, st)
	match spec:
		"jam":
			# Eigene Linie neben dem Musterwerk: Annahme -> 6 Bänder -> Säge -> 2 Bänder ins Leere.
			var fl: FactoryLayout = st.factory
			fl.add(FactoryLayout.Entity.make("intake", JAM_X, 4))
			for y: int in range(6, 12):
				fl.add(FactoryLayout.Entity.make("belt", JAM_X, y))
			fl.add(FactoryLayout.Entity.make("sawmill", JAM_X, 12))
			fl.add(FactoryLayout.Entity.make("belt", JAM_X, 14))
			fl.add(FactoryLayout.Entity.make("belt", JAM_X, 15))
		"spill":
			DebugTools.factory_remove(st, "power_wood")
	Factory.refresh(defs, st)


## Kamera einrichten. false bei einem Fehler (Meldung per push_error).
static func setup(spec: String, world: GameWorld) -> bool:
	if ScreenshotWerk.handles(spec):
		return ScreenshotWerk.setup(spec, world)
	if not LEVELS.has(spec):
		push_error("SCREENSHOT: unbekanntes --werk=%s" % spec)
		return false
	world.sync(true)
	var fv: FactoryView = world.factory
	if fv.layout == null or fv.shown_count() <= 0:
		push_error("SCREENSHOT: --werk=%s: kein Werk sichtbar" % spec)
		return false
	# Einmal rechnen, damit die Rampen-Lkw als Wände für die Standortwahl bekannt sind.
	fv.fast_forward(0.05)
	var defs: Defs = GameManager.defs
	var fd: DefsFactory.FactoryDef = defs.factory
	var target: Vector2 = Vector2.ZERO
	match spec:
		"p2", "p3", "p4":
			target = _blueprint_center(defs, LEVELS[spec])
			_view(world, _spot(world, fv, target, [16.0, 20.0, 12.0, 26.0]), target, 1.7, 1.2)
		"p9":
			target = FactoryVisual.center_of(fd, fv.layout, fv.area)
			_view(world, _spot(world, fv, target, [30.0, 22.0, 40.0, 16.0]), target, 1.7, 2.0)
		"jam":
			var spots: Array[Vector3] = FactoryVisual.bottlenecks(fd, fv.layout, fv.result, 8)
			if spots.is_empty():
				push_error("SCREENSHOT: --werk=jam: kein gestautes Band")
				return false
			var belt: Vector2 = FactoryVisual.to_world(JAM_X * 2.0 + 1.0, 18.0)
			target = Vector2(spots[0].x, spots[0].y)
			# Paket Q (N9): von der Seite, damit Annahme (Bandanfang), Stau, Säge und der
			# Prellbock am offenen Ende im Bild sind (vorher lief das Band links aus dem Bild).
			_view(world, belt + Vector2(12.0, 1.0), belt + Vector2(0.0, -1.5), 1.7, 0.6)
		"spill":
			var i: int = _first(fv, func(k: int) -> bool: return fv.result.side_spill[k] > 1e-9)
			if i < 0:
				push_error("SCREENSHOT: --werk=spill: kein Überlauf")
				return false
			target = FactoryVisual.pile_at(
				fd.part(fv.layout.entities[i].type), fv.layout.entities[i]
			)
			_view(world, _spot(world, fv, target, [7.0, 9.0, 5.0, 12.0]), target, 1.7, 0.4)
		"plant":
			var i: int = _first(
				fv, func(k: int) -> bool: return fv.layout.entities[k].type == "power_coal"
			)
			if i < 0:
				push_error("SCREENSHOT: --werk=plant: kein Kohlekraftwerk")
				return false
			target = _center(fv, i)
			_view(world, _spot(world, fv, target, [36.0, 42.0, 30.0, 48.0]), target, 1.7, 12.0)
		"docks":
			var d: int = _first(
				fv, func(k: int) -> bool: return fv.layout.entities[k].type == "dock"
			)
			if d < 0:
				push_error("SCREENSHOT: --werk=docks: keine Rampe")
				return false
			target = _center(fv, d) + Vector2(8.0, -6.0)
			_view(world, target + Vector2(-24.0, -26.0), target, 14.0, 0.0)
		"far":
			target = FactoryVisual.center_of(fd, fv.layout, fv.area)
			var edge: float = FactoryVisual.site_rect(fv.area).position.x
			var from: Vector2 = Vector2(edge - FactoryVisual.FAR_RANGE - 20.0, target.y + 60.0)
			_view(world, from, target, 60.0, 0.0)
	fv.fast_forward(6.0)
	print(
		(
			"SCREENSHOT: --werk=%s: %d Bauteile, %d Lose, Fernstufe %s, Rauch %d"
			% [spec, fv.shown_count(), fv.stats()["lots"], str(fv.far_mode), fv.stats()["smoke"]]
		)
	)
	return true


## Mitte (Welt-x/z) des vollen Musterwerks der Veredelung [param level].
static func _blueprint_center(defs: Defs, level: int) -> Vector2:
	var id: String = Factory.blueprint_id(defs, level, Factory.SIZE_FULL)
	var tmp: FactoryLayout = FactoryLayout.new()
	for e: FactoryLayout.Entity in Factory.blueprint_cells(defs, id):
		tmp.entities.append(e)
	return FactoryVisual.center_of(defs.factory, tmp, Factory.area(defs, GameManager.session.state))


## Freier Standort für die Kamera im Abstand [param radii] (m, in dieser Reihenfolge) um
## [param target]: auf dem Gelände, nicht in einem Bauteil, mit 2 m Luft (16 Richtungen, zuerst
## aus Südwesten, damit die Sonne von hinten kommt). Paket Q (H8): auch mit
## [constant CLEAR_M] Abstand zu allen Wänden der Welt (Maschinen samt Überstand, Rampen-Lkw,
## Gebäude), sonst steckten Hand und Werkzeug in der Holzannahme oder einem Lkw.
static func _spot(world: GameWorld, fv: FactoryView, target: Vector2, radii: Array) -> Vector2:
	var fd: DefsFactory.FactoryDef = GameManager.defs.factory
	var site: Rect2 = FactoryVisual.site_rect(fv.area).grow(-3.0)
	for r: float in radii:
		for k: int in 16:
			var a: float = PI * 0.75 + TAU * float(k) / 16.0 * (1.0 if k % 2 == 0 else -1.0)
			var p: Vector2 = target + Vector2(cos(a), -sin(a)) * r
			if site.has_point(p) and _free(fv, fd, p) and _clear_of_walls(world, p):
				return p
	var r0: float = radii[0]
	return target + Vector2(-r0, r0)


static func _free(fv: FactoryView, fd: DefsFactory.FactoryDef, p: Vector2) -> bool:
	var g: Vector2 = FactoryVisual.to_grid(p) / FactoryVisual.CELL_M
	for dy: int in range(-1, 2):
		for dx: int in range(-1, 2):
			if fv.layout.index_at(fd, floori(g.x) + dx, floori(g.y) + dy) >= 0:
				return false
	return true


static func _clear_of_walls(world: GameWorld, p: Vector2) -> bool:
	# Wände des Werks direkt (Welt-x/z): der Zwischenspeicher von GameWorld.walls_near stammt evtl.
	# aus demselben Bild vor dem Aufbau des Werks.
	var walls: PackedFloat32Array = world.factory.walls()
	for i: int in WallBoxes.count(walls):
		if WallBoxes.push_one(walls, i, p, CLEAR_M) != Vector2.ZERO:
			return false
	return true


static func _first(fv: FactoryView, pred: Callable) -> int:
	for k: int in fv.layout.entities.size():
		if fv.shown[k] != 0 and pred.call(k):
			return k
	return -1


static func _center(fv: FactoryView, i: int) -> Vector2:
	var e: FactoryLayout.Entity = fv.layout.entities[i]
	return FactoryVisual.pose(GameManager.defs.factory.part(e.type), e).at


## Kamera bei [param from] (Welt-x/z) in [param height] m Augenhöhe, Blick auf [param target]
## ([param lift] m über Grund).
static func _view(
	world: GameWorld, from: Vector2, target: Vector2, height: float, lift: float
) -> void:
	world.rig.set_flying(height > ViewEnvelope.EYE_HEIGHT + 0.01)
	world.teleport(from.x, from.y, 0.0)
	world.rig.set_height(height)
	world.renderer.flush()
	world.sync(true)
	var cam: Vector3 = world.rig.camera().global_position
	var t: Vector3 = world.origin.to_local(target.x, 0.0, target.y)
	t.y = world.renderer.ground_y(t) + lift
	var d: Vector3 = t - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
