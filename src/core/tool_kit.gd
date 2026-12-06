class_name ToolKit
extends RefCounted
## Werkzeug-Besitz und aktives Werkzeug (Entscheidung 2026-12-06): Jedes Werkzeug ist jederzeit
## kaufbar, nur der Preis zählt. Der Konzern besitzt eine Menge von Werkzeug-Indizes
## ([member CompanyState.owned_tools]); es wirkt das **aktive** Werkzeug
## ([member CompanyState.tool_level], Klickformel, Ausdauer, XP), nicht das beste. Kauf macht das
## Werkzeug aktiv, `tool_equip` wechselt zwischen gekauften. Reine Logik ohne Nodes.

const NOT_OWNED: String = "not_owned"


## Besitzt der Konzern das Werkzeug mit Index [param i]?
static func owns(state: GameState, i: int) -> bool:
	return state.company.owned_tools.has(i)


## Index des besten (höchsten) gekauften Werkzeugs.
static func best(state: GameState) -> int:
	var b: int = 0
	for i: int in state.company.owned_tools:
		b = maxi(b, i)
	return b


## Gekaufte Werkzeug-Indizes aufsteigend.
static func owned_list(state: GameState) -> Array[int]:
	var out: Array[int] = state.company.owned_tools.duplicate()
	out.sort()
	return out


## Werkzeug [param i] ins Eigentum nehmen und aktiv schalten (Kauf, Geschenk).
static func grant(state: GameState, i: int) -> void:
	var c: CompanyState = state.company
	if not c.owned_tools.has(i):
		c.owned_tools.append(i)
		c.owned_tools.sort()
	c.tool_level = i


## Leiter-Stand setzen: Werkzeuge 0 bis [param level] gehören dem Konzern, [param level] ist aktiv
## (Migration alter Stände, Simulator, Tests).
static func set_ladder(company: CompanyState, level: int) -> void:
	var lv: int = maxi(level, 0)
	var owned: Array[int] = []
	for i: int in lv + 1:
		owned.append(i)
	company.owned_tools = owned
	company.tool_level = lv


## Gekauftes Werkzeug [param i] aktiv schalten (Befehl `tool_equip`). "" = ok, sonst der Grund.
static func equip(defs: Defs, state: GameState, i: int) -> String:
	if i < 0 or i >= defs.tools.size():
		return CommandResult.BAD_COMMAND
	if not owns(state, i):
		return NOT_OWNED
	state.company.tool_level = i
	return ""


## Wie [method equip], aber mit der Werkzeug-ID.
static func equip_id(defs: Defs, state: GameState, id: String) -> String:
	return equip(defs, state, index_of(defs, id))


## Index des Werkzeugs [param id] (-1 = unbekannt).
static func index_of(defs: Defs, id: String) -> int:
	for i: int in defs.tools.size():
		if defs.tools[i].id == id:
			return i
	return -1


## Bereinigt die Menge: nur gültige Indizes, ohne Doppelte, K1 immer dabei, das aktive
## Werkzeug gehört dazu.
static func sanitize(defs: Defs, company: CompanyState) -> void:
	var top: int = maxi(defs.tools.size() - 1, 0)
	var seen: Dictionary[int, bool] = {0: true}
	for i: int in company.owned_tools:
		if i >= 0 and i <= top:
			seen[i] = true
	company.tool_level = clampi(company.tool_level, 0, top)
	seen[company.tool_level] = true
	var out: Array[int] = []
	for k: int in seen:
		out.append(k)
	out.sort()
	company.owned_tools = out


## Liest die Menge aus dem Spielstand-Feld [param raw]; fehlt es (Stand v10), gehören die
## Werkzeuge 0 bis [param level] dem Konzern.
static func read(raw: Variant, level: int) -> Array[int]:
	var out: Array[int] = []
	if typeof(raw) == TYPE_ARRAY:
		for v: Variant in raw as Array:
			if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
				var f: float = v
				if is_finite(f) and f >= 0.0 and f < 1000.0 and not out.has(int(f)):
					out.append(int(f))
		if not out.is_empty():
			out.sort()
			return out
	for i: int in maxi(level, 0) + 1:
		out.append(i)
	return out
