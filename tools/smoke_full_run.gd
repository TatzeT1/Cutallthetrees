class_name SmokeFullRun
extends RefCounted
## Fabrik-Umbau Paket C: Hilfe für den kompletten Durchlauf des Smoke-Tests ([SmokeTest]). Der
## gierige Bot ohne Gym und Handarbeit schafft die neue Leiter (Produzenten ÷ 10, 20 Plätze je
## Stufe) von P5 aus nicht mehr bis P10 (nach 60 h steht er bei P6): Der Test setzt auf dem
## Checkpoint P10 fort, danach läuft das Finale wie zuvor.

const TICK_SCALE: float = 1000.0


## Der Durchlauf setzt auf dem Checkpoint P10 fort: Das Finale beginnt neu (Ton `finale_start`,
## Zugspannung 0), alle Fahrzeuge werden geschenkt und über den Schritt-Aufruf des Bots bestiegen
## ([method SmokeTest._switch_vehicle]). true, wenn P10 gekauft ist.
static func reach_p10(bot: PlaythroughBot) -> bool:
	var s: GameSession = GameManager.session
	s.state.finale_start_s = -1.0
	s.state.pull_tension = 0.0
	s._finale_seen = false
	GameManager.submit(GameCommand.debug("give_vehicles"))
	bot.on_step.call()
	GameManager.dispatch_events(s.advance(0.1).events)
	return bot.play_until_bought("p10")


## Wartet 1,5 s Echtzeit im Zeitraffer ×[constant TICK_SCALE]: P1 bringt seit Umbau C nur
## 0,005 Bäume/s (vorher 0,05), für einen hörbaren Baumfall reicht sonst die Zeit nicht.
static func tick_wait(tree: SceneTree) -> void:
	GameManager.set_time_scale(TICK_SCALE)
	await tree.create_timer(1.5).timeout
	GameManager.set_time_scale(1.0)
