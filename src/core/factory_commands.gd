class_name FactoryCommands
extends RefCounted
## Werks-Befehle (M5.7 Holzwirtschaft Teil 1, `docs/HOLZWIRTSCHAFT.md` 9.2) für
## [method GameSession.apply]: setzen, abreißen, Bänder ziehen, Rezept/Schichtmodell einstellen,
## Musterwerk setzen. Liest die flachen Argumente des Befehls ([GameCommand]) und ruft [Factory].
## Reine Logik ohne Nodes; Ereignisse und Schichtmeldung macht die Partie.


## Wendet den Werks-Befehl [param cmd] vom Typ [param type] an. Nutzdaten (z. B. "removed")
## landen in [param data]. Gibt "" bei Erfolg zurück, sonst den Grund.
static func run(
	defs: Defs, state: GameState, type: String, cmd: Dictionary, data: Dictionary
) -> String:
	var lvl: int = GameCommand.arg_int(cmd, "lvl")
	match type:
		GameCommand.FACTORY_PLACE:
			var e: FactoryLayout.Entity = FactoryLayout.Entity.make(
				GameCommand.arg_str(cmd, "type"),
				GameCommand.arg_int(cmd, "x"),
				GameCommand.arg_int(cmd, "y"),
				GameCommand.arg_int(cmd, "rot"),
				GameCommand.arg_str(cmd, "recipe"),
				lvl
			)
			return Factory.place(defs, state, e)
		GameCommand.FACTORY_REMOVE:
			var n: int = Factory.remove_rect(
				defs,
				state,
				GameCommand.arg_int(cmd, "x0"),
				GameCommand.arg_int(cmd, "y0"),
				GameCommand.arg_int(cmd, "x1"),
				GameCommand.arg_int(cmd, "y1"),
				lvl
			)
			data["removed"] = n
			return FactoryLayout.OK if n > 0 else Factory.NOT_FOUND
		GameCommand.FACTORY_BELT:
			var belts: Array[FactoryLayout.Entity] = Factory.belt_entities(
				GameCommand.arg_int(cmd, "x0"),
				GameCommand.arg_int(cmd, "y0"),
				GameCommand.arg_int(cmd, "x1"),
				GameCommand.arg_int(cmd, "y1"),
				lvl,
				GameCommand.arg_int(cmd, "corner"),
				dir_arg(cmd, "in_dir"),
				dir_arg(cmd, "out_dir")
			)
			return Factory.place_cells(defs, state, belts) if not belts.is_empty() else "too_long"
		GameCommand.FACTORY_CONFIG:
			return Factory.configure(
				defs,
				state,
				GameCommand.arg_int(cmd, "x"),
				GameCommand.arg_int(cmd, "y"),
				lvl,
				GameCommand.arg_str(cmd, "recipe"),
				GameCommand.arg_int(cmd, "shift")
			)
		GameCommand.FACTORY_BLUEPRINT:
			var cells: Array[FactoryLayout.Entity] = Factory.transform(
				defs,
				Factory.blueprint_cells(defs, GameCommand.arg_str(cmd, "id")),
				GameCommand.arg_int(cmd, "x"),
				GameCommand.arg_int(cmd, "y"),
				GameCommand.arg_int(cmd, "rot")
			)
			return (
				Factory.place_cells(defs, state, cells)
				if not cells.is_empty()
				else Factory.NOT_FOUND
			)
	return Factory.DISABLED


## Richtung aus dem Argument [param key] (0 … 3 wie rot; sonst ZERO = Pfadrichtung).
static func dir_arg(cmd: Dictionary, key: String) -> Vector2i:
	var d: int = GameCommand.arg_int(cmd, key, -1)
	return FactoryLayout.rotate(Vector2i(0, 1), d) if d >= 0 and d <= 3 else Vector2i.ZERO
