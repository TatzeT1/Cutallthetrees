class_name BalanceRenewal
extends RefCounted
## Hand-Leiter und Konzessions-Erneuerung im Hauptlauf des Simulators (Paket B6,
## `docs/PLAN_BASIS.md` 1.1 und 1.3). Ausgelagert aus [BalanceRunner] (Zeilenlimit).


## Zieht die erste Produktlinie auf den Zeitpunkt vor, zu dem die Hand-Leiter die Sägestraße
## bezahlt hat (das Geld dafür hat der Bot verdient und ausgegeben, der Hauptlauf bleibt
## kapitalneutral). Eine Linie, die der Hauptlauf früher kauft, bleibt unberührt. Ohne Geld für
## das Werk bliebe die Linie leer (kein Einkommen, nie genug für den Bau): dann erst vorziehen,
## wenn der Bot den Bau bezahlen kann.
static func ladder_gate(r: BalanceRunner) -> void:
	var st: GameState = r.state
	if r.ladder == null or r.ladder.auto_s < 0.0 or st.refinement_level >= 1:
		return
	if st.play_time_s < r.ladder.auto_s:
		return
	if r.f3 != null and r.profile.builds and st.capital < r.f3.build_cost(1):
		return
	st.refinement_level = 1
	r._refined_at[1] = st.play_time_s
	r.result.refined_s.append(st.play_time_s)
	r.result.ladder_pull_s = st.play_time_s
	r._mods = r.eco.modifiers(st)


## Konzession erneuern: ab der Schwelle der Welt (`reset_min_share` plus Profil-Aufschlag)
## beginnt ein neuer Lauf: Front und Crews von vorn (Lauf-Offset = Statistik-Stand), Geld, Werk,
## Werkzeuge und Fertigkeiten bleiben. Danach „Besetzung wie zuletzt“ (der Reihe nach, solange das
## Geld reicht). Der Offset der Konzession wird neu gelesen ([method Economy.concession]). Ab
## der letzten Produzentenstufe (Finale) erneuert niemand mehr: das Ende kommt von allein.
static func renew_check(r: BalanceRunner) -> void:
	var st: GameState = r.state
	if not r.profile.renews or r.sim.is_finished(st):
		return
	if r.result.unlock_s(r.defs.producers.size() - 1) >= 0.0:
		return
	var w: DefsWorlds.WorldEntry = r.defs.get_world(st.active_world)
	r.conc = r.eco.concession(st)
	var share: float = r.conc.world_felled(st.felled) / maxf(r.conc.total_world(), 1.0)
	if share < w.reset_min_share + r.profile.reset_margin:
		return
	var old: Dictionary[String, int] = st.bought.duplicate()
	var wr: WorldRun = st.run()
	wr.run += 1
	wr.run_base_felled = st.felled
	wr.bought = {}
	wr.produced = {}
	wr.hand = HandFelled.new()
	wr.piles = LogPiles.new()
	wr.hr = HrBoard.new()
	wr.intakes = []
	r.result.renewals += 1
	r.result.renewal_s.append(st.play_time_s)
	r._mods = r.eco.modifiers(st)
	for pd: Defs.ProducerDef in r.defs.producers:
		for _i: int in old.get(pd.id, 0):
			if not r.eco.buy_producer(st, pd.id, 1):
				break
	r._mods = r.eco.modifiers(st)
