class_name HrCommands
extends RefCounted
## Befehl der HR-Tafel (`hr_assign`, R2): setzt, wie viele Köpfe einer Abholer-Art ein Ziel
## ([HrBoard]) haben. Reine Logik, Muster wie [StaffCommands]; Grund der Ablehnung aus [HrBoard].


## Führt `hr_assign` aus (`kind`, `target`, `n` = Köpfe am Ziel, 0 löscht); "" bei Erfolg, sonst der
## Grund. [param data] bekommt Art, Ziel und gesetzte Zahl.
static func run(state: GameState, cmd: Dictionary, data: Dictionary) -> String:
	var kind: String = GameCommand.arg_str(cmd, "kind")
	var target: String = GameCommand.arg_str(cmd, "target")
	if not HrBoard.KINDS.has(kind):
		return HrBoard.BAD_KIND
	var intakes: PackedInt32Array = (
		state.works.intake_ids() if state.works != null else PackedInt32Array()
	)
	if not HrBoard.target_valid(kind, target, intakes):
		return HrBoard.BAD_TARGET
	var board: HrBoard = state.progress.hr
	# Zuteilungen zu abgerissenen Annahmen entfallen, bevor gezählt wird (R1-04).
	board.prune(intakes)
	var owned: int = state.progress.piles.crews.get(kind, 0) as int
	var n: int = GameCommand.arg_int(cmd, "n", 0)
	var others: int = board.assigned_valid(kind, intakes) - board.count(kind, target)
	if n < 0 or others + n > owned:
		return HrBoard.NO_HEADS
	board.set_count(kind, target, n)
	data["kind"] = kind
	data["target"] = target
	data["n"] = n
	return ""
