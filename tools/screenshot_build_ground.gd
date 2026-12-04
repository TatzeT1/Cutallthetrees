class_name ScreenshotBuildGround
extends RefCounted
## Screenshot-Zustände für Fundamente, Etagen, Planieren und Räumen (M5.11 Teil 3), verteilt von
## [ScreenshotBuild] (`--hand=bau:<art>`, in der Suite `bau_*`):
## - `fundamente`  Platten-Fläche mit Rampe, Treppe, Geländer, Sägewerk, Ghost der nächsten Platte,
## - `etagen`      zweite Etage über Stützen mit Etagentreppe, Geländer und Sägewerk,
## - `rampe`       Band steigt auf die Platte (Bandrampe), daneben Rampe und Treppe zum Begehen,
## - `stapel`      drei Platten übereinander (Ebenen 1 bis 3) mit Sägewerken oben, Rampe auf
##   der Platte, Ghost der vierten Platte (Paket W1),
## - `rampenturm`  Rampe an Rampe vom Boden bis zur Platte der Ebene 2 auf Stützen, Sägewerk oben,
##   Ghost einer weiter ansteigenden Rampe an der Plattenkante (Paket W1),
## - `fundament_maschine`  Sägewerk-Ghost rastet auf einer Platte ein (Ebene folgt dem Fundament),
## - `planieren_vorher` / `planieren_nachher`  Gelände am Hang, Ghost bzw. aufgeschüttete Fläche,
## - `raeumen_vorher` / `raeumen_nachher`      Stümpfe und Gras, Ghost bzw. geräumte Fläche.
## Der Spieler blickt nach Osten ([ScreenshotBuild]); Koordinaten im Werksraster.

const SPECS: PackedStringArray = [
	"fundamente",
	"fundament_maschine",
	"etagen",
	"rampe",
	"stapel",
	"rampenturm",
	"planieren_vorher",
	"planieren_nachher",
	"raeumen_vorher",
	"raeumen_nachher",
]
## Feld der Annahme im Betriebsgelände (wie [ScreenshotBuild]).
const CX: int = 60
const CZ: int = -38
## Gelände mit Stümpfen und Hang außerhalb des Betriebsgeländes (Welt-Meter, Probe).
const WILD_AT: Vector2 = Vector2(130.0, 36.0)
## Hang (Felder; kleinste Zelle) für das Planieren: gut 1 m Gefälle auf 8 m, außerhalb des Geländes.
const SLOPE_CELL: Vector2i = Vector2i(58, 14)


static func handles(spec: String) -> bool:
	return SPECS.has(spec)


## Kamera (Welt-Meter x, z der Füße; Blickrichtung rad, 0 = −z, −π/2 = Osten; Augenhöhe; Nicken).
static func view(spec: String) -> Dictionary:
	var cell: Vector2 = FactoryWorks.cell_world(CX, CZ)
	match spec:
		"fundamente":
			return _cam(cell.x - 4.0, cell.y + 2.5, -PI / 2.0 + 0.33, 4.0, -0.3)
		"etagen":
			return _cam(cell.x - 3.0, cell.y + 1.0, -PI / 2.0 + 0.38, 5.0, -0.3)
		"fundament_maschine":
			return _cam(cell.x - 3.0, cell.y + 3.0, -PI / 2.0 + 0.3, 4.0, -0.32)
		"stapel":
			return _cam(cell.x + 10.0, cell.y + 20.0, 0.0, 3.0, 0.2)
		"rampenturm":
			return _cam(cell.x + 18.0, cell.y + 30.0, 0.0, 4.0, 0.0)
		"rampe":
			return _cam(cell.x + 6.0, cell.y + 2.0, -0.32, 3.0, -0.2)
		"planieren_vorher", "planieren_nachher":
			var sl: Vector2 = FactoryWorks.cell_world(SLOPE_CELL.x, SLOPE_CELL.y)
			return _cam(sl.x + 4.0, sl.y + 8.0, 0.0, 2.6, -0.22)
		"raeumen_vorher", "raeumen_nachher":
			return _cam(WILD_AT.x + 2.0, WILD_AT.y + 8.0, 0.0, 3.2, -0.38)
	return _cam(cell.x - 10.0, cell.y, -PI / 2.0, 1.7, -0.2)


static func _cam(x: float, z: float, yaw: float, eye: float, pitch: float) -> Dictionary:
	return {"x": x, "z": z, "yaw": yaw, "eye": eye, "pitch": pitch}


static func prepare_state(st: GameState) -> void:
	st.upgrades["foundations"] = true
	st.upgrades["floors"] = true
	st.capital = 5.0e5


## Baut den Zustand; false bei einem Fehler.
static func setup(spec: String, build: BuildMode) -> bool:
	var s: GameSession = GameManager.session
	var tool: BuildTool = build.tool
	match spec:
		"fundamente":
			_slab(s, CX + 4, CZ, 3, 2, 1)
			_put(s, "ramp", CX + 2, CZ, 0, 3)
			_put(s, "stairs", CX + 2, CZ + 2, 0, 3)
			_put(s, "sawmill", CX + 5, CZ + 1, 1, 0, "saw")
			for x: int in [CX + 4, CX + 6, CX + 8]:
				_put(s, "railing", x, CZ + 3, 1, 0)
			for z: int in [CZ, CZ + 2]:
				_put(s, "railing", CX + 9, z, 1, 3)
			_pick(tool, "foundation")
			_aim(build, CX + 10, CZ)
		"fundament_maschine":
			_slab(s, CX + 4, CZ, 3, 2, 1)
			_pick(tool, "sawmill")
			tool.auto_level(1)
			_aim(build, CX + 7, CZ + 1)
		"etagen":
			_slab(s, CX + 4, CZ, 2, 3, 1)
			_put(s, "stairs_tall", CX + 4, CZ, 1, 0)
			_slab(s, CX + 4, CZ + 2, 2, 2, 2)
			_put(s, "railing", CX + 4, CZ + 5, 2, 0)
			_put(s, "railing", CX + 6, CZ + 5, 2, 0)
			_put(s, "railing", CX + 7, CZ + 2, 2, 3)
			_put(s, "railing", CX + 7, CZ + 4, 2, 3)
			_put(s, "sawmill", CX + 5, CZ + 4, 2, 0, "saw")
			_pick(tool, "railing")
			tool.rotate_part(1)
			tool.lvl = 2
			_aim(build, CX + 4, CZ + 4)
		"rampe":
			_slab(s, CX + 6, CZ + 8, 1, 1, 1)
			var belt: CommandResult = s.apply(
				GameCommand.f3_belt(CX + 1, CZ + 8, CX + 7, CZ + 8, 0, 1, 0, -1, -1, 1)
			)
			if not belt.ok:
				push_error("SCREENSHOT: Bandrampe: %s" % belt.reason)
				return false
			_slab(s, CX + 6, CZ + 2, 2, 1, 1)
			_put(s, "ramp", CX + 4, CZ + 2, 0, 3)
			_put(s, "stairs", CX + 4, CZ + 4, 0, 3)
			_pick(tool, "ramp")
			_aim(build, CX + 4, CZ + 6)
		"stapel":
			_slab(s, CX + 4, CZ, 3, 2, 1)
			_slab(s, CX + 4, CZ, 2, 2, 2)
			_slab(s, CX + 4, CZ, 1, 1, 3)
			_put(s, "sawmill", CX + 4, CZ, 3, 0, "saw")
			_put(s, "sawmill", CX + 6, CZ + 2, 2, 0, "saw")
			_put(s, "ramp", CX + 8, CZ, 1, 3)
			_pick(tool, "foundation")
			tool.lvl = 4
			_aim(build, CX + 4, CZ)
		"rampenturm":
			# Sechs Rampen steigen vom Boden auf 6 m (Ebene 2); oben zwei Platten und ein Sägewerk.
			for i: int in 6:
				var ls: Vector2i = FactoryStack.level_step(
					s.defs.factory3, i * FactoryStack.RISE_CM
				)
				_put(s, "ramp", CX + 2 + 2 * i, CZ, ls.x, 3, "", 1 + ls.y)
			_slab(s, CX + 14, CZ, 1, 2, 2)
			_put(s, "sawmill", CX + 14, CZ, 2, 0, "saw")
			_pick(tool, "ramp")
			tool.lvl = 2
			_aim(build, CX + 14, CZ + 4)
		"planieren_vorher", "planieren_nachher":
			if spec == "planieren_nachher":
				var w: FactoryWorks = FactoryWorks.ensure(s.defs, s.state)
				var a: Vector2i = SLOPE_CELL
				var b: Vector2i = SLOPE_CELL + Vector2i(3, 3)
				var top: int = FactoryPadCmds.target_cm(s, w, a.x, a.y, b.x, b.y)
				w.pads.add(a.x, a.y, b.x, b.y, top + 100)
				w.clearing.add(a.x, a.y, b.x, b.y)
				w.revision += 1
			build.set_active(false)
		"raeumen_vorher", "raeumen_nachher":
			var c: Vector2i = FactoryWorks.cell_at(WILD_AT.x, WILD_AT.y)
			if spec == "raeumen_nachher":
				_apply(s, GameCommand.terrain_clear(c.x - 5, c.y - 6, c.x + 10, c.y + 9))
			build.set_active(false)
		_:
			return false
	return true


## Platten-Fläche aus [param nx] × [param nz] Blöcken (4 m) ab Feld (cx, cz) auf Ebene [param lvl].
static func _slab(s: GameSession, cx: int, cz: int, nx: int, nz: int, lvl: int) -> void:
	for iz: int in nz:
		for ix: int in nx:
			_put(s, "foundation", cx + ix * 2, cz + iz * 2, lvl, 0)


static func _put(
	s: GameSession,
	type: String,
	cx: int,
	cz: int,
	lvl: int,
	rot: int,
	recipe: String = "",
	mk: int = 1
) -> void:
	var r: CommandResult = s.apply(GameCommand.f3_place(type, cx, cz, rot, recipe, mk, lvl))
	if not r.ok:
		push_error("SCREENSHOT: %s (%d, %d, E%d): %s" % [type, cx, cz, lvl, r.reason])


static func _apply(s: GameSession, cmd: Dictionary) -> void:
	var r: CommandResult = s.apply(cmd)
	if not r.ok:
		push_error("SCREENSHOT: Befehl abgelehnt: %s" % r.reason)


static func _pick(tool: BuildTool, type: String) -> void:
	tool.select_type(type)


static func _aim(build: BuildMode, cx: int, cz: int) -> void:
	build.forced_aim = Vector2i(cx, cz)
	build.tool.set_aim(cx, cz)
