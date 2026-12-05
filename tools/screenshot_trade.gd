class_name ScreenshotTrade
extends RefCounted
## Screenshot-Zustände von Händler, Laden und Menüs (M5.10 Teil B3), gereicht über
## `--hand=trade:<art>` an [ScreenshotHand]:
## - `shop_outside`  Laden „Holzhandel & Bedarf Gebr. Ast“ von außen, Händler winkt,
## - `yard`          Holzankauf mit Waage (Stamm auf der Schale) und Händler beim Wiegen,
## - `counter`       am Tresen, Blick auf den Händler (mit `--shop=<reiter>` das Fenster davor),
## - `tired`         zu Fuß erschöpft: Körper-HUD, Sprint und Tragen kosten, roter Rand,
## - `locked`        am Anfang: Tab gedrückt, Meldung „gesperrt“, kein Tab-Knopf,
## - `tab`           Skilltree offen (mit `--tree=open`), ohne Händler-Reiter,
## - `tab_hotline`   Skilltree offen mit Bestell-Hotline: Händler-Reiter in der Kopfzeile,
## - `stand`         der selbst aufgestellte Mobile Verkaufsstand.

const STAND_AT: Vector2 = Vector2(3.0, 5.5)


## Spielstand vor dem Start.
static func prepare_state(arg: String, st: GameState) -> void:
	var me: PlayerState = st.host()
	match arg:
		"tired":
			me.sp = 6000
			me.exhausted = true
			me.run = true
			me.logs = PackedInt32Array(
				[HandLogs.code(1, false), HandLogs.code(1, false), HandLogs.code(1, false)]
			)
		"yard":
			me.logs = PackedInt32Array(
				[HandLogs.code(1, false), HandLogs.code(1, false), HandLogs.code(1, false)]
			)
		"tab", "tab_hotline":
			st.progress.tree_unlocked = true
			st.capital = 300.0
			if arg == "tab_hotline":
				st.upgrades["log_pickup"] = true
				st.upgrades["order_hotline"] = true
		"stand":
			st.progress.tree_unlocked = true
			st.upgrades["log_pickup"] = true
			st.upgrades["order_hotline"] = true
			st.upgrades["mobile_stand"] = true
			st.progress.stand_cm = PackedInt32Array(
				[roundi(STAND_AT.x * HandLogs.CM), roundi(STAND_AT.y * HandLogs.CM)]
			)
		"counter":
			st.progress.tree_unlocked = true


static func setup(arg: String, world: GameWorld) -> bool:
	world.auto_logs = false
	var trade: TradeSite = world.logs.trade
	if trade == null or trade.shop == null:
		push_error("SCREENSHOT: --hand=trade: Laden fehlt")
		return false
	world.sync(true)
	match arg:
		"shop_outside":
			return _shop_outside(world, trade)
		"yard":
			return _yard(world, trade)
		"counter":
			return _counter(world, trade)
		"tired":
			return _tired(world)
		"locked":
			return _locked(world)
		"tab", "tab_hotline":
			return true
		"stand":
			return _stand(world, trade)
	push_error("SCREENSHOT: unbekanntes --hand=trade:%s" % arg)
	return false


## Einheitsvektor nach vorn (Kundenseite) des Ladens.
static func _front(a: DefsProgress.ShopAccessDef) -> Vector2:
	return Vector2(-sin(a.yaw), -cos(a.yaw))


static func _shop_outside(world: GameWorld, trade: TradeSite) -> bool:
	var a: DefsProgress.ShopAccessDef = GameManager.defs.progress.shop_access
	var f: Vector2 = _front(a)
	var right: Vector2 = Vector2(-f.y, f.x)
	var from: Vector2 = a.site + f * 5.6 + right * 1.8
	world.teleport(from.x, from.y, 0.0)
	_aim(world, a.site + f * 0.4, 1.35)
	trade.hold(trade.shop_figure, "wave", 0.5)
	return true


static func _yard(world: GameWorld, trade: TradeSite) -> bool:
	var h: DefsHandLogs.HandLogsDef = GameManager.defs.hand_logs
	var f: Vector2 = (-h.trader).normalized()
	var right: Vector2 = Vector2(-f.y, f.x)
	var from: Vector2 = h.trader + f * 5.2 + right * 1.6
	world.teleport(from.x, from.y, 0.0)
	_aim(world, h.trader, 1.15)
	world.logs.hold_weigh(0.4)
	var site: WorldSiteView = world.logs.site
	var buyer: Node3D = site.figures.get(WorldIntakes.MAIN_ID) as Node3D if site != null else null
	trade.hold(buyer if buyer != null else trade.buyer_figure, "take_logs", 0.55)
	return true


static func _counter(world: GameWorld, trade: TradeSite) -> bool:
	var a: DefsProgress.ShopAccessDef = GameManager.defs.progress.shop_access
	world.teleport(a.counter.x, a.counter.y, 0.0)
	_aim(world, a.site, 1.25)
	trade.hold(trade.shop_figure, "point_at_goods", 0.5)
	return true


static func _tired(world: GameWorld) -> bool:
	world.teleport(0.0, 8.0, 0.0)
	world.rig.set_look(0.0, deg_to_rad(-6.0))
	return true


static func _locked(world: GameWorld) -> bool:
	world.teleport(0.0, 8.0, 0.0)
	world.rig.set_look(0.0, deg_to_rad(-6.0))
	var main: Node = world.get_parent()
	main.call("_tree_allowed")
	return true


static func _stand(world: GameWorld, trade: TradeSite) -> bool:
	trade.sync_now()
	var f: Vector2 = -STAND_AT.normalized()
	var right: Vector2 = Vector2(-f.y, f.x)
	var from: Vector2 = STAND_AT + f * 6.5 + right * 2.0
	world.teleport(from.x, from.y, 0.0)
	_aim(world, STAND_AT, 1.2)
	return true


static func _aim(world: GameWorld, target: Vector2, y: float) -> void:
	var cam: Vector3 = world.rig.camera().global_position
	var t: Vector3 = world.origin.to_local(target.x, y, target.y)
	var d: Vector3 = t - cam
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
