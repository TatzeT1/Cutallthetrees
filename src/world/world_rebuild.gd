class_name WorldRebuild
extends RefCounted
## Baut den Wald der Welt-Szene nach einem Welt-Reset ([WorldReset], Paket B12) neu auf: Lauf-
## Offset der Konzession, Hand-Fällungen, Rodungsstand, alle Chunks. Die übrigen Ansichten
## (Crews, Polter, Annahmen, Fahrzeuge) lesen den Kern beim nächsten [method GameWorld.sync] neu.
## Zusätzlich [method debug_action] (ausgelagert aus [GameWorld], Zeilenlimit).


## Wald von [param w] aus dem Zustand der Partie neu aufbauen. Ist die Welt geparkt (Spieler in
## der Basis), laden die Chunks erst beim Entparken ([method GameWorld.unpark]).
static func forest(w: GameWorld) -> void:
	var st: GameState = GameManager.session.state
	var r: ForestRenderer = w.renderer
	r.conc.apply_run(st.run().run_base_felled)
	r.hand = st.hand
	r.streamer.hand = st.hand
	r.set_felled_trees(st.pattern_view(r.conc))
	r.streamer.clear_all()
	r.streamer.take_felled()
	if not w.parked:
		r.flush()


## Debug-Aktion aus dem Debug-Menü ([method GameWorld.debug_action]).
static func debug_action(w: GameWorld, action: String) -> void:
	match action:
		"teleport_base":
			w.rig.set_flying(false)
			w.teleport(0.0, 0.0, GameWorld.BASE_YAW)
		"teleport_front":
			var f: PackedFloat64Array = w.front_position()
			w.rig.set_flying(false)
			w.teleport(f[0], f[1], f[2])
		"teleport_far":
			var g: PackedFloat64Array = w.far_position()
			w.teleport(g[0], g[1], g[2])
		"free_flight":
			if w.rig.in_vehicle():
				w.fleet.exit_vehicle()
			w.rig.set_flying(not w.rig.is_flying())
		"give_vehicles":
			GameManager.submit(GameCommand.debug("give_vehicles"))
	w.sync(true)
