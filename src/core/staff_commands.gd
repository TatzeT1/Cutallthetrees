class_name StaffCommands
extends RefCounted
## Befehle des Personals (M6 Teil 3, R2): `staff_hire` (Rolle des Werks anheuern), `staff_assign`
## (Köpfe einer Art einer Aufgabe und einem Ziel zuweisen) und `staff_unassign` (Einsatz beenden).
## Jede Ablehnung nennt einen Grund aus [StaffRoster]. Reine Logik, Muster wie [LogCommands].


## Führt den Befehl [param type] für den Spieler [param player_id] aus; "" bei Erfolg, sonst der
## Grund. [param data] bekommt bei `staff_assign` die `id`, bei `staff_hire` Zahl und Preis.
static func run(
	defs: Defs, state: GameState, type: String, cmd: Dictionary, player_id: String, data: Dictionary
) -> String:
	if not defs.staff.enabled:
		return StaffRoster.OFF
	match type:
		GameCommand.STAFF_HIRE:
			return _hire(defs, state, cmd, data)
		GameCommand.STAFF_ASSIGN:
			return _assign(defs, state, cmd, player_id, data)
	var id: int = GameCommand.arg_int(cmd, "id", -1)
	data["id"] = id
	return "" if state.progress.roster.remove(id) else StaffRoster.UNKNOWN


static func _hire(defs: Defs, state: GameState, cmd: Dictionary, data: Dictionary) -> String:
	var role: DefsStaff.RoleDef = defs.staff.role(GameCommand.arg_str(cmd, "kind"))
	if role == null:
		return StaffRoster.BAD_KIND
	var roster: StaffRoster = state.progress.roster
	var have: int = roster.hired_count(role.id)
	var n: int = clampi(GameCommand.arg_int(cmd, "n", 1), 1, role.max_count)
	if not StaffPool.role_unlocked(state, role):
		return StaffRoster.LOCKED
	if have + n > role.max_count:
		return StaffRoster.MAXED
	var price: float = StaffPool.role_price(state, role, n)
	if not (price <= state.capital):
		return StaffRoster.FUNDS
	state.capital -= price
	roster.hired[role.id] = have + n
	data["n"] = n
	data["price"] = price
	return ""


static func _assign(
	defs: Defs, state: GameState, cmd: Dictionary, player_id: String, data: Dictionary
) -> String:
	var roster: StaffRoster = state.progress.roster
	var kind: String = GameCommand.arg_str(cmd, "kind")
	if StaffPool.source_of(defs, kind) == "":
		return StaffRoster.BAD_KIND
	var task: DefsStaff.TaskDef = StaffPool.task_of(defs, kind)
	if task == null or task.id != GameCommand.arg_str(cmd, "task"):
		return StaffRoster.BAD_TASK
	var n: int = GameCommand.arg_int(cmd, "n", 1)
	if n < 1 or n > StaffPool.free_heads(defs, state, kind):
		return StaffRoster.NO_HEADS
	if roster.count() >= defs.staff.max_assignments:
		return StaffRoster.FULL
	var a: StaffRoster.Assignment = StaffRoster.Assignment.new()
	a.kind = kind
	a.n = n
	a.task = task.id
	a.owner = player_id.left(32)
	var why: String = _target(defs, state, task, cmd, a)
	if why != "":
		return why
	data["id"] = roster.add(a)
	return ""


## Prüft und setzt das Ziel des Einsatzes [param a] nach der Ziel-Art der Aufgabe.
static func _target(
	defs: Defs,
	state: GameState,
	task: DefsStaff.TaskDef,
	cmd: Dictionary,
	a: StaffRoster.Assignment
) -> String:
	match task.target:
		DefsStaff.TARGET_ZONE:
			var x0: int = GameCommand.arg_int(cmd, "cx0")
			var z0: int = GameCommand.arg_int(cmd, "cz0")
			var x1: int = GameCommand.arg_int(cmd, "cx1")
			var z1: int = GameCommand.arg_int(cmd, "cz1")
			a.cx0 = mini(x0, x1)
			a.cx1 = maxi(x0, x1)
			a.cz0 = mini(z0, z1)
			a.cz1 = maxi(z0, z1)
			var side: int = defs.staff.max_side_cells
			var cells: Array[int] = [a.cx0, a.cz0, a.cx1, a.cz1]
			for c: int in cells:
				if absi(c) > StaffRoster.MAX_CELL:
					return StaffRoster.BAD_ZONE
			if a.cx1 - a.cx0 + 1 > side or a.cz1 - a.cz0 + 1 > side:
				return StaffRoster.BAD_ZONE
		DefsStaff.TARGET_INTAKE, DefsStaff.TARGET_STATION:
			a.target = str(GameCommand.arg_int(cmd, "target", -1))
			if not StaffEffects.target_ok(state, task, a):
				return StaffRoster.BAD_TARGET
	return ""
