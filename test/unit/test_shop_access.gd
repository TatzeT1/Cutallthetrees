extends GutTest
## M5.10 Teil B3: Zugang zu Laden und Skilltree ([ShopAccess]): Tab-Menü erst ab P1 bezahlbar,
## Käufe nur am Tresen, mit Bestell-Hotline (Aufschlag) oder am Mobilen Verkaufsstand, Skill
## „Automatisch aufheben“, Spielstand-Rundlauf.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session() -> GameSession:
	var st: GameState = GameState.new_game(defs)
	return GameSession.new(defs, st, 5)


func _at_counter(s: GameSession) -> void:
	var c: Vector2 = defs.progress.shop_access.counter
	s.state.host().x = c.x
	s.state.host().z = c.y


# --- Daten -----------------------------------------------------------------------------------


func test_shop_access_data_and_counter_in_front_of_shop() -> void:
	var a: DefsProgress.ShopAccessDef = defs.progress.shop_access
	assert_gt(a.radius, 0.0)
	assert_almost_eq(a.counter.distance_to(a.site), 1.75, 1e-4, "Kundenplatz 1,75 m vor der Mitte")
	var to_origin: Vector2 = (Vector2.ZERO - a.site).normalized()
	var front: Vector2 = (a.counter - a.site).normalized()
	assert_gt(front.dot(to_origin), 0.9, "der Tresen zeigt zum Spawn")
	assert_lt(a.site.length(), 8.0, "Laden steht in der Start-Lichtung")


func test_new_nodes_exist_with_gates() -> void:
	var s: GameSession = _session()
	for id: String in ["order_hotline", "mobile_stand", "skill_pickup_1"]:
		assert_true(s.tree.has_node(id), "Knoten %s im Skilltree" % id)
	var hot: SkillTree.SkillNode = s.tree.node("order_hotline")
	assert_eq(hot.path, "logistics")
	var stand_up: Defs.UpgradeDef = null
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.id == "mobile_stand":
			stand_up = u
	assert_eq(stand_up.req, "order_hotline", "Stand setzt die Hotline voraus")
	for u: Defs.UpgradeDef in defs.upgrades:
		if u.id == "skill_pickup_1":
			assert_eq(u.req, "skill_carry_1")
			assert_eq(u.effects[0].type, DefsProgress.FX_AUTO_PICKUP)


# --- Skilltree erst ab P1 bezahlbar ------------------------------------------------------------


func test_tree_locked_until_p1_affordable_and_stays_unlocked() -> void:
	var s: GameSession = _session()
	assert_false(s.state.progress.tree_unlocked, "am Anfang gesperrt")
	s.state.capital = 199.0
	s.advance(0.2)
	assert_false(s.state.progress.tree_unlocked, "199 $: P1 (200 $) noch nicht bezahlbar")
	s.state.capital = 200.0
	s.advance(0.2)
	assert_true(s.state.progress.tree_unlocked, "200 $: Skilltree frei")
	var notice: bool = false
	for i: int in 8:
		if s.ticker.next_key(i) == "TICKER_TREE_UNLOCK":
			notice = true
	assert_true(notice or s.ticker.pending() > 0, "Konzern-Meldung beim Freischalten")
	s.state.capital = 0.0
	s.advance(0.2)
	assert_true(s.state.progress.tree_unlocked, "bleibt frei, auch wenn das Geld weg ist")


func test_unlock_roundtrip_in_save() -> void:
	var s: GameSession = _session()
	s.state.progress.tree_unlocked = true
	s.state.progress.stand_cm = PackedInt32Array([1250, -340])
	var raw: Dictionary = JSON.parse_string(JSON.stringify(s.state.to_dict())) as Dictionary
	var back: GameState = GameState.from_dict(raw)
	assert_true(back.progress.tree_unlocked)
	assert_eq(back.progress.stand_cm, PackedInt32Array([1250, -340]))
	assert_eq(back.digest(), s.state.digest(), "Digest bleibt")


# --- Käufe nur am Tresen -----------------------------------------------------------------------


func test_buy_only_at_counter() -> void:
	var s: GameSession = _session()
	s.state.capital = 100.0
	var item: String = defs.tools[1].id
	var far: CommandResult = s.apply(GameCommand.shop_buy(item))
	assert_false(far.ok, "am Spawn kein Einkauf")
	assert_eq(far.reason, ShopAccess.NO_ACCESS)
	_at_counter(s)
	assert_true(s.apply(GameCommand.shop_buy(item)).ok, "am Tresen geht es")


func test_hotline_buys_remotely_with_markup() -> void:
	var s: GameSession = _session()
	var item: String = defs.tools[1].id
	var price: float = ShopCatalog.price(defs, s.state, item)
	s.state.capital = price * 1.05
	assert_false(s.apply(GameCommand.shop_buy(item)).ok, "ohne Hotline nichts")
	s.state.upgrades["order_hotline"] = true
	assert_eq(ShopAccess.mode(defs, s.state, s.state.host()), ShopAccess.Mode.HOTLINE)
	var r: CommandResult = s.apply(GameCommand.shop_buy(item))
	assert_false(r.ok, "Aufschlag wird mitgerechnet: 105 % reichen nicht")
	assert_eq(r.reason, ShopCatalog.NO_MONEY)
	s.state.capital = price * 1.2
	var cap_before: float = s.state.capital
	assert_true(s.apply(GameCommand.shop_buy(item)).ok)
	var m: float = defs.progress.shop_access.hotline_markup
	assert_almost_eq(cap_before - s.state.capital, price * (1.0 + m), 1e-6, "Preis plus Aufschlag")
	# Am Tresen kein Aufschlag.
	var s2: GameSession = _session()
	s2.state.upgrades["order_hotline"] = true
	_at_counter(s2)
	s2.state.capital = price
	assert_true(s2.apply(GameCommand.shop_buy(item)).ok, "am Tresen ohne Aufschlag")
	assert_almost_eq(s2.state.capital, 0.0, 1e-6)


func test_offers_show_markup() -> void:
	var s: GameSession = _session()
	var plain: Array[ShopCatalog.Offer] = ShopCatalog.offers(defs, s.state, s.state.host())
	var marked: Array[ShopCatalog.Offer] = ShopCatalog.offers(defs, s.state, s.state.host(), 0.1)
	assert_almost_eq(marked[0].cost, plain[0].cost * 1.1, 1e-6)


# --- Mobiler Verkaufsstand ---------------------------------------------------------------------


## Ein freier Fleck (keine Sperrfläche im Umkreis von 6 m), von dem aus 2 m und 12 m Abstand
## ebenfalls frei sind.
func _free_spot() -> Vector2:
	for i: int in 400:
		var p: Vector2 = Vector2(
			200.0 + float(i % 20) * 30.0, -300.0 - float(floori(i / 20.0)) * 30.0
		)
		if not SiteKeepout.blocked(p.x, p.y, 8.0):
			return p
	return Vector2.INF


func test_mobile_stand_needs_skill_and_acts_like_the_shop() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	var spot: Vector2 = _free_spot()
	assert_true(spot.is_finite(), "freier Fleck gefunden")
	me.x = spot.x
	me.z = spot.y
	assert_eq(s.apply(GameCommand.place_stand(spot.x + 2.0, spot.y)).reason, ShopAccess.NO_SKILL)
	s.state.upgrades["order_hotline"] = true
	s.state.upgrades["mobile_stand"] = true
	assert_eq(s.apply(GameCommand.place_stand(spot.x + 50.0, spot.y)).reason, ShopAccess.TOO_FAR)
	assert_true(s.apply(GameCommand.place_stand(spot.x + 2.0, spot.y)).ok, "Stand aufgestellt")
	assert_eq(ShopAccess.mode(defs, s.state, me), ShopAccess.Mode.STAND)
	var item: String = defs.tools[1].id
	var price: float = ShopCatalog.price(defs, s.state, item)
	s.state.capital = price
	assert_true(s.apply(GameCommand.shop_buy(item)).ok, "am Stand ohne Aufschlag")
	assert_almost_eq(s.state.capital, 0.0, 1e-6)
	# Wegbewegen: Hotline (mit Aufschlag) statt Stand.
	me.x = spot.x + 40.0
	assert_eq(ShopAccess.mode(defs, s.state, me), ShopAccess.Mode.HOTLINE)
	# Versetzen ersetzt den alten Stand.
	me.x = spot.x + 6.0
	assert_true(s.apply(GameCommand.place_stand(spot.x + 8.0, spot.y)).ok)
	assert_eq(s.state.progress.stand_cm[0], roundi((spot.x + 8.0) * 100.0))


func test_stand_not_in_keepout() -> void:
	var s: GameSession = _session()
	s.state.upgrades["mobile_stand"] = true
	s.state.host().x = 0.0
	s.state.host().z = 0.0
	# Innerhalb des Büros (Grundriss aus SiteKeepout).
	var r: CommandResult = s.apply(GameCommand.place_stand(-6.0, -14.0))
	assert_false(r.ok)
	assert_true(r.reason == ShopAccess.BLOCKED or r.reason == ShopAccess.TOO_FAR)


# --- Auto-Pickup als Skill ---------------------------------------------------------------------


func test_auto_pickup_is_a_skill() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	assert_eq(Character.base_mods(defs, s.state, me).f(DefsProgress.FX_AUTO_PICKUP), 0.0)
	s.state.upgrades["skill_pickup_1"] = true
	assert_gt(Character.base_mods(defs, s.state, me).f(DefsProgress.FX_AUTO_PICKUP), 0.0)
