class_name BuildPreviewGround
extends RefCounted
## Vorschau der Boden-Werkzeuge des Bau-Modus (M5.11 Teil 3): „Planieren“ (`@level`, Befehl
## `terrain_level`) und „Fläche räumen“ (`@clear`, Befehl `terrain_clear`) als Rechteck aus Feldern
## (ziehen wie die Fundament-Fläche, höchstens `build.level_max_cells` je Seite). Dieselbe Prüfung
## wie der Host ([FactoryPadCmds]). Reine Logik ohne Nodes.

const TOOL_LEVEL: String = "@level"
const TOOL_CLEAR: String = "@clear"
const KIND_LEVEL: String = "level"
const KIND_CLEAR: String = "clear"


static func is_ground_tool(type: String) -> bool:
	return type == TOOL_LEVEL or type == TOOL_CLEAR


## Vorschau von [param type] auf dem Rechteck [param a] … [param b] (Felder).
static func preview(
	s: GameSession, w: FactoryWorks, type: String, a: Vector2i, b: Vector2i
) -> BuildPreview.Result:
	var r: BuildPreview.Result = BuildPreview.Result.new()
	var fd: DefsFactory3.Factory3Def = s.defs.factory3
	r.type = type
	r.cell = Vector3i(b.x, b.y, 0)
	r.rect = Rect2i(
		Vector2i(mini(a.x, b.x), mini(a.y, b.y)), Vector2i(absi(b.x - a.x) + 1, absi(b.y - a.y) + 1)
	)
	var x1: int = r.rect.end.x - 1
	var z1: int = r.rect.end.y - 1
	var x0: int = r.rect.position.x
	var z0: int = r.rect.position.y
	if type == TOOL_CLEAR:
		r.kind = KIND_CLEAR
		r.reason = FactoryPadCmds.check_clear(s, w, x0, z0, x1, z1)
		r.price = FactoryPadCmds.clear_cost_of(fd, x0, z0, x1, z1)
		r.ok = r.reason == ""
		if r.ok:
			r.commands.append(GameCommand.terrain_clear(x0, z0, x1, z1))
		return r
	r.kind = KIND_LEVEL
	r.height_cm = FactoryPadCmds.target_cm(s, w, x0, z0, x1, z1)
	r.reason = FactoryPadCmds.check(s, w, x0, z0, x1, z1, r.height_cm)
	r.price = FactoryPadCmds.cost_of(fd, x0, z0, x1, z1)
	r.ok = r.reason == ""
	if r.ok:
		r.commands.append(GameCommand.terrain_level(x0, z0, x1, z1, r.height_cm))
	return r
