class_name ShopAccess
extends RefCounted
## Zugang zu Laden und Skilltree (M5.10 Teil B3, `docs/FORTSCHRITT.md` 5, User-Entscheidungen
## 2026-12-01). Reine Logik ohne Nodes.
##
## - Der Laden („Holzhandel & Bedarf Gebr. Ast“) steht seit Paket B9 am Werkzeugstand der Basis
##   ([constant BaseLayout.TOOL_STAND]); in der Welt gilt der alte Tresen
##   ([member DefsProgress.ShopAccessDef.counter]). Käufe ([constant GameCommand.SHOP_BUY]) gehen
##   nur dort, am Mobilen Verkaufsstand (Skill, Effekt `mobile_stand`) oder per Bestell-Hotline
##   (Skill, Effekt `shop_hotline`, mit Lieferaufschlag).
## - Der Skilltree im Tab-Menü erscheint, sobald P1 zum ersten Mal bezahlbar ist
##   ([method update_tree]); danach bleibt er frei ([member ProgressState.tree_unlocked]).

enum Mode { NONE, COUNTER, STAND, HOTLINE }

const NO_ACCESS: String = "no_shop_access"
const NO_SKILL: String = "no_stand_skill"
const TOO_FAR: String = "stand_too_far"
const BLOCKED: String = "stand_blocked"
## Der Stand steht so weit (m) vom eigenen Standort nicht in einer Sperrfläche.
const STAND_CLEAR_M: float = 1.2

## Effekte ohne Wirkung auf das Einkommen (Zugang, Komfort): Simulator und Bot kaufen solche
## Knoten nicht.
const ACCESS_ONLY_EFFECTS: PackedStringArray = [
	DefsProgress.FX_AUTO_PICKUP, DefsProgress.FX_SHOP_HOTLINE, DefsProgress.FX_MOBILE_STAND
]


## Hat Upgrade [param u] nur solche Effekte?
static func is_access_only(u: Defs.UpgradeDef) -> bool:
	if u.effects.is_empty():
		return false
	for fx: Defs.EffectDef in u.effects:
		if not (fx.type in ACCESS_ONLY_EFFECTS):
			return false
	return true


## Zugangsart des Spielers [param p] zum Laden (Nähe zum Tresen vor Stand vor Hotline).
static func mode(defs: Defs, state: GameState, p: PlayerState) -> Mode:
	if p == null:
		return Mode.NONE
	var a: DefsProgress.ShopAccessDef = defs.progress.shop_access
	var at: Vector2 = Vector2(p.x, p.z)
	if p.in_base():
		# Basis (Paket B9): der Werkzeugstand ersetzt den Ladentresen der Welt.
		if BaseLayout.near(defs.base, BaseLayout.TOOL_STAND, at):
			return Mode.COUNTER
	elif at.distance_to(a.counter) <= a.radius:
		return Mode.COUNTER
	var st: Vector2 = stand_pos(state)
	if st.is_finite() and at.distance_to(st) <= a.stand_radius:
		return Mode.STAND
	if hotline(defs, state, p):
		return Mode.HOTLINE
	return Mode.NONE


## Stellt [param p] an den Kundenplatz vor dem Tresen der Welt (Werkzeuge und Tests, kein
## Befehl). Der Spieler steht danach in der Welt, nicht in der Basis.
static func to_counter(defs: Defs, p: PlayerState) -> void:
	var c: Vector2 = defs.progress.shop_access.counter
	p.loc = PlayerState.world_loc(DefsWorlds.DEFAULT_ID)
	p.x = c.x
	p.z = c.y


## Stellt [param p] an den Werkzeugstand der Basis (Werkzeuge und Tests, kein Befehl).
static func to_tool_stand(defs: Defs, p: PlayerState) -> void:
	var c: Vector2 = BaseLayout.center(defs.base, BaseLayout.TOOL_STAND)
	p.loc = PlayerState.LOC_BASE
	if c.is_finite():
		p.x = c.x
		p.z = c.y


## Bestell-Hotline gekauft (Shop als Reiter im Tab-Menü, Aufschlag auf Käufe).
static func hotline(defs: Defs, state: GameState, p: PlayerState) -> bool:
	return Character.base_mods(defs, state, p).f(DefsProgress.FX_SHOP_HOTLINE) > 0.0


## Aufschlag (Anteil) auf Käufe in der Art [param m]: nur die Hotline kostet extra.
static func markup(defs: Defs, m: Mode) -> float:
	return defs.progress.shop_access.hotline_markup if m == Mode.HOTLINE else 0.0


## Ort des Mobilen Verkaufsstands (Weltmeter) oder (INF, INF).
static func stand_pos(state: GameState) -> Vector2:
	var c: PackedInt32Array = state.progress.stand_cm
	if c.size() != 2:
		return Vector2.INF
	return Vector2(float(c[0]) / HandLogs.CM, float(c[1]) / HandLogs.CM)


## Stand bei ([param x], [param z]) aufstellen (Befehl `place_stand`); ein früherer Stand wird
## versetzt. "" = ok, sonst der Grund.
static func place_stand(defs: Defs, state: GameState, p: PlayerState, x: float, z: float) -> String:
	if Character.base_mods(defs, state, p).f(DefsProgress.FX_MOBILE_STAND) <= 0.0:
		return NO_SKILL
	var a: DefsProgress.ShopAccessDef = defs.progress.shop_access
	if Vector2(p.x, p.z).distance_to(Vector2(x, z)) > a.stand_reach:
		return TOO_FAR
	if SiteKeepout.blocked(x, z, STAND_CLEAR_M):
		return BLOCKED
	state.progress.stand_cm = PackedInt32Array([roundi(x * HandLogs.CM), roundi(z * HandLogs.CM)])
	return ""


## Skilltree freischalten, sobald P1 bezahlbar ist (oder schon gekauft wurde). true, wenn dies
## jetzt zum ersten Mal passiert.
static func update_tree(shop: ShopModel, state: GameState) -> bool:
	if state.progress.tree_unlocked:
		return false
	var r: ShopModel.ProducerRow = shop.producer_row(shop.defs.producers[0].id)
	if r != null and (r.affordable or r.bought > 0):
		state.progress.tree_unlocked = true
		return true
	return false
