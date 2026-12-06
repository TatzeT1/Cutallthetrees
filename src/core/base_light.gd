class_name BaseLight
extends RefCounted
## Licht der Basis und das Upgrade „Leuchtmittel tauschen“ (User-Entscheidung 2026-12-06). Bis zum
## Kauf flackern in der Bruchbude einzelne Lampen, selten und weich (kein Strobo). Danach brennt in
## allen Räumen ruhiges, etwas helleres, wärmeres Licht. Preis und Name stehen als Shop-Artikel
## [constant ITEM_ID] in `balance.json` (`shop`), der Kauf läuft als Befehl `base_bulb`
## ([BaseCommands]) oder als `shop_buy`. Der Kern kennt nur den Besitz ([member BaseState.bulb]);
## die Optik liegt in [BaseRoomsView]. Reine Logik ohne Nodes.

## ID des Shop-Artikels in `balance.json`.
const ITEM_ID: String = "bulb"
## Ziel-ID des Sicherungskastens ([Interaction.Target]).
const FUSE_BOX: String = "fuse_box"
const ALREADY_OWNED: String = "already_owned"
const NO_ITEM: String = "no_such_item"
## Warmer Farbton, zu dem das Licht nach dem Tausch überblendet, Anteil und Helligkeitsfaktor.
const WARM: Color = Color(1.0, 0.87, 0.66)
const WARM_MIX: float = 0.6
const ENERGY_MULT: float = 1.2
## Nur jede dritte Lampe eines Raums flackert (vor dem Kauf).
const FLICKER_EVERY: int = 3
## Sicherungskasten an der Nordwand des Start-Raums: Größe (m), Mitte als Anteil der Raumbreite,
## Höhe der Mitte (m).
const FUSE_SIZE: Vector3 = Vector3(0.9, 1.1, 0.3)
const FUSE_X_FRAC: float = 0.12
const FUSE_Y: float = 1.6
## Abstand (m) von der Wand bis zur Kastenmitte.
const FUSE_WALL_GAP: float = 0.35


## Hat der Konzern das Leuchtmittel getauscht?
static func owned(state: GameState) -> bool:
	return state.base.bulb


## Preis ($) aus den Daten; INF, wenn der Artikel fehlt.
static func price(defs: Defs) -> float:
	var s: DefsProgress.ShopItemDef = defs.progress.shop_item(ITEM_ID)
	return s.cost if s != null else INF


## Grund, warum der Kauf nicht geht ("" = geht).
static func problem(defs: Defs, state: GameState) -> String:
	if defs.progress.shop_item(ITEM_ID) == null:
		return NO_ITEM
	if state.base.bulb:
		return ALREADY_OWNED
	if state.capital < price(defs):
		return BaseRooms.TOO_EXPENSIVE
	return ""


## Kauft das Leuchtmittel; "" bei Erfolg, sonst der Grund.
static func buy(defs: Defs, state: GameState, data: Dictionary) -> String:
	var why: String = problem(defs, state)
	if why != "":
		return why
	var cost: float = price(defs)
	state.capital -= cost
	state.base.bulb = true
	data["price"] = cost
	return ""


## Farbe der Lampen: nach dem Tausch wärmer.
static func tint(color: Color, bulb: bool) -> Color:
	return color.lerp(WARM, WARM_MIX) if bulb else color


## Helligkeit der Lampen: nach dem Tausch etwas heller.
static func energy(base: float, bulb: bool) -> float:
	return base * ENERGY_MULT if bulb else base


## Flackert Lampe [param index] des Raums mit dem Hash [param room_hash]? Nur jede dritte.
static func lamp_flickers(room_hash: int, index: int) -> bool:
	return (index + absi(room_hash)) % FLICKER_EVERY == 0


## Helligkeitsfaktor der Lampe: nach dem Tausch oder bei ausgeschaltetem Flackern (Einstellung)
## 1, sonst [method BaseDecor.flicker] für flackernde Lampen und 1 für die übrigen. Ab Stufe 3
## gibt es kein Flackern mehr, die Stufe-4-Atmung bleibt für alle.
static func level(
	stage: int, t: float, seed_v: float, bulb: bool, flicker_on: bool, lamp_flickers_now: bool
) -> float:
	if bulb:
		return 1.0
	if stage <= 2 and (not flicker_on or not lamp_flickers_now):
		return 1.0
	return BaseDecor.flicker(stage, t, seed_v)


## Fläche des Sicherungskastens (x, z in Basis-Metern) an der Nordwand des Start-Raums; leer ohne
## Start-Raum.
static func fuse_rect(def: DefsBase.BaseDef) -> Rect2:
	var r: DefsBase.RoomDef = def.room(def.start_room)
	if r == null:
		return Rect2()
	var w: Rect2 = FactoryWorks.rect_world(r.rect.position.x, r.rect.position.y, r.rect.size)
	var cx: float = w.position.x + w.size.x * FUSE_X_FRAC
	var cz: float = w.end.y - FUSE_WALL_GAP
	return Rect2(
		Vector2(cx - FUSE_SIZE.x * 0.5, cz - FUSE_SIZE.z * 0.5), Vector2(FUSE_SIZE.x, FUSE_SIZE.z)
	)


## Steht [param at] nah genug am Sicherungskasten ([member DefsBase.BaseDef.station_reach_m])?
static func near(def: DefsBase.BaseDef, at: Vector2) -> bool:
	var r: Rect2 = fuse_rect(def)
	if not r.has_area():
		return false
	var d: Vector2 = Vector2(
		maxf(maxf(r.position.x - at.x, 0.0), at.x - r.end.x),
		maxf(maxf(r.position.y - at.y, 0.0), at.y - r.end.y)
	)
	return d.length() <= def.station_reach_m
