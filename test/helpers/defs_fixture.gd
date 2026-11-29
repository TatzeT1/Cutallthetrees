extends RefCounted
## Kleine, handrechenbare Spieldaten für Tests (unabhängig von data/balance.json).
## Nutzung: const Fixture := preload("res://test/helpers/defs_fixture.gd")


## Gültiges Minimal-Dictionary im Schema von balance.json.
static func minimal_dict() -> Dictionary:
	return {
		"_doc": "wird ignoriert",
		"schema_version": 1,
		"target_trees": 1000000.0,
		"start": {"capital": 5.0},
		"tools":
		[
			_tool("k1", 0.0, 0.25),
			_tool("k2", 20.0, 1.0),
			_tool("k3", 500.0, 4.0),
		],
		"producers":
		[
			_producer("p1", 10.0, 1.5, 0.5, {}),
			_producer("p2", 100.0, 1.2, 4.0, {"price_factor": 0.5}),
			_producer("p3", 1000.0, 1.1, 10.0, {"spawns": {"producer": "p2", "rate": 0.25}}),
		],
		"milestones": [{"count": 10, "mult": 2.0}, {"count": 25, "mult": 3.0}],
		"upgrades":
		[
			_upgrade("p1_m1", 50.0, "p1", 1, [_fx("producer_mult", "p1", 2.0)]),
			_upgrade("p1_m2", 500.0, "p1", 10, [_fx("producer_mult", "p1", 3.0)]),
			_upgrade("global", 1000.0, "p2", 1, [_fx("global_rate_mult", "", 1.5)]),
			_upgrade("price", 200.0, "", 0, [_fx("price_mult", "", 2.0)]),
			_upgrade("click_pct", 100.0, "p1", 5, [_fx("click_rate_pct", "", 0.015)]),
			_upgrade("click_x", 30.0, "", 0, [_fx("click_mult", "", 2.0)]),
			_upgrade("p2_price", 300.0, "p2", 1, [_fx("producer_price_mult", "p2", 1.6)]),
			_upgrade("p3_spawn", 900.0, "p3", 1, [_fx("spawn_mult", "p3", 2.0)]),
			_upgrade("lobby", 400.0, "p2", 2, [_fx("event_cost_mult", "", 0.5)]),
		],
		"refinements":
		[
			_refinement("r0", 0.0, 1.0, "", 0),
			_refinement("r1", 150.0, 3.0, "p1", 2),
			_refinement("r2", 5000.0, 9.0, "p3", 1),
		],
		"choices":
		[
			{
				"id": "c1",
				"name_key": "CHOICE_C1_NAME",
				"req_producer": "p1",
				"req_count": 3,
				"options":
				[
					_option(
						"c1_a",
						100.0,
						[_fx("global_rate_mult", "", 1.5), _fx("price_mult", "", 0.8)]
					),
					_option(
						"c1_b",
						100.0,
						[_fx("price_mult", "", 1.5), _fx("global_rate_mult", "", 0.85)]
					),
				],
			},
		],
		"events":
		{
			"inspector":
			{
				"name_key": "EVENT_INSPECTOR_NAME",
				"desc_key": "EVENT_INSPECTOR_DESC",
				"req_producer": "p1",
				"req_count": 1,
				"interval_min_s": 60.0,
				"interval_max_s": 120.0,
				"visible_s": 10.0,
				"bonus_rate_mult": 3.0,
				"bonus_duration_s": 20.0,
			},
			"resistance":
			{
				"req_producer": "p2",
				"req_count": 1,
				"first_after_s": 300.0,
				"interval_min_s": 600.0,
				"interval_max_s": 900.0,
				"kinds":
				[
					{
						"id": "court",
						"name_key": "EVENT_COURT_STOP_NAME",
						"desc_key": "EVENT_COURT_STOP_DESC",
						"rate_mult": 0.5,
						"cost_income_seconds": 60.0,
						"min_cost": 100.0,
					},
				],
			},
		},
		"offline": {"max_seconds": 7200.0, "efficiency": 0.5},
		"landmarks":
		[
			{"id": "small", "name_key": "LM_FOOTBALL_NAME", "trees": 500.0},
			{"id": "all", "name_key": "LM_AMAZON_NAME", "trees": 1000000.0},
		],
		"zoom_stages":
		[
			{"id": "z1", "trees": 100.0},
			{"id": "z2", "trees": 1000.0},
			{"id": "z3", "trees": 10000.0},
			{"id": "z4", "trees": 100000.0},
			{"id": "z5", "trees": 1000000.0},
		],
	}


## Gültige Defs aus [method minimal_dict].
static func minimal_defs() -> Defs:
	return Defs.from_dict(minimal_dict())


## Fixture plus selbstreplizierender Live-only-Produzent p4 (Verdopplung 10 s, Kappung 64,
## 1 Baum/s je Einheit).
static func replicating_defs() -> Defs:
	var d: Dictionary = minimal_dict()
	var producers: Array = d["producers"]
	producers.append(
		_producer(
			"p4",
			10000.0,
			1.15,
			1.0,
			{"replication": {"doubling_s": 10.0, "max_units": 64.0}, "live_only": true}
		)
	)
	return Defs.from_dict(d)


## [method replicating_defs] plus aktives Nanobot-Finale mit handrechenbaren Werten:
## +0,1 Wärmelast je Klick, Halbwertszeit 10 s (k = ln2/10), Notabschaltung 20 s mit
## [param shutdown_speed], Bänder ab 0 (×1) und ab 0,5 (×2).
static func finale_dict(shutdown_speed: float = 1.0) -> Dictionary:
	var d: Dictionary = minimal_dict()
	var producers: Array = d["producers"]
	producers.append(
		_producer(
			"p4",
			10000.0,
			1.15,
			1.0,
			{"replication": {"doubling_s": 10.0, "max_units": 64.0}, "live_only": true}
		)
	)
	d["finale"] = {
		"heat_per_click": 0.1,
		"cooling_per_s": log(2.0) / 10.0,
		"shutdown_s": 20.0,
		"shutdown_speed": shutdown_speed,
		"bands":
		[
			{"min_heat": 0.0, "speed": 1.0, "name_key": "FINALE_BAND_NORMAL"},
			{"min_heat": 0.5, "speed": 2.0, "name_key": "FINALE_BAND_OVERCLOCKED"},
		],
		"start_ticker_key": "TICKER_FINALE_START",
		"shutdown_ticker_key": "TICKER_FINALE_SHUTDOWN",
	}
	return d


static func finale_defs(shutdown_speed: float = 1.0) -> Defs:
	return Defs.from_dict(finale_dict(shutdown_speed))


static func _tool(id: String, cost: float, tpc: float) -> Dictionary:
	return {
		"id": id,
		"name_key": "TOOL_%s_NAME" % id.to_upper(),
		"desc_key": "TOOL_%s_DESC" % id.to_upper(),
		"cost": cost,
		"trees_per_click": tpc,
	}


static func _producer(
	id: String, cost: float, growth: float, rate: float, extra: Dictionary
) -> Dictionary:
	var d: Dictionary = {
		"id": id,
		"name_key": "PROD_%s_NAME" % id.to_upper(),
		"desc_key": "PROD_%s_DESC" % id.to_upper(),
		"base_cost": cost,
		"cost_growth": growth,
		"base_rate": rate,
	}
	d.merge(extra)
	return d


static func _fx(type: String, target: String, value: float) -> Dictionary:
	var d: Dictionary = {"type": type, "value": value}
	if target != "":
		d["target"] = target
	return d


static func _upgrade(
	id: String, cost: float, req: String, req_count: int, effects: Array
) -> Dictionary:
	var d: Dictionary = _option(id, cost, effects)
	d["req_producer"] = req
	d["req_count"] = req_count
	return d


static func _option(id: String, cost: float, effects: Array) -> Dictionary:
	return {
		"id": id,
		"name_key": "UPG_%s_NAME" % id.to_upper(),
		"desc_key": "UPG_%s_DESC" % id.to_upper(),
		"cost": cost,
		"effects": effects,
	}


static func _refinement(
	id: String, cost: float, price: float, req: String, req_count: int
) -> Dictionary:
	return {
		"id": id,
		"name_key": "REF_%s_NAME" % id.to_upper(),
		"desc_key": "REF_%s_DESC" % id.to_upper(),
		"cost": cost,
		"price_per_tree": price,
		"req_producer": req,
		"req_count": req_count,
	}
