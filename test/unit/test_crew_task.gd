extends GutTest
## Ablauf einer Figur am Baum (Paket K3): Ein schon fälliger Baum (aus der Warteliste) fällt nach
## den Mindestzyklen, ohne zu warten; ein noch nicht fälliger wird bearbeitet, bis er fällig ist.


func _arrive(task: CrewTask, due: bool) -> void:
	task.assign(1, Vector2(5.0, 0.0))
	task.set_route(Vector2(5.0, 3.0), PackedVector2Array())
	var t: float = 0.0
	while task.state != CrewTask.State.WORK and t < 60.0:
		task.step(0.1, due, false, false, PackedVector3Array())
		t += 0.1


func test_due_tree_falls_after_min_cycles() -> void:
	var task: CrewTask = CrewTask.new(CrewTask.params_for(CrewPlan.Kind.LABORER), Vector2(5.0, 3.0))
	_arrive(task, true)
	assert_eq(task.state, CrewTask.State.WORK, "am Baum angekommen")
	var t: float = 0.0
	while not task.fell_now and t < 60.0:
		task.step(0.05, true, false, false, PackedVector3Array())
		t += 0.05
	var cycles_s: float = task.params.cycle_s * float(task.params.min_cycles)
	assert_true(task.fell_now, "fälliger Baum fällt")
	assert_lt(t, cycles_s + task.params.cycle_s * 1.5, "ohne zusätzliches Warten")


func test_not_yet_due_tree_keeps_being_worked() -> void:
	var task: CrewTask = CrewTask.new(CrewTask.params_for(CrewPlan.Kind.LABORER), Vector2(5.0, 3.0))
	_arrive(task, false)
	var fell: bool = false
	for i: int in 200:
		task.step(0.05, false, false, false, PackedVector3Array())
		fell = fell or task.fell_now
	assert_false(fell, "nicht fällig: kein Fall")
	assert_eq(task.state, CrewTask.State.WORK, "sie arbeitet weiter")
