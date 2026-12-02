class_name ScreenshotEndless
extends RefCounted
## Screenshot-Zustände für Endlos-Modus und Endstatistik (ausgelagert aus `tools/screenshot.gd`,
## Dateigrenze). `--endless=<art>`: `hud` (Endlos läuft, HUD mit Zähler über dem Ziel und Titel),
## `panel` (Endlos-Bilanz offen, Upgrade kaufbar), `panel_poor` (Bilanz offen, Kapital knapp,
## früher Stand). Der Stand entsteht aus dem aktuellen Spiel: Ziel erreicht, „Weiterwirtschaften“.


## Stellt den Endlos-Stand her (vor dem Schnappschuss); [param mode] leer = nichts tun.
static func prepare(session: GameSession, mode: String) -> void:
	if mode == "":
		return
	var defs: Defs = session.defs
	var st: GameState = session.state
	var poor: bool = mode == "panel_poor"
	st.felled = defs.target_trees
	if not Endless.continue_play(defs, st):
		push_error("SCREENSHOT: Endlos lässt sich nicht starten")
		return
	st.play_time_s += 5400.0
	st.felled = defs.target_trees * (1.1 if poor else 2.35)
	st.progress.endless_level = 1 if poor else 3
	st.progress.peak_rate = 2.0e7 if poor else 4.2e8
	st.progress.plantation.harvested = 12000 if poor else 1250000
	st.capital = 2.0e14 if poor else 9.0e15
	Endless.collect_new(defs, st)
	print("SCREENSHOT: Endlos %s, %d Erfolge" % [mode, st.landmark_times.size()])


## Öffnet bei `panel*` die Endlos-Bilanz in [param inst] (Hauptszene).
static func setup(inst: Node, mode: String) -> void:
	if not mode.begins_with("panel"):
		return
	var panel: EndlessPanel = inst.find_child("EndlessPanel", true, false) as EndlessPanel
	if panel == null:
		push_error("SCREENSHOT: Endlos-Bilanz fehlt")
		return
	panel.set_open(true)


## Spielt die Partie mit der echten Simulation zu Ende: der gierige Bot kauft weiter (die
## Plantage braucht ihre Upgrades), klickt im Finale auf eine hohe Zugspannung (wie das Profil
## „aktiv“) und trägt Erfolge ein.
static func play_to_end(session: GameSession) -> void:
	var st: GameState = session.state
	var bot: PlaythroughBot = PlaythroughBot.new(session)
	bot.strategy = PlaythroughBot.Strategy.GREEDY
	bot.step_s = 5.0
	bot.finale_target_heat = 0.98
	bot.max_time_s = INF
	var guard: int = 0
	while not session.is_finished() and guard < 200_000:
		guard += 1
		bot.step()
		Achievements.collect_new(GameManager.defs, st)
	print(
		(
			"SCREENSHOT: zu Ende gespielt nach %.0f s Spielzeit (%d Schritte, %d Erfolge)"
			% [st.play_time_s, guard, st.landmark_times.size()]
		)
	)
