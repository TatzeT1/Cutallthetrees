class_name GymComboGame
extends GymGame
## Kombos (Boxsack): Eine Tastenfolge (A, D, W, S; Pfeiltasten gehen auch) steht da und muss
## der Reihe nach nachgedrückt werden. Schnell fertig = „Perfekt“ (`combo.perfect_frac` der
## Zeit), sonst „Treffer“; falsche Taste oder abgelaufene Zeit = Fehlschlag und von vorn. Die
## Folgen werden länger (`len_start` + 1 alle `len_step` Folgen, höchstens `len_max`). Ende nach
## `combo.reps` Folgen (geschafft oder verpasst) oder nach der Zeit.

## Aktuelle Folge (DIR_*), Stelle darin, Zeit seit ihrem Erscheinen und ihr Zeitlimit.
var seq: PackedInt32Array = []
var step: int = 0
var seq_t: float = 0.0
var seq_limit: float = 3.0
## Folgen, die bisher abgeschlossen oder verpasst wurden.
var sequences: int = 0


func _setup() -> void:
	duration = def.c_duration_s
	_next_seq()


func kind() -> String:
	return GymGameDef.GAME_COMBO


func uses_keys() -> bool:
	return true


func target() -> float:
	return float(def.c_reps)


## Länge der Folge Nummer [param n] (0-basiert).
func length_of(n: int) -> int:
	return mini(def.c_len_max, def.c_len_start + floori(float(n) / float(maxi(def.c_len_step, 1))))


func advance(dt: float) -> void:
	if done:
		return
	elapsed += dt
	seq_t += dt
	if seq_t >= seq_limit:
		_record(GymTraining.GRADE_MISS, Vector2.ZERO)
		_end_seq()
	if elapsed >= duration:
		_finish()


func press_dir(dir: int) -> int:
	if done:
		return -1
	if dir < 0 or dir >= DIR_COUNT:
		return -1
	if seq[step] != dir:
		_record(GymTraining.GRADE_MISS, Vector2.ZERO)
		step = 0
		return GymTraining.GRADE_MISS
	step += 1
	if step < seq.size():
		return PRESS_PARTIAL
	var quick: bool = seq_t <= seq_limit * def.c_perfect_frac
	var grade: int = GymTraining.GRADE_PERFECT if quick else GymTraining.GRADE_HIT
	_record(grade, Vector2.ZERO)
	_end_seq()
	return grade


func _end_seq() -> void:
	sequences += 1
	if sequences >= def.c_reps:
		_finish()
		return
	_next_seq()


func _next_seq() -> void:
	var n: int = length_of(sequences)
	seq = PackedInt32Array()
	var prev: int = -1
	for _i: int in n:
		var k: int = _rng.randi() % DIR_COUNT
		if k == prev:
			k = (k + 1 + _rng.randi() % (DIR_COUNT - 1)) % DIR_COUNT
		seq.append(k)
		prev = k
	step = 0
	seq_t = 0.0
	seq_limit = def.c_time_base_s + def.c_time_per_key_s * float(n)
