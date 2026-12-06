class_name SmokeTrader
extends RefCounted
## Smoke-Test-Schritt „Händler und Menüs“ (M5.10 Teil B3), ausgelagert aus tools/smoke_test.gd
## (gdlint: höchstens 1.000 Zeilen je Datei). Der Bot
## - findet das Tab-Menü am Anfang gesperrt, den Laden nur am Tresen (Befehl `shop_buy` sonst
##   abgelehnt),
## - öffnet per Blick und E das Shop-Fenster am Tresen, kauft ein Werkzeug, ein Bier, eine
##   Zigarette und einen Flachmann (wirksam: Buffs) und prüft die Reaktion der Händler-Figur,
## - verkauft Stämme am Holzankauf per Blick und E (Waage, Figur),
## - sieht den Skilltree erst, sobald P1 bezahlbar ist, und den Shop-Reiter erst mit der
##   Bestell-Hotline (Aufschlag),
## - stellt den Mobilen Verkaufsstand mit der Taste K auf und kauft dort,
## - prüft Aufheben im Vorbeigehen (nur mit Skill) und die Körper-Anzeige (Ausdauer, Kosten,
##   Erschöpfungs-Rand).

var smoke: Node
var main: Node
var world: GameWorld


func _init(p_smoke: Node) -> void:
	smoke = p_smoke
	main = smoke.get("_main") as Node
	world = smoke.get("_world") as GameWorld


func _c(cond: bool, what: String) -> bool:
	return smoke.call("_check", cond, what) as bool


func _done(text: String) -> void:
	smoke.call("_ok", text)


func _frames(n: int) -> void:
	for _i: int in n:
		await smoke.get_tree().process_frame


## Blick auf den Punkt [param at] (global).
func _look_at(at: Vector3) -> void:
	var d: Vector3 = at - world.rig.camera().global_position
	world.rig.set_look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


func _local(x: float, y: float, z: float) -> Vector3:
	return world.origin.to_local(x, y, z)


func run() -> void:
	GameManager.start_new(false)
	await _frames(2)
	var s: GameSession = GameManager.session
	var st: GameState = s.state
	# Der Tresen gilt nur in der Welt (seit B9 steht der Laden in der Basis am Werkzeugstand).
	st.host().loc = PlayerState.world_loc(DefsWorlds.DEFAULT_ID)
	var hud: Hud = main.find_child("Hud", true, false) as Hud
	var view: SkillTreeView = main.find_child("SkillTree", true, false) as SkillTreeView
	var overlay: ShopOverlay = main.get("shop_overlay") as ShopOverlay
	var trade: TradeSite = world.logs.trade
	world.sync(true)
	await _frames(2)
	if not _c(trade != null and trade.shop != null, "Händler: Laden steht am Spawn"):
		return
	_c(trade.shop_figure != null, "Händler: Figur im Laden")
	var site: WorldSiteView = world.logs.site
	_c(
		site != null and site.figures.has(WorldIntakes.MAIN_ID),
		"Händler: Haupt-Annahme mit Händler am Landepad (B11)"
	)
	await _locked_tab(hud, view, st)
	await _counter_purchases(s, overlay, trade)
	await _timber_sale(s, trade)
	await _unlocks(s, hud, view, overlay)
	await _mobile_stand(s, trade)
	await _auto_pickup(s)
	await _body_hud(s, hud)
	_done("Händler: Laden, Holzankauf, Tab-Sperre, Hotline, Stand, Auto-Aufheben, Körper-HUD")


## Am Anfang: Tab gesperrt (Meldung, kein Knopf), Käufe außerhalb des Ladens abgelehnt.
func _locked_tab(hud: Hud, view: SkillTreeView, st: GameState) -> void:
	_c(not st.progress.tree_unlocked, "Tab: am Anfang gesperrt")
	var btn: Button = hud.find_child("GrowthButton", true, false) as Button
	_c(btn != null and not btn.visible, "Tab: Knopf im HUD erst nach der Freischaltung")
	smoke.call("_press_key", KEY_TAB)
	await _frames(3)
	_c(not view.is_open, "Tab: öffnet den Skilltree noch nicht")
	_c(hud.hint_key() == "HINT_TREE_LOCKED", "Tab: Meldung „gesperrt“ (%s)" % hud.hint_key())
	st.capital = 100.0
	var r: CommandResult = GameManager.submit(GameCommand.shop_buy(GameManager.defs.tools[1].id))
	_c(not r.ok, "Laden: am Spawn kein Einkauf per Befehl (%s)" % r.reason)
	_c(
		(
			GameManager.submit(GameCommand.shop_buy(GameManager.defs.tools[1].id)).reason
			== ShopAccess.NO_ACCESS
		),
		"Laden: Grund „nur am Tresen“"
	)
	st.capital = 0.0


## Blick auf den Tresen, E öffnet das Shop-Fenster; Werkzeug, Bier, Zigarette, Flachmann.
func _counter_purchases(s: GameSession, overlay: ShopOverlay, trade: TradeSite) -> void:
	var st: GameState = s.state
	var me: PlayerState = st.host()
	var a: DefsProgress.ShopAccessDef = s.defs.progress.shop_access
	world.teleport(a.counter.x, a.counter.y, 0.0)
	await _frames(2)
	world.sync(true)
	var base: float = world.renderer.terrain.height(a.site.x, a.site.y)
	_look_at(_local(a.site.x, base + 1.0, a.site.y))
	world.interact.probe()
	var pr: Interaction.Prompt = world.interact.prompt
	_c(
		pr.action == Interaction.Action.SHOP_OPEN,
		"Laden: Blick auf den Tresen, Hinweis „E – Einkaufen“"
	)
	st.capital = 100.0
	smoke.call("_press_action", "interact")
	await _frames(3)
	_c(overlay.visible, "Laden: E öffnet das Shop-Fenster")
	_c(not world.input_enabled, "Laden: Welt ruht bei offenem Fenster")
	var win: ShopWindow = overlay.window
	var tool_id: String = s.defs.tools[1].id
	win.set_category(DefsProgress.CAT_TOOL)
	_c(win.buy(tool_id), "Laden: Werkzeug gekauft (%s)" % tool_id)
	_c(st.tool_level == 1, "Laden: Werkzeug-Stufe steigt")
	_c(trade.action_of(trade.shop_figure) == "count_money", "Laden: Händler zählt das Geld")
	st.capital = 0.2
	_c(not win.buy(s.defs.tools[2].id), "Laden: zu wenig Geld, kein Kauf")
	_c(trade.action_of(trade.shop_figure) == "shrug", "Laden: Händler zuckt mit den Achseln")
	# Verbrauchsgüter: kaufbar und wirksam.
	st.capital = 100.0
	win.set_category(DefsProgress.CAT_CONSUMABLE)
	for id: String in ["beer", "cig", "flask"]:
		_c(win.buy(id), "Laden: %s gekauft" % id)
	me.move_tick = -1000
	for pair: Array in [["beer", "beer"], ["cig", "smoke"], ["flask", "flask"]]:
		var id: String = pair[0]
		_c(win.consume(id), "Laden: %s eingenommen" % id)
		_c(Character.has_buff(me, str(pair[1]), st.sim_tick), "Laden: %s wirkt (Buff)" % id)
	smoke.call("_press_key", KEY_ESCAPE)
	await _frames(3)
	_c(not overlay.visible and world.input_enabled, "Laden: Esc schließt, Welt läuft wieder")


## Holzankauf: Stämme auf der Trage, Blick auf die Waage, E verkauft.
func _timber_sale(s: GameSession, _trade: TradeSite) -> void:
	var st: GameState = s.state
	var me: PlayerState = st.host()
	var h: DefsHandLogs.HandLogsDef = s.defs.hand_logs
	var front: Vector2 = (-h.trader).normalized()
	var at: Vector2 = h.trader + front * 3.4
	world.teleport(at.x, at.y, 0.0)
	await _frames(2)
	for i: int in 3:
		me.logs.append(HandLogs.code(1, false))
	world.sync(true)
	var base: float = world.renderer.terrain.height(h.trader.x, h.trader.y)
	_look_at(_local(h.trader.x, base + 1.0, h.trader.y))
	world.interact.probe()
	_c(
		world.interact.prompt.action == Interaction.Action.INTAKE_HAND_IN,
		"Annahme: Blick auf die Haupt-Annahme, „E – abgeben“"
	)
	var before: float = st.capital
	smoke.call("_press_action", "interact")
	await _frames(3)
	_c(st.capital > before and me.logs.is_empty(), "Ankauf: E verkauft die Stämme")
	_c(
		world.logs.site.action_of(WorldIntakes.MAIN_ID) in ["take_logs", "count_money"],
		"Annahme: Händler nimmt die Stämme (%s)" % world.logs.site.action_of(WorldIntakes.MAIN_ID)
	)


## Skilltree ab P1 bezahlbar, Shop-Reiter nur mit der Bestell-Hotline (Aufschlag).
func _unlocks(s: GameSession, hud: Hud, view: SkillTreeView, overlay: ShopOverlay) -> void:
	var st: GameState = s.state
	# Fabrik-Umbau C: P1 kostet 20 $ und war durch die Handarbeit der früheren Schritte schon
	# bezahlbar: Freischaltung und Bestand zurücksetzen, dann erst die Schwelle prüfen.
	st.progress.tree_unlocked = false
	st.bought.erase("p1")
	var p1: float = s.shop.producer_row("p1").cost
	st.capital = p1 - 5.0
	GameManager.submit(GameCommand.click())
	_c(not st.progress.tree_unlocked, "Tab: kurz vor P1 noch gesperrt")
	st.capital = p1 + 1.0
	GameManager.submit(GameCommand.click())
	await _frames(3)
	_c(st.progress.tree_unlocked, "Tab: mit bezahlbarem P1 freigeschaltet")
	var btn: Button = hud.find_child("GrowthButton", true, false) as Button
	_c(btn != null and btn.visible, "Tab: Knopf erscheint im HUD")
	smoke.call("_press_key", KEY_TAB)
	await _frames(3)
	_c(view.is_open, "Tab: öffnet jetzt den Skilltree")
	var mb: Button = view.find_child("Merchant", true, false) as Button
	_c(mb != null and not mb.visible, "Tab: Händler-Reiter ohne Hotline ausgeblendet")
	smoke.call("_press_key", KEY_TAB)
	await _frames(3)
	# Hotline kaufen (Vorgänger Träger anheuern), danach ist der Reiter da.
	st.upgrades["log_pickup"] = true
	st.capital = 1.0e6
	_c(GameManager.submit(GameCommand.buy_node("order_hotline", 1)).ok, "Hotline: Knoten gekauft")
	smoke.call("_press_key", KEY_TAB)
	await _frames(3)
	_c(mb.visible, "Tab: Händler-Reiter mit Hotline sichtbar")
	view.set_merchant_open(true)
	var win: ShopWindow = view.merchant()
	win.set_category(DefsProgress.CAT_CONSUMABLE)
	win.refresh()
	var cap0: float = st.capital
	var price: float = ShopCatalog.price(s.defs, st, "beer")
	_c(win.buy("beer"), "Hotline: Bestellung aus der Ferne geht")
	var m: float = s.defs.progress.shop_access.hotline_markup
	_c(
		absf((cap0 - st.capital) - price * (1.0 + m)) < 1e-6,
		"Hotline: Preis plus %d %% Aufschlag" % roundi(m * 100.0)
	)
	view.set_merchant_open(false)
	smoke.call("_press_key", KEY_TAB)
	await _frames(3)
	_c(not view.is_open and not overlay.visible, "Tab: wieder zu")


## Ein Standort in der Nähe, an dem der Stand 2,6 m vor dem Spieler (Blick −z) aufgestellt werden
## darf: weder Landepad und Annahme (B11) noch Gebäude sperren ihn.
func _free_stand_spot() -> Vector2:
	for k: int in 60:
		var c: Vector2 = Vector2.from_angle(float(k) * 0.9) * (14.0 + float(k) * 1.2)
		if not SiteKeepout.blocked(c.x, c.y - TradeSite.PLACE_DIST, ShopAccess.STAND_CLEAR_M):
			return c
	return Vector2(-20.0, 20.0)


## Mobiler Verkaufsstand: Taste K, Kauf am Stand ohne Aufschlag.
func _mobile_stand(s: GameSession, trade: TradeSite) -> void:
	var st: GameState = s.state
	st.upgrades["mobile_stand"] = true
	var spot: Vector2 = _free_stand_spot()
	world.teleport(spot.x, spot.y, 0.0)
	await _frames(2)
	world.sync(true)
	smoke.call("_press_action", "place_stand")
	await _frames(3)
	_c(st.progress.stand_cm.size() == 2, "Stand: Taste K stellt den Mobilen Verkaufsstand auf")
	await _frames(2)
	_c(trade.stand != null, "Stand: steht in der Welt")
	var me: PlayerState = st.host()
	_c(
		ShopAccess.mode(s.defs, st, me) == ShopAccess.Mode.STAND,
		"Stand: wirkt wie der Laden (Kundenplatz)"
	)
	var cap0: float = st.capital
	var price: float = ShopCatalog.price(s.defs, st, "beer")
	_c(GameManager.submit(GameCommand.shop_buy("beer")).ok, "Stand: Kauf am Stand")
	_c(absf((cap0 - st.capital) - price) < 1e-6, "Stand: ohne Aufschlag")


## Aufheben im Vorbeigehen nur mit dem Skill.
func _auto_pickup(s: GameSession) -> void:
	var st: GameState = s.state
	var me: PlayerState = st.host()
	world.teleport(40.0, 40.0, 0.0)
	await _frames(2)
	me.logs = PackedInt32Array()
	st.progress.piles.add_hand_log(
		HandLogs.code(1, false),
		HandLogs.to_cm(40.5),
		HandLogs.to_cm(40.0),
		LogPiles.ART_HAND,
		st.sim_tick,
		s.defs.progress.haulers
	)
	world.interact.sync_logs(s)
	_c(me.logs.is_empty(), "Auto-Aufheben: ohne Skill bleibt der Stamm liegen")
	st.upgrades["skill_pickup_1"] = true
	world.interact.sync_logs(s)
	_c(not me.logs.is_empty(), "Auto-Aufheben: mit Skill im Vorbeigehen aufgenommen")


## Körper-Anzeige: Stufe und Titel, Ausdauer, Kosten von Sprint und Tragen, Erschöpfungs-Rand.
func _body_hud(s: GameSession, hud: Hud) -> void:
	var me: PlayerState = s.state.host()
	var body: BodyHud = hud.body_hud()
	me.vehicle = ""
	me.sp = -1
	me.exhausted = false
	me.run = true
	me.logs = PackedInt32Array([HandLogs.code(1, false), HandLogs.code(1, false)])
	hud.refresh_body()
	_c(
		body.visible and body.head_text() != "",
		"Körper-HUD: Stufe und Titel (%s)" % body.head_text()
	)
	_c(
		body.cost_text().contains("SP/s"),
		"Körper-HUD: Sprint und Tragen kosten sichtbar (%s)" % body.cost_text()
	)
	_c(body.vignette.strength < 0.01, "Körper-HUD: ausgeruht, kein Rand")
	me.sp = 5000
	me.exhausted = true
	hud.refresh_body()
	await _frames(2)
	_c(body.vignette.strength >= 0.99 and body.vignette.visible, "Körper-HUD: Erschöpfungs-Rand")
	_c(body.cost_text().contains(smoke.tr("BODY_EXHAUSTED")), "Körper-HUD: „Erschöpft“")
	me.exhausted = false
	me.sp = -1
	me.run = false
	me.logs = PackedInt32Array()
	hud.refresh_body()
