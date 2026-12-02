class_name BenchState
extends RefCounted
## Spielstand-Vorgaben für die Logistik-Benchmarks (M5.10 B5, `BenchmarkLogistics` in
## `src/world/`): Die Welt schreibt den Zustand nie selbst (Regel 2), also stehen die Änderungen
## hier. Nur für Messläufe auf einem neuen Spiel ohne Speichern.


## Spielzeit mindestens [param tick] (Alter der Lose und Stümpfe braucht eine Vorgeschichte).
static func ensure_tick(st: GameState, tick: int) -> void:
	st.sim_tick = maxi(st.sim_tick, tick)


## Front bei P5: Rückstand, Abholer aller Arten, Hand-Polter im Gitter um [param at] (Welt-x/z)
## und ein paar Gärtner.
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
	st.progress.plantation.staff = {"gardener": 12}


## Volle Plantage: je Chunk in [param ring] ein Los mit allen Plätzen, so alt wie
## `growth_s[2]`, dazu das volle Personal. Gibt die Zahl der Lose zurück.
static func plantation(st: GameState, f: DefsProgress.ForestryDef, ring: Array[Vector2i]) -> int:
	var born: int = st.sim_tick - roundi(f.growth_s[2] * 10.0)
	var full: String = Plantation.bits_empty()
	for slot: int in Plantation.SLOTS:
		full = Plantation.bits_set(full, slot, true)
	var plant: Plantation = st.progress.plantation
	plant.lots.clear()
	var n: int = mini(ring.size(), f.max_lots)
	for k: int in n:
		plant.lots.append([ring[k].x, ring[k].y, born, "hand", full])
	plant.staff = {"gardener": 40, "crawler": 10, "harvest": 12}
	return n
