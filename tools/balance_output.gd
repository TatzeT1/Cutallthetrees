class_name BalanceOutput
extends RefCounted
## Ausgabe des Balancing-Simulators (Konsole, CSV), ausgelagert aus `tools/balance_sim.gd`
## (Dateigrenze, M5.7 Teil 3). Verhalten unverändert.


## Zusammenfassung eines Laufs auf der Konsole.
static func report(defs: Defs, r: BalanceRunner.Result, seconds: float) -> void:
	var tiers: PackedStringArray = []
	for u: BalanceRunner.Unlock in r.unlocks:
		tiers.append("%s %s" % [u.producer_id.to_upper(), hms(u.t_s) if u.t_s >= 0.0 else "-"])
	print(
		(
			"SIM %s: %s nach %s, %d Käufe, %d Klicks, %d Prüfer-Klicks, %d Widerstände bezahlt (%.1f s)"
			% [
				r.profile,
				"Ende" if r.finished else "ABBRUCH",
				hms(r.total_s),
				r.purchases,
				r.clicks,
				r.inspector_clicks,
				r.resistances_paid,
				seconds,
			]
		)
	)
	print("SIM %s: Stufen %s" % [r.profile, ", ".join(tiers)])
	var lines: PackedStringArray = []
	for i: int in r.refined_s.size():
		lines.append("L%d %s" % [i + 1, hms(r.refined_s[i])])
	print("SIM %s: Produktlinien %s" % [r.profile, ", ".join(lines)])
	var renewed: PackedStringArray = []
	for t: float in r.renewal_s:
		renewed.append(hms(t))
	print(
		(
			"SIM %s: Konzessionen %d (Erneuerungen %s)"
			% [r.profile, r.renewals + 1, ", ".join(renewed)]
		)
	)
	var p10_s: float = r.unlock_s(defs.producers.size() - 1)
	if p10_s >= 0.0 and r.finished:
		print(
			(
				"SIM %s: Kettenzug-Finale %s, %d Klicks zum Übertakten, %d Kettenrisse"
				% [r.profile, hms(r.total_s - p10_s), r.finale_clicks, r.finale_shutdowns]
			)
		)
	var total: float = maxf(r.hand_income + r.auto_income, 1.0)
	print(
		(
			(
				"SIM %s: Hand %.0f %% des Einkommens, Kipppunkt %s, Duty %.2f, "
				+ "Stufen K/A/T %s, Gym %s, Boosts %s, Fertigkeiten %s"
			)
			% [
				r.profile,
				r.hand_income / total * 100.0,
				hms(r.tipping_s()),
				r.duty_mean,
				str(r.levels_end),
				hms(r.gym_s),
				sci(r.consumable_spend),
				sci(r.skill_spend),
			]
		)
	)


## Zeilen der Kurven-CSV eines Laufs.
static func curves(r: BalanceRunner.Result) -> PackedStringArray:
	var lines: PackedStringArray = [
		",".join(BalanceRunner.CSV_HEADER + BalanceLogistics.CSV_COLUMNS)
	]
	for row: PackedFloat64Array in r.rows:
		var cells: PackedStringArray = []
		for v: float in row:
			cells.append(str(v))
		lines.append(",".join(cells))
	return lines


## Zeilen der Freischalt-CSV aller Läufe.
static func unlocks(defs: Defs, results: Array[BalanceRunner.Result]) -> PackedStringArray:
	var lines: PackedStringArray = [
		"profile,tier,producer,t_s,trees_per_s,income_per_s,price_per_tree,progress,capital,total_s"
	]
	for r: BalanceRunner.Result in results:
		for u: BalanceRunner.Unlock in r.unlocks:
			(
				lines
				. append(
					(
						"%s,%d,%s,%s,%s,%s,%s,%s,%s,%s"
						% [
							r.profile,
							u.tier + 1,
							defs.producers[u.tier].id,
							str(u.t_s),
							str(u.trees_per_s),
							str(u.income_per_s),
							str(u.price_per_tree),
							str(u.progress),
							str(u.capital),
							str(r.total_s),
						]
					)
				)
			)
	return lines


## Zeilen der Wahrzeichen-CSV aller Läufe.
static func landmarks(defs: Defs, results: Array[BalanceRunner.Result]) -> PackedStringArray:
	var lines: PackedStringArray = ["profile,landmark,trees,t_s"]
	for r: BalanceRunner.Result in results:
		for i: int in r.landmark_times.size():
			var lm: Defs.LandmarkDef = defs.landmarks[i]
			var t: String = str(r.landmark_times[i])
			lines.append("%s,%s,%s,%s" % [r.profile, lm.id, str(lm.trees), t])
	return lines


## Schreibt [param lines] nach [param path]; false (mit Meldung), wenn das nicht geht.
static func write_text(path: String, lines: PackedStringArray) -> bool:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("SIM FAIL konnte %s nicht schreiben" % path)
		return false
	f.store_string("\n".join(lines) + "\n")
	f.close()
	return true


## Dauer als h:mm:ss ("-" für negative Werte).
static func hms(seconds: float) -> String:
	if seconds < 0.0:
		return "-"
	var s: int = int(seconds)
	@warning_ignore("integer_division")
	return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]


## Zahl wissenschaftlich mit zwei Nachkommastellen.
static func sci(v: float) -> String:
	if not (v > 0.0 and is_finite(v)):
		return str(v)
	var e: int = int(floorf(log(v) / log(10.0) + 1e-9))
	return "%.2fe%d" % [v / pow(10.0, e), e]
