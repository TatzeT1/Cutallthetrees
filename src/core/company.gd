class_name Company
extends RefCounted
## Konzernstufe K0–K10 als satirischer Titel (M5.8 Teil B1, `docs/FORTSCHRITT.md` 1.2, 2, 5.3).
## Reine Logik ohne Nodes. Die Stufe folgt dem Lebensumsatz ([member GameState.total_earned])
## und sinkt nie ([member ProgressState.rank]); sie ist **nirgends ein Gate**: Kein Knoten, kein
## Shop-Artikel, kein Produzent und kein Ereignis prüft sie. Sie liefert Firmenschild,
## HUD-Plakette, Outfit, Ticker und den Preisindex der Verbrauchsgüter.


## Stufe, die der Lebensumsatz [param turnover] erreicht (0 ohne Stufen-Daten).
static func rank_for(defs: Defs, turnover: float) -> int:
	var r: int = 0
	var ranks: Array[DefsProgress.RankDef] = defs.progress.ranks
	for i: int in ranks.size():
		if turnover >= ranks[i].turnover:
			r = i
	return r


## Aktuelle Stufe (begrenzt auf die Daten).
static func rank(defs: Defs, state: GameState) -> int:
	return clampi(state.progress.rank, 0, maxi(defs.progress.ranks.size() - 1, 0))


## Hebt die Stufe nach dem Lebensumsatz an (sie sinkt nie). Gibt die neuen Stufen zurück
## (leer = keine Änderung), damit die Partie je Stufe den Ticker melden kann.
static func update(defs: Defs, state: GameState) -> PackedInt32Array:
	var out: PackedInt32Array = []
	var target: int = rank_for(defs, state.total_earned)
	while state.progress.rank < target:
		state.progress.rank += 1
		out.append(state.progress.rank)
	return out


## Preisindex der Verbrauchsgüter: consumable_price_index ^ Stufe (`docs/FORTSCHRITT.md` 5.3).
## Der Titel wirkt hier nur als Preis-Faktor, nicht als Gate.
static func price_index(defs: Defs, state: GameState) -> float:
	return pow(defs.progress.price_index, float(rank(defs, state)))


## Name-Key der Stufe [param r] ("" ohne Daten).
static func name_key(defs: Defs, r: int) -> String:
	var ranks: Array[DefsProgress.RankDef] = defs.progress.ranks
	return ranks[clampi(r, 0, ranks.size() - 1)].name_key if not ranks.is_empty() else ""


## Outfit der Spielfigur zur aktuellen Stufe ("" ohne Daten).
static func outfit(defs: Defs, state: GameState) -> String:
	var ranks: Array[DefsProgress.RankDef] = defs.progress.ranks
	return ranks[rank(defs, state)].outfit if not ranks.is_empty() else ""


## Ticker-Key beim Erreichen der Stufe [param r] ("" = keiner).
static func ticker_key(defs: Defs, r: int) -> String:
	var ranks: Array[DefsProgress.RankDef] = defs.progress.ranks
	return ranks[r].ticker_key if r >= 0 and r < ranks.size() else ""


## Stufe nach der Migration v6 → v7 (`docs/FORTSCHRITT.md` 10.2 Punkt 1): höchste aus Umsatz,
## höchstem gekauften Produzenten (P_k ≈ K_k) und Veredelungsstufe. Reine Darstellung.
static func migrated_rank(defs: Defs, state: GameState) -> int:
	var r: int = rank_for(defs, state.total_earned)
	for i: int in defs.producers.size():
		if state.get_bought(defs.producers[i].id) > 0:
			r = maxi(r, i + 1)
	r = maxi(r, state.refinement_level)
	return clampi(r, 0, maxi(defs.progress.ranks.size() - 1, 0))
