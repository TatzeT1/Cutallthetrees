class_name TubeSink
extends IntakeSink
## Abnehmer der Abholer-Lieferung mit Röhre (Paket B3, `docs/PLAN_BASIS.md` 3.5): löst im Live-
## Spiel [FactoryWorks] als [IntakeSink] ab. Die Welt-Annahmestellen ([WorldIntakes]) nehmen die
## Stämme als Lose in die Röhre; der Rest wird als Rohverkauf bezahlt ([method raw_factor]).

var _defs: Defs
var _state: GameState


func _init(defs: Defs, state: GameState) -> void:
	_defs = defs
	_state = state


func active() -> bool:
	return WorldIntakes.active(_defs, _state)


func offer(stems: float, value: float) -> float:
	return WorldIntakes.offer(_defs, _state, stems, value)


func offer_to(id: int, stems: float, value: float) -> float:
	return WorldIntakes.offer_to(_defs, _state, id, stems, value)


func intake_ids() -> PackedInt32Array:
	return WorldIntakes.ids(_state)


func raw_factor() -> float:
	return _defs.tube.raw_factor
