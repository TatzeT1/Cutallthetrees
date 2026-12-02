class_name DebugTools
extends RefCounted
## Werkzeuge für das Debug-Menü (Plan 4.4, M2 Schritt 5): Kapital vervielfachen, Zeit
## vorspulen, Stufen freischalten, Checkpoint-Spielstände laden und speichern.
## Reine Logik ohne Nodes; das Menü (src/ui/debug_menu.gd) ruft nur diese Funktionen über
## den GameManager auf. Nur für Debug-Builds gedacht, aber selbst ohne Build-Abfrage, damit
## es testbar bleibt.
##
## Checkpoints sind normale Spielstände (JSON über [SaveCodec]) mit einem zusätzlichen
## Feld [constant META_KEY] (Herkunft, Profil, Stufe). Der Loader ignoriert das Feld.

## Eingecheckte Checkpoints (aus dem Balancing-Simulator, tools/make_checkpoints.gd).
const BUILTIN: Dictionary[String, String] = {
	"p3": "res://data/checkpoints/p3.json",
	"p5": "res://data/checkpoints/p5.json",
	"p10": "res://data/checkpoints/p10.json",
}
## Eigener Speicherplatz des Debug-Menüs (nie der Spielstand des Spielers).
const USER_SLOT_PATH: String = "user://checkpoints/debug_slot.json"
## Zusatzfeld mit der Herkunft eines Checkpoints.
const META_KEY: String = "checkpoint"
## „Geld ×10“ startet bei mindestens so viel Kapital (sonst bliebe 0 $ immer 0 $).
const MIN_CAPITAL_BASE: float = 10.0
## Größter Sprung beim Vorspulen (eine Stunde Spielzeit genügt für jeden Test).
const MAX_SKIP_S: float = 6.0 * 3600.0


## Kapital × [param factor] (mindestens [constant MIN_CAPITAL_BASE] × factor).
## Gibt das neue Kapital zurück.
static func multiply_capital(state: GameState, factor: float) -> float:
	if not (factor > 0.0 and is_finite(factor)):
		return state.capital
	state.capital = maxf(state.capital, MIN_CAPITAL_BASE) * factor
	return state.capital


## Spult [param seconds] Spielzeit live vor (Produktion, Ereignisse; es wird nichts
## gekauft). Exakt wie viele 0,1-s-Ticks ([method Simulation.tick]). Gibt die dabei
## gefällten Bäume zurück.
static func skip_time(sim: Simulation, state: GameState, seconds: float) -> float:
	if not (seconds > 0.0 and is_finite(seconds)):
		return 0.0
	return sim.tick(state, minf(seconds, MAX_SKIP_S))


## Schenkt eine Einheit der ersten noch nicht gekauften Produzentenstufe (schaltet damit
## die übernächste frei). Gibt deren ID zurück oder "", wenn alle gekauft sind.
static func unlock_next_producer(defs: Defs, state: GameState) -> String:
	for p: Defs.ProducerDef in defs.producers:
		if state.get_bought(p.id) == 0:
			state.bought[p.id] = 1
			return p.id
	return ""


## Schenkt das Fahrzeugmodell [param id] (Screenshots, Benchmark). true, wenn es neu ist.
static func give_vehicle(defs: Defs, state: GameState, id: String) -> bool:
	if defs.get_vehicle(id) == null or state.fleet_owned.has(id):
		return false
	state.fleet_owned.append(id)
	Fleet.ensure_instances(defs, state)
	return true


## Schenkt alle Fahrzeugmodelle. Gibt die Zahl der neuen zurück.
static func give_all_vehicles(defs: Defs, state: GameState) -> int:
	var n: int = 0
	for v: DefsVehicles.VehicleDef in defs.vehicles:
		n += 1 if give_vehicle(defs, state, v.id) else 0
	return n


## Setzt „gefällt“ direkt (Benchmark-Szenarien), begrenzt auf das Ziel.
static func set_felled(defs: Defs, state: GameState, felled: float) -> void:
	if is_finite(felled):
		state.felled = clampf(felled, 0.0, defs.target_trees)


## Setzt die ersten [param producers] Produzenten auf je [param count] gekaufte Einheiten
## (schlimmster Fall der Maschinen-Statisten im Benchmark).
static func stock_producers(defs: Defs, state: GameState, producers: int, count: int) -> void:
	for i: int in mini(producers, defs.producers.size()):
		state.bought[defs.producers[i].id] = maxi(count, 0)


## Springt an den Anfang der nächsten Aufstiegsstufe (gefällt = Grenze der aktuellen
## Stufe, siehe [ForestMapping]). Die letzte Stufe endet mit dem Spielende; dorthin wird
## nicht gesprungen. Gibt die neue Stufe (0-basiert) zurück oder -1.
## Werk (M5.7): Vollausbau aller freigegebenen Musterwerke kostenlos setzen (wie der
## Bestandsschutz). Gibt die Zahl der neuen Bauteile zurück.
static func factory_models(defs: Defs, state: GameState) -> int:
	return Factory.grant(defs, state) if Factory.enabled(defs) else 0


## Werk-Belastungstest (M5.7 Teil 3, Benchmark `factory_max`, 9.6): höchste Ausbaustufe, dann
## 14 Linien Annahme → 68 Bänder → Rampe, eine Linie ins Leere (Stau) und Maschinen ohne
## Zulauf bis [member DefsFactory.FactoryDef.max_entities]. Gibt die Zahl der Bauteile zurück.
static func factory_stress(defs: Defs, state: GameState) -> int:
	state.refinement_level = defs.refinements.size() - 1
	factory_clear(state)
	var fl: FactoryLayout = state.factory
	var cap: int = defs.factory.max_entities
	var x: int = 0
	while fl.entities.size() + 70 <= cap and x < 30:
		fl.add(FactoryLayout.Entity.make("intake", x, 0))
		for y: int in range(2, 70):
			fl.add(FactoryLayout.Entity.make("belt", x, y))
		fl.add(FactoryLayout.Entity.make("dock", x, 70))
		x += 2
	fl.add(FactoryLayout.Entity.make("intake", x, 0))
	var y0: int = 2
	while fl.entities.size() < cap - 10 and y0 < 70:
		fl.add(FactoryLayout.Entity.make("belt", x, y0))
		y0 += 1
	for k: int in mini(cap - fl.entities.size(), 10):
		var t: String = "sawmill" if k % 2 == 0 else "power_wood"
		fl.add(FactoryLayout.Entity.make(t, 40 + 3 * (k % 5), 10 + 4 * int(k / 5.0)))
	return fl.entities.size()


## Werk (M5.7): alle Bauteile ohne Erstattung entfernen.
static func factory_clear(state: GameState) -> void:
	state.factory.clear()
	state.factory.clamp_free()


## Entfernt das erste Bauteil vom Typ [param type] (Reihenfolge Ebene, y, x) ohne Erstattung.
static func factory_remove(state: GameState, type: String) -> bool:
	for e: FactoryLayout.Entity in state.factory.sorted_entities():
		if e.type == type:
			state.factory.remove(e)
			state.factory.clamp_free()
			return true
	return false


static func jump_to_next_stage(state: GameState, thresholds: PackedFloat64Array) -> int:
	if thresholds.size() < 2:
		return -1
	var stage: int = ForestMapping.stage_for(state.felled, thresholds)
	if stage >= thresholds.size() - 1:
		return -1
	state.felled = maxf(state.felled, thresholds[stage])
	return ForestMapping.stage_for(state.felled, thresholds)


## Text eines Checkpoints: Spielstand-JSON plus Herkunft in [constant META_KEY].
static func checkpoint_text(state: GameState, now_unix: float, meta: Dictionary = {}) -> String:
	var d: Dictionary = SaveCodec.encode(state, now_unix)
	if not meta.is_empty():
		d[META_KEY] = meta
	return JSON.stringify(d, "\t", true, true)


## Liest einen Checkpoint aus Text. null, wenn er nicht lesbar ist.
static func parse_checkpoint(text: String, defs: Defs) -> GameState:
	var r: SaveCodec.DecodeResult = SaveCodec.deserialize(text, defs)
	if not r.ok:
		push_warning("DebugTools: Checkpoint nicht lesbar: %s" % r.error)
		return null
	return r.state


## Lädt einen Checkpoint aus einer Datei (res:// oder user://). null bei Fehlern.
static func load_checkpoint(path: String, defs: Defs) -> GameState:
	if not FileAccess.file_exists(path):
		push_warning("DebugTools: Checkpoint fehlt: %s" % path)
		return null
	return parse_checkpoint(FileAccess.get_file_as_string(path), defs)


## Herkunft eines Checkpoints (leer, wenn keine angegeben oder nicht lesbar).
static func checkpoint_meta(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(data) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = data
	var meta: Variant = d.get(META_KEY, {})
	return meta if typeof(meta) == TYPE_DICTIONARY else {}


## Speichert einen Checkpoint (Ordner wird angelegt). OK oder der Fehler.
static func save_checkpoint(
	state: GameState, path: String, now_unix: float, meta: Dictionary = {}
) -> Error:
	var dir: String = path.get_base_dir()
	if not DirAccess.dir_exists_absolute(dir):
		var mk: Error = DirAccess.make_dir_recursive_absolute(dir)
		if mk != OK:
			return mk
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(checkpoint_text(state, now_unix, meta))
	f.close()
	return OK


## Debug-Befehl (`debug`, Debug-Menü, Werkzeuge, Benchmark) auf [param state] der Partie anwenden;
## Ergebnis in [param r] (ok, data). [param finished]: Der Wald ist leer (kein Zeitsprung mehr).
static func run_command(
	sim: Simulation, state: GameState, cmd: Dictionary, r: CommandResult, finished: bool
) -> void:
	var defs: Defs = sim.defs
	var eco: Economy = sim.eco
	var action: String = GameCommand.arg_str(cmd, "action")
	var value: float = GameCommand.arg_float(cmd, "value")
	var text: String = GameCommand.arg_str(cmd, "text")
	match action:
		"money":
			DebugTools.multiply_capital(state, value if value > 0.0 else 10.0)
			r.ok = true
		"skip":
			if not finished and value > 0.0:
				var secs: float = minf(value, DebugTools.MAX_SKIP_S)
				DebugTools.skip_time(sim, state, secs)
				state.sim_tick += floori(secs / Simulation.TICK_DT + 1e-6)
				r.ok = true
		"unlock_producer":
			var id: String = DebugTools.unlock_next_producer(defs, state)
			r.ok = id != ""
			r.data = {"id": id}
		"next_stage":
			var stage: int = DebugTools.jump_to_next_stage(state, defs.zoom_thresholds())
			r.ok = stage >= 0
			r.data = {"stage": stage}
		"give_vehicle":
			r.ok = defs.get_vehicle(text) != null
			DebugTools.give_vehicle(defs, state, text)
		"give_vehicles":
			DebugTools.give_all_vehicles(defs, state)
			r.ok = true
		"sky_phase":
			SkyCycle.set_phase(defs.sky, state.sky, value)
			r.ok = true
		"sky_weather":
			# text: clear | rain | storm; value = Stärke 0..1 (negativ: Mitte der Art).
			var kind: int = defs.sky.kind_index(text)
			r.ok = kind >= 0
			if r.ok:
				SkyCycle.force_weather(defs.sky, state.sky, kind, value if value > 0.0 else -1.0)
		"sky_mist":
			SkyCycle.force_mist(state.sky, value > 0.0)
			r.ok = true
		"set_felled":
			DebugTools.set_felled(defs, state, value)
			r.ok = true
		"stock_producers":
			DebugTools.stock_producers(defs, state, text.to_int(), int(value))
			r.ok = true
		"factory_models":
			# Mit Wert: erst die Veredelung auf diese Stufe setzen (Screenshots, Benchmark).
			if value > 0.0:
				state.refinement_level = clampi(int(value), 0, defs.refinements.size() - 1)
			r.ok = DebugTools.factory_models(defs, state) >= 0
			Factory.refresh(defs, state)
			eco.factory_latch(state)
		"factory_stress":
			r.ok = DebugTools.factory_stress(defs, state) > 0
			Factory.refresh(defs, state)
			eco.factory_latch(state)
		"factory_remove":
			# Erstes Bauteil vom Typ text ohne Erstattung entfernen (Screenshots: Engpass, Haufen).
			r.ok = DebugTools.factory_remove(state, text)
			Factory.refresh(defs, state)
			eco.factory_latch(state)
		"factory_clear":
			DebugTools.factory_clear(state)
			Factory.refresh(defs, state)
			eco.factory_latch(state)
			r.ok = true
