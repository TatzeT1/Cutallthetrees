class_name HaulerDests
extends RefCounted
## Ziele der sichtbaren Abholer ([HaulerView]) nach dem Spielstand: mit Röhre (Paket B11) die
## Welt-Annahmen ([WorldIntakes], Haupt-Annahme am Landepad und aufgestellte), sonst die
## Annahmen des Werks (Altbestand). Reine Logik ohne Nodes.

## Außenmaß der Welt-Annahme (m, Hüllquader des Modells `world_intake`).
const INTAKE_SIZE: Vector2 = Vector2(4.4, 4.4)

## Lage und Außenmaße der Ziele nach HR-Schlüssel ("intake:<id>"), IDs der Annahmen, Anteil der
## Standard-Lieferung, den die Annahmen annehmen (1 ohne Daten), und das Werk des Spielstands
## (nur im Altbestand; null mit Röhre).
var at: Dictionary[String, Vector2] = {}
var rect: Dictionary[String, Rect2] = {}
var ids: PackedInt32Array = PackedInt32Array()
var quota: float = 1.0
var works: FactoryWorks = null


## Sammelt die Ziele für [param state].
static func collect(defs: Defs, state: GameState) -> HaulerDests:
	var out: HaulerDests = HaulerDests.new()
	if WorldIntakes.active(defs, state):
		for id: int in WorldIntakes.ids(state):
			var c: Vector2 = WorldIntakes.position(defs, state, id)
			var key: String = HrBoard.intake_target(id)
			out.ids.append(id)
			out.at[key] = c
			out.rect[key] = Rect2(c - INTAKE_SIZE * 0.5, INTAKE_SIZE)
		return out
	out.works = state.works
	if out.works != null:
		out.quota = out.works.haul_quota()
		for id: int in out.works.intake_ids():
			var c: Vector2 = out.works.part_center(id)
			if c.x != INF:
				out.ids.append(id)
				out.at[HrBoard.intake_target(id)] = c
				out.rect[HrBoard.intake_target(id)] = out.works.part_rect(id)
	return out
