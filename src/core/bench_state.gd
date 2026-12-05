class_name BenchState
extends RefCounted
## Spielstand-Vorgaben für die Logistik-Benchmarks (M5.10 B5, `BenchmarkLogistics` in
## `src/world/`): Die Welt schreibt den Zustand nie selbst (Regel 2), also stehen die Änderungen
## hier. Nur für Messläufe auf einem neuen Spiel ohne Speichern.


## Spielzeit mindestens [param tick].
static func ensure_tick(st: GameState, tick: int) -> void:
	st.sim_tick = maxi(st.sim_tick, tick)


## Front bei P5: Rückstand, Abholer aller Arten, Hand-Polter im Gitter um [param at] (Welt-x/z)
## (ohne Personal).
static func front(st: GameState, h: DefsProgress.HaulersDef, at: Vector2) -> void:
	var piles: LogPiles = st.progress.piles
	piles.backlog_st = 2900.0
	piles.backlog_value = 900.0
	piles.crews = {"carrier": 60, "forwarder": 40, "truck": 30}
	for k: int in 40:
		var p: Vector2 = (
			at + Vector2(float(k % 8) * 9.0 - 36.0, float(floori(float(k) / 8.0)) * 12.0 - 24.0)
		)
		for j: int in 40:
			piles.add_hand_log(
				HandLogs.code(j % 3, false),
				HandLogs.to_cm(p.x),
				HandLogs.to_cm(p.y),
				LogPiles.ART_HAND,
				st.sim_tick,
				h
			)
