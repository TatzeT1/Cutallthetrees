class_name MapTable
extends RefCounted
## Kartentisch der Basis (Paket B9, `docs/PLAN_BASIS.md` 4.5/4.7, Entscheidung 7.6): Auskunft über
## die Welten für das Kartentisch-Fenster. Reine Logik ohne Nodes, nur Lesen: Welche Welt ist
## offen (Lauf im Spielstand), welche steht gesperrt als „demnächst“ da (Eintrag ohne Szene),
## wie weit ist die Konzession gerodet und ob der Reset („Neue Konzession“) schon möglich ist
## (ab [member DefsWorlds.WorldEntry.reset_min_share] gerodet). Der Reset selbst folgt mit
## Paket B12.

## Status einer Welt: freigeschaltet, nur als Eintrag vorhanden („demnächst“), spielbar aber noch
## nicht freigeschaltet.
const STATUS_OPEN: String = "open"
const STATUS_SOON: String = "soon"
const STATUS_LOCKED: String = "locked"
## Grund, warum der Reset noch nicht geht.
const RESET_NOT_OPEN: String = "not_open"
const RESET_BELOW: String = "below_threshold"


## Eine Zeile des Kartentischs.
class Row:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var status: String = STATUS_SOON
	## Nummer der laufenden Konzession (0 = kein Lauf).
	var run: int = 0
	## Gerodeter Anteil der Konzession (0..1) und Schwelle für den Reset.
	var share: float = 0.0
	var reset_min_share: float = 0.5
	## Statistik-Bäume seit Beginn der Konzession und Ziel der Welt (Statistik-Bäume).
	var felled: float = 0.0
	var target: float = 0.0
	## Preisfaktor je Baum gegenüber dem Amazonas.
	var price_mult: float = 1.0
	## Kann man hierhin reisen (offen und Teleporter-Szene vorhanden)?
	var travelable: bool = false
	## Reset möglich; sonst [member reset_reason] (RESET_*).
	var can_reset: bool = false
	var reset_reason: String = RESET_NOT_OPEN
	## Hier steht der Spieler gerade als Ziel des Teleporters.
	var selected: bool = false


## Alle Welten in der Reihenfolge der Daten. [param selected] = gewähltes Reiseziel ("" = aktive
## Welt).
static func rows(defs: Defs, state: GameState, selected: String = "") -> Array[Row]:
	var out: Array[Row] = []
	var dest: String = destination(state, selected)
	for w: DefsWorlds.WorldEntry in defs.worlds:
		out.append(_row(defs, state, w, dest))
	return out


## Zeile der Welt [param id] oder null.
static func row(defs: Defs, state: GameState, id: String, selected: String = "") -> Row:
	var w: DefsWorlds.WorldEntry = defs.get_world(id)
	return _row(defs, state, w, destination(state, selected)) if w != null else null


## Anteil (0..1) der Konzession der Welt [param id], der gerodet ist; 0 ohne Lauf.
static func share_of(defs: Defs, state: GameState, id: String) -> float:
	var run: WorldRun = state.world_run(id)
	var w: DefsWorlds.WorldEntry = defs.get_world(id)
	if run == null or w == null:
		return 0.0
	var c: Concession = w.concession(defs, state.concession_expansions)
	c.apply_run(run.run_base_felled)
	return clampf(c.world_felled(run.felled) / maxf(c.total_world(), 1.0), 0.0, 1.0)


## Ziel des Teleporters: die gewählte Welt, wenn sie offen und spielbar ist, sonst die aktive.
static func destination(state: GameState, selected: String) -> String:
	if selected != "" and state.worlds.has(selected):
		return selected
	return state.active_world


## Kann der Spieler zu [param id] reisen (Lauf vorhanden)?
static func can_select(defs: Defs, state: GameState, id: String) -> bool:
	var w: DefsWorlds.WorldEntry = defs.get_world(id)
	return w != null and w.active and state.worlds.has(id)


static func _row(defs: Defs, state: GameState, w: DefsWorlds.WorldEntry, dest: String) -> Row:
	var r: Row = Row.new()
	r.id = w.id
	r.name_key = w.name_key
	r.price_mult = w.price_mult
	r.reset_min_share = w.reset_min_share
	r.target = w.target(defs)
	var run: WorldRun = state.world_run(w.id)
	if not w.active:
		r.status = STATUS_SOON
	elif run == null:
		r.status = STATUS_LOCKED
	else:
		r.status = STATUS_OPEN
	if run != null:
		r.run = run.run
		r.felled = run.felled_in_run()
		r.share = share_of(defs, state, w.id)
	r.travelable = r.status == STATUS_OPEN
	r.selected = r.travelable and w.id == dest
	if r.status != STATUS_OPEN:
		r.reset_reason = RESET_NOT_OPEN
	elif r.share + 1e-9 < r.reset_min_share:
		r.reset_reason = RESET_BELOW
	else:
		r.can_reset = true
		r.reset_reason = ""
	return r
