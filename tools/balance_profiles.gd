class_name BalanceProfiles
extends RefCounted
## Spieler-Profile des Balancing-Simulators (Plan 2.3, `docs/BALANCING.md`), ausgelagert aus
## `tools/balance_runner.gd` (Dateigrenze, M5.7 Teil 3). Werte unverändert.


## Vordefiniertes Profil [param name] (aktiv, idle, ungeschickt, werkmuffel).
static func make(name: String) -> BalanceRunner.Profile:
	var p: BalanceRunner.Profile = BalanceRunner.Profile.new()
	p.name = name
	match name:
		"aktiv":
			# Klickt anfangs 5/s, ab 20 min nur noch 2/s; ist ständig da, reagiert binnen 5 s
			# auf Ereignisse und kauft gierig nach Nutzen/Kosten.
			p.clicks_early = 5.0
			p.clicks_late = 2.0
			p.click_duty_early = 0.85
			p.click_duty_late = 1.0
			p.early_s = 20.0 * 60.0
			p.max_step_s = 5.0
			p.inspector_click_prob = 1.0
			# Im Finale: hält die Wärmelast knapp unter der Notabschaltung (oberstes Band).
			p.finale_target_heat = 0.98
			p.rng_seed = 11
		"idle":
			# Online-Idle: Das Spiel läuft, der Spieler schaut alle 10–15 min vorbei, kauft
			# gierig und bezahlt Widerstände; ignoriert den Umweltprüfer. Klickt nur zu Beginn
			# (M5.6b, Startkapital 0): Bis zum ersten Tagelöhner fällt er mit 4 Schlägen/s von
			# Hand und kauft dabei Werkzeuge, danach nie wieder.
			p.hand_clicks = 4.0
			p.click_duty_early = 0.85
			p.check_min_s = 600.0
			p.check_max_s = 900.0
			p.rng_seed = 23
		"ungeschickt":
			# Klickt anfangs 2/s, später 0,5/s; schaut alle 20–40 s vorbei und kauft dann bis zu
			# 3 Dinge: meist gierig, aber 30 % der Upgrades beachtet es nie; 40 % der Käufe sind
			# Spontankäufe (zufällig oder das teuerste Bezahlbare). Jeden zweiten Umweltprüfer
			# übersieht es.
			p.clicks_early = 2.0
			p.clicks_late = 0.5
			p.click_duty_early = 0.7
			p.click_duty_late = 1.0
			p.early_s = 15.0 * 60.0
			p.check_min_s = 20.0
			p.check_max_s = 40.0
			p.greedy = false
			p.inspector_click_prob = 0.5
			p.ignore_upgrade_prob = 0.3
			p.impulse_prob = 0.4
			p.expensive_prob = 0.5
			p.max_buys_per_check = 3
			# Im Finale: klickt bei jedem Besuch 12–22-mal auf einmal und überhitzt dabei
			# manchmal (Notabschaltung).
			p.finale_burst_min = 12
			p.finale_burst_max = 22
			p.rng_seed = 37
			# Werk: baut mit 15 min Verzug und lässt 30 % der Vollausbauten aus.
			p.build_delay_s = 15.0 * 60.0
			p.skip_full_prob = 0.3
		"werkmuffel":
			# Wie „aktiv“, baut aber nie ein Werk (M5.7, Assert F6: kein Spielende vor 40 h).
			# Gröbere Schritte (Besuch höchstens jede Minute), Abbruch nach 40 h + 1 min.
			p.clicks_early = 5.0
			p.clicks_late = 2.0
			p.click_duty_early = 0.85
			p.click_duty_late = 1.0
			p.early_s = 20.0 * 60.0
			p.max_step_s = 60.0
			p.inspector_click_prob = 1.0
			p.finale_target_heat = 0.98
			p.builds = false
			p.max_time_s = 40.0 * 3600.0 + 60.0
			p.rng_seed = 11
		_:
			push_error("BalanceRunner: unbekanntes Profil %s" % name)
	return p
