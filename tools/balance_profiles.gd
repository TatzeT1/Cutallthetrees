class_name BalanceProfiles
extends RefCounted
## Spieler-Profile des Balancing-Simulators (M5.8, `docs/FORTSCHRITT.md` 12.2, `docs/BALANCING.md`
## 2d). Leitprofil ist „normal“ (≈ 20 h); die Varianten „normal_ohne_gym“ und
## „normal_ohne_boosts“ prüfen G13 und G11.

const HOUR: float = 3600.0
const MIN: float = 60.0
const NAMES: PackedStringArray = [
	"normal",
	"normal_ohne_gym",
	"normal_ohne_boosts",
	"aktiv",
	"idle",
	"ungeschickt",
	"werkmuffel",
	"nur_charakter",
	"nur_automatik",
]


## Vordefiniertes Profil [param name].
static func make(name: String) -> BalanceRunner.Profile:
	var p: BalanceRunner.Profile = BalanceRunner.Profile.new()
	p.name = name
	match name:
		"normal", "normal_ohne_gym", "normal_ohne_boosts", "werkmuffel":
			_normal(p)
			if name == "normal_ohne_gym":
				p.gym_every_early_s = 0.0
				p.gym_every_late_s = 0.0
			elif name == "normal_ohne_boosts":
				p.beer = false
			elif name == "werkmuffel":
				# Wie „normal“, baut aber nie ein Werk (W2: deutlich länger als 3 × normal).
				p.builds = false
				p.ladder = false
				p.max_step_s = 600.0
				p.check_min_s = 600.0
				p.check_max_s = 600.0
				p.max_time_s = 90.0 * HOUR + MIN
		"aktiv":
			# Optimal: 5 Klicks/s in der ersten Stunde, danach 2/s; ständig da, gierig; Gym
			# 90 s alle 10 min (erste 2 h), danach 60 s alle 20 min; Bier und Zigarette.
			p.clicks_early = 5.0
			p.clicks_late = 2.0
			p.max_step_s = 60.0
			p.inspector_click_prob = 1.0
			p.finale_target_heat = 0.98
			p.gym_every_early_s = 10.0 * MIN
			p.gym_len_early_s = 90.0
			p.gym_every_late_s = 20.0 * MIN
			p.gym_len_late_s = 60.0
			p.beer = true
			p.smokes = true
			p.max_time_s = 20.0 * HOUR
			p.rng_seed = 11
			p.perfect_p = 0.85
			p.walk_factor = 0.7
			p.warp_s = 4.0
		"idle":
			# Fällt bis zum ersten Tagelöhner von Hand (4/s), danach Besuche alle 1–2 h, bei denen
			# es 10 min mitspielt.
			p.clicks_early = 4.0
			p.clicks_late = 4.0
			p.hand_until_p1 = true
			p.visit_play_s = 10.0 * MIN
			# Wer kaum selbst hackt, investiert nicht in Hand-Fertigkeiten (sonst fließt das Kapital
			# jedes Besuchs in Weiterbildung statt in Crews).
			p.buys_character = false
			p.check_min_s = 60.0 * MIN
			p.check_max_s = 120.0 * MIN
			p.max_time_s = 60.0 * HOUR
			p.rng_seed = 23
		"ungeschickt":
			# 2/s → 0,5/s, Besuche alle 5–15 min, Spontankäufe; trinkt 4 Bier auf einmal.
			p.clicks_early = 2.0
			p.clicks_late = 0.5
			p.click_duty = 0.7
			p.check_min_s = 5.0 * MIN
			p.check_max_s = 15.0 * MIN
			p.greedy = false
			p.inspector_click_prob = 0.5
			p.ignore_upgrade_prob = 0.3
			p.impulse_prob = 0.4
			p.expensive_prob = 0.5
			p.max_buys_per_check = 3
			p.finale_burst_min = 12
			p.finale_burst_max = 22
			p.build_delay_s = 30.0 * MIN
			p.skip_full_prob = 0.3
			p.gym_every_early_s = 30.0 * MIN
			p.gym_len_early_s = 60.0
			p.gym_every_late_s = 60.0 * MIN
			p.gym_len_late_s = 60.0
			p.beer = true
			p.beer_binge = 4
			p.smokes = true
			p.beer_share = 0.05
			p.max_time_s = 60.0 * HOUR
			p.rng_seed = 37
			p.perfect_p = 0.2
			p.walk_factor = 1.4
			p.warp_s = 8.0
		"nur_charakter":
			# Kauft nie Belegschaft oder Effizienz (Forst-Personal schon: ohne Plantage endet der Urwald
			# vor dem Ziel, FORTSCHRITT 7.5); Gym 3 min alle 12 min.
			p.clicks_early = 5.0
			p.clicks_late = 4.0
			p.max_step_s = 60.0
			p.buys_crews = false
			p.inspector_click_prob = 1.0
			p.gym_every_early_s = 12.0 * MIN
			p.gym_len_early_s = 180.0
			p.gym_early_until_s = 100.0 * HOUR
			p.beer = true
			p.smokes = true
			p.max_time_s = 70.0 * HOUR
			p.rng_seed = 41
		"nur_automatik":
			# Klickt nur bis zum ersten Tagelöhner, kein Gym, keine Boosts, keine Fertigkeiten.
			p.clicks_early = 4.0
			p.clicks_late = 4.0
			p.hand_until_p1 = true
			p.max_step_s = 60.0
			p.buys_character = false
			p.inspector_click_prob = 1.0
			p.finale_target_heat = 0.98
			p.max_time_s = 60.0 * HOUR
			p.rng_seed = 43
		_:
			push_error("BalanceRunner: unbekanntes Profil %s" % name)
	return p


## Leitprofil „normal“: 4 Klicks/s in der ersten Stunde, danach 1,5/s; kauft bei Besuchen alle
## 5–20 min (binnen 20 min nach Erschwinglichkeit); Gym 90 s alle 15 min (erste 2 h), danach
## 60 s alle 30 min; Bier, wenn die Wirkung abgelaufen ist und es ≤ 1 % des Kapitals kostet;
## spielt 2-h-Sitzungen mit je 1 h Pause (offline, die Offline-Regel zählt sie zu 50 %).
static func _normal(p: BalanceRunner.Profile) -> void:
	p.clicks_early = 4.0
	p.clicks_late = 1.5
	p.check_min_s = 5.0 * MIN
	p.check_max_s = 20.0 * MIN
	p.max_step_s = 60.0
	p.inspector_click_prob = 0.5
	p.finale_target_heat = 0.95
	p.gym_every_early_s = 15.0 * MIN
	p.gym_len_early_s = 90.0
	p.gym_every_late_s = 30.0 * MIN
	p.gym_len_late_s = 60.0
	p.beer = true
	p.session_s = 2.0 * HOUR
	p.pause_s = 1.0 * HOUR
	# Ein Werk der neuen Linie plant der Normalspieler in Ruhe: erst eine halbe Stunde nach der
	# Veredelung steht der Ausbau (der Aktive baut sofort).
	p.build_delay_s = 30.0 * MIN
	p.max_time_s = 45.0 * HOUR
	p.rng_seed = 7
