class_name CrewAnimals
extends RefCounted
## Tiere der Stufen P1–P4 an der Rodungsfront (Termiten-Trupp, Specht, Eichhörnchen, Biber):
## Lage und Animation für die [CrewView]. Die Modelle (`assets/models/animals/`) blicken nach −Z
## und haben die Actions `idle`/`walk`/`work`; bei „work“ steht der Stamm vor dem Ursprung
## (Manifest `work_target`), der Specht wird dabei am Stamm hochgesetzt. Die Abläufe rechnet
## [CrewTask] wie bei den Menschen (hinlaufen, nagen, Baum fällt, nächster Baum).

## Höhe (m) über dem Boden, in die der Specht am Stamm klettert (je Arbeitszyklus ein Stück).
const WOODPECKER_CLIMB_M: float = 0.9
const WOODPECKER_STEP_M: float = 0.28
## Höhe (m) der Fernfiguren-Klötzchen der Tiere (für die Mindestgröße).
const FAR_TALL: float = 0.5
## Kerbenhöhe je Tier als Faktor auf [constant CrewView.NOTCH_HEIGHT]: dort, wo das Maul trifft.
const NOTCH_K: Dictionary[CrewPlan.Kind, float] = {
	CrewPlan.Kind.TERMITE: 0.2,
	CrewPlan.Kind.WOODPECKER: 2.0,
	CrewPlan.Kind.SQUIRREL: 0.6,
	CrewPlan.Kind.BEAVER: 0.6,
}
## Wie schnell (m/s) der Specht auf und ab springt.
const LIFT_SPEED: float = 2.2
## Farben der Fernfiguren je Art (sRGB).
const FAR_COLORS: Dictionary[CrewPlan.Kind, Color] = {
	CrewPlan.Kind.TERMITE: Color(0.93, 0.85, 0.66),
	CrewPlan.Kind.WOODPECKER: Color(0.2, 0.2, 0.22),
	CrewPlan.Kind.SQUIRREL: Color(0.72, 0.4, 0.18),
	CrewPlan.Kind.BEAVER: Color(0.42, 0.28, 0.17),
}


## Neues Tier der Art [param kind] (Szene, versteckt); null, wenn das Modell fehlt.
static func create(kind: CrewPlan.Kind) -> Node3D:
	var n: Node3D = CrewFigures.animal(kind)
	if n != null:
		n.set_meta("lift", 0.0)
	return n


## Aktuelle Anhebung (m) des Tiers: nur der Specht klettert beim Hacken den Stamm hinauf (je
## Zyklus ein Stück), sonst steht es am Boden.
static func target_lift(m: CrewView.Member) -> float:
	if m.unit.kind != CrewPlan.Kind.WOODPECKER:
		return 0.0
	if m.task.state != CrewTask.State.WORK:
		return 0.0
	return minf(WOODPECKER_STEP_M * float(m.task.cycles + 1), WOODPECKER_CLIMB_M)


## Lage eines Tiers: Fußpunkt auf dem Gelände (Specht angehoben), Kurs zum Baum (Nase −Z).
static func place(v: CrewView, m: CrewView.Member, dt: float) -> void:
	var p: Vector2 = m.task.pos
	var lift: float = m.node.get_meta("lift", 0.0) as float
	lift = move_toward(lift, target_lift(m), LIFT_SPEED * maxf(dt, 0.0))
	m.node.set_meta("lift", lift)
	var y: float = CrewPose.figure_y(v._ground_fn(), p) + lift
	m.node.position = v._local(p.x, y, p.y)
	m.node.rotation = Vector3(0.0, m.task.heading, 0.0)


## Action je Ablauf-Animation setzen und vorspulen. Bei der Arbeit trifft der Biss im Takt der
## Logik ([method CrewFigures.seek_phase]).
static func animate(m: CrewView.Member, dt: float) -> void:
	var anim: CrewTask.Anim = m.task.anim()
	var pace: float = CrewPlan.ANIMAL_PACE if anim == CrewTask.Anim.WALK else 1.0
	CrewFigures.play(m.node, CrewFigures.ANIMAL_ANIMS[anim], pace)
	if anim == CrewTask.Anim.WORK:
		CrewFigures.seek_phase(m.node, m.task.cycle_phase())
	else:
		CrewFigures.advance(m.node, dt)
