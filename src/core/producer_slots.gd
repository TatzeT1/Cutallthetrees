class_name ProducerSlots
extends RefCounted
## Fabrik-Umbau Paket C (B6): Plätze je Produzentenstufe und Entlassen mit 50 % Abfindung. Reine
## Logik auf [Defs] und [GameState]; [Economy] fragt hier nach (gdlint: höchstens 40 öffentliche
## Methoden je Klasse). Plätze: `producer_slots.base` plus Ausbau-Upgrades mit Effekt
## [constant Defs.EFFECT_PRODUCER_SLOTS_ADD] ([DefsSlots]).

## Anteil der Stückpreise, den das Entlassen zurückgibt.
const REFUND: float = 0.5

## Upgrades mit Platz-Effekt je Defs-Instanz (einmal gesucht).
static var _cache: Dictionary[int, Array] = {}


## Plätze je Stufe: Grundwert plus Ausbau-Upgrades; [constant Economy.MAX_BULK] ohne Limit in
## den Daten (Test-Daten).
static func limit(defs: Defs, state: GameState) -> int:
	if not defs.producer_slots.limited():
		return Economy.MAX_BULK
	var total: int = defs.producer_slots.base
	for u: Defs.UpgradeDef in _upgrades(defs):
		if state.has_upgrade(u.id):
			total += slots_added(u)
	return total


## Freie Plätze der Stufe (0, wenn voll; alte Spielstände über dem Limit behalten ihre Einheiten,
## kaufen aber nichts nach).
static func left(defs: Defs, state: GameState, producer_id: String) -> int:
	return maxi(limit(defs, state) - state.get_bought(producer_id), 0)


## Erstattung für das Entlassen von [param n] Einheiten: 50 % der zuletzt gezahlten Stückpreise,
## rückwärts ab dem aktuellen Bestand ([method Economy.cost_of_n]). 0 bei unmöglichem Wunsch.
static func dismiss_refund(defs: Defs, state: GameState, producer_id: String, n: int) -> float:
	var p: Defs.ProducerDef = defs.get_producer(producer_id)
	var have: int = state.get_bought(producer_id)
	if p == null or n < 1 or n > have:
		return 0.0
	return REFUND * Economy.cost_of_n(p.base_cost, p.cost_growth, have - n, n)


## Entlässt [param n] gekaufte Einheiten: Abfindung aufs Kapital, Stückzahl sinkt, der
## Meilenstein-Multiplikator rechnet sich neu, gekaufte Upgrades bleiben, erzeugte Einheiten
## (P8 → P7) bleiben unberührt. Gibt die Abfindung zurück, −1 wenn nicht möglich.
static func dismiss(defs: Defs, state: GameState, producer_id: String, n: int) -> float:
	var have: int = state.get_bought(producer_id)
	if defs.get_producer(producer_id) == null or n < 1 or n > have:
		return -1.0
	var refund: float = dismiss_refund(defs, state, producer_id, n)
	state.bought[producer_id] = have - n
	state.capital += refund
	return refund


static func _upgrades(defs: Defs) -> Array:
	var key: int = defs.get_instance_id()
	if not _cache.has(key):
		var list: Array = []
		for u: Defs.UpgradeDef in defs.upgrades:
			if slots_added(u) > 0:
				list.append(u)
		_cache[key] = list
	return _cache[key]


## Plätze, die das Upgrade [param u] bringt (0 = kein Platz-Upgrade).
static func slots_added(u: Defs.UpgradeDef) -> int:
	var n: int = 0
	for fx: Defs.EffectDef in u.effects:
		if fx.type == Defs.EFFECT_PRODUCER_SLOTS_ADD:
			n += int(fx.value)
	return n
