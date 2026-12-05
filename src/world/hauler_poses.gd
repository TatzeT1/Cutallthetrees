class_name HaulerPoses
extends RefCounted
## Stellt Einheiten der [HaulerView] auf eine bestimmte Phase (Screenshots und Tests); ausgelagert,
## damit `hauler_view.gd` unter dem Zeilenlimit bleibt. Nur Darstellung, kein Spielstand.


## Setzt die Einheit [param index] der Art [param kind] auf [param p_phase] bei Anteil
## [param frac] (0..1) ihres Wegs, beladen wie die Phase es verlangt. false ohne Weg oder Einheit.
static func pose(
	v: HaulerView, kind: String, index: int, p_phase: HaulerView.Phase, frac: float
) -> bool:
	for u: HaulerView.Unit in v.units:
		if u.kind != kind or u.index != index:
			continue
		u.started = true
		if not v._plan(u):
			return false
		var phase: HaulerView.Phase = p_phase
		u.phase = phase
		u.s = u.length * clampf(frac, 0.0, 1.0)
		var empty: bool = phase == HaulerView.Phase.TO_PILE or phase == HaulerView.Phase.LOAD
		u.carrying = 0 if empty else v._load_of(u)
		var bay_phase: bool = (
			phase in [HaulerView.Phase.APPROACH, HaulerView.Phase.UNLOAD, HaulerView.Phase.LEAVE]
		)
		if kind == "forwarder" and bay_phase:
			var bays: PackedVector2Array = v._bays(u.dest)
			v._release_bay(u)
			u.bay = index % maxi(bays.size(), 1)
			var owners: PackedInt32Array = v._bay_owner[u.dest]
			owners[u.bay] = u.index
			v._bay_owner[u.dest] = owners
			u.leg_from = v._lane_pos(u, u.length, phase != HaulerView.Phase.LEAVE)
			u.leg_to = bays[u.bay]
			var at_bay: bool = phase == HaulerView.Phase.UNLOAD
			u.leg_t = 1.0 if at_bay else clampf(frac, 0.0, 1.0)
			u.timer = HaulerView.FORWARDER_UNLOAD_S * 0.8
			if phase == HaulerView.Phase.LEAVE:
				u.carrying = 0
				var tmp: Vector2 = u.leg_from
				u.leg_from = u.leg_to
				u.leg_to = tmp
		v._show(u, true, 0.0)
		return true
	return false


## Lage (Welt-x/z) einer Einheit oder (INF, INF).
static func position_of(v: HaulerView, kind: String, index: int) -> Vector2:
	for u: HaulerView.Unit in v.units:
		if u.kind == kind and u.index == index and u.node != null:
			return Vector2(u.node.position.x, u.node.position.z)
	return Vector2(INF, INF)
