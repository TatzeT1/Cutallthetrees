extends GutTest
## Licht der Basis und Upgrade „Leuchtmittel tauschen“ ([BaseLight]): Befehl, Shop-Weg, Spielstand
## ohne Versionssprung, ruhigeres Flackern, Einstellung.

var defs: Defs


func before_all() -> void:
	defs = Defs.load_file()


func _session(capital: float = 1000.0) -> GameSession:
	var st: GameState = GameState.new_game(defs)
	st.capital = capital
	return GameSession.new(defs, st, 5)


func test_price_is_cheap_and_in_data() -> void:
	assert_eq(BaseLight.price(defs), 50.0)
	assert_not_null(defs.progress.shop_item(BaseLight.ITEM_ID))


func test_command_buys_once() -> void:
	var s: GameSession = _session()
	assert_false(BaseLight.owned(s.state))
	var r: CommandResult = s.apply(GameCommand.base_bulb())
	assert_true(r.ok, r.reason)
	assert_true(BaseLight.owned(s.state))
	assert_eq(s.state.capital, 950.0)
	assert_eq(s.apply(GameCommand.base_bulb()).reason, BaseLight.ALREADY_OWNED)
	assert_eq(s.state.capital, 950.0, "kein zweiter Abzug")


func test_command_needs_money() -> void:
	var s: GameSession = _session(10.0)
	assert_eq(s.apply(GameCommand.base_bulb()).reason, BaseRooms.TOO_EXPENSIVE)
	assert_false(BaseLight.owned(s.state))
	assert_eq(s.state.capital, 10.0)


func test_shop_entry_buys_the_same_upgrade() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	var found: bool = false
	for o: ShopCatalog.Offer in ShopCatalog.offers(defs, s.state, me):
		if o.id == BaseLight.ITEM_ID:
			found = true
			assert_true(o.affordable)
			assert_false(o.owned)
	assert_true(found, "Eintrag im Laden")
	assert_eq(ShopCatalog.buy(defs, s.state, me, BaseLight.ITEM_ID), "")
	assert_true(BaseLight.owned(s.state))
	assert_eq(s.state.capital, 950.0)
	assert_true(ShopCatalog.owns(defs, s.state, me, BaseLight.ITEM_ID))
	assert_eq(ShopCatalog.buy(defs, s.state, me, BaseLight.ITEM_ID), ShopCatalog.OWNED)


func test_save_field_only_when_bought() -> void:
	var s: GameSession = _session()
	assert_false(s.state.base.to_dict().has("bulb"), "kein Feld vor dem Kauf")
	s.apply(GameCommand.base_bulb())
	var back: Dictionary = JSON.parse_string(JSON.stringify(s.state.to_dict()))
	var st2: GameState = GameState.from_dict(back)
	assert_true(st2.base.bulb)
	assert_false(BaseState.from_dict({"stage": 1}).bulb, "altes Format lädt ohne Feld")
	assert_false(BaseState.from_dict({"bulb": "ja"}).bulb, "nur echtes true")


func test_fuse_box_sits_on_the_wall_of_the_start_room() -> void:
	var r: Rect2 = BaseLight.fuse_rect(defs.base)
	assert_true(r.has_area())
	var room: Rect2 = BaseRoomsView.room_rect(defs.base.room(defs.base.start_room))
	assert_true(r.end.y <= room.end.y and r.position.y > room.end.y - 1.0, "an der Nordwand")
	assert_true(r.position.x > room.position.x and r.end.x < room.end.x)
	assert_true(BaseLight.near(defs.base, r.get_center() + Vector2(0.0, -2.0)))
	assert_false(BaseLight.near(defs.base, r.get_center() + Vector2(0.0, -20.0)))


func test_prompt_offers_swap_then_status() -> void:
	var s: GameSession = _session()
	var me: PlayerState = s.state.host()
	var c: Vector2 = BaseLight.fuse_rect(defs.base).get_center()
	me.x = c.x
	me.z = c.y - 2.0
	var t: Interaction.Target = Interaction.Target.of(Interaction.Kind.BASE_STATION, 2.0)
	t.id = BaseLight.FUSE_BOX
	t.name_key = "BASE_FUSE_BOX_NAME"
	var p: Interaction.Prompt = Interaction.resolve(defs, s.eco, s.concession(), s.state, me, t)
	assert_eq(p.action, Interaction.Action.BULB_SWAP)
	assert_eq(p.money, 50.0)
	s.apply(GameCommand.base_bulb())
	p = Interaction.resolve(defs, s.eco, s.concession(), s.state, me, t)
	assert_eq(p.action, Interaction.Action.INFO)
	assert_eq(p.status_key, "BASE_FUSE_STATUS_DONE")


func test_look_after_bulb_is_warmer_and_brighter() -> void:
	var c: Color = Color(0.82, 1.0, 0.88)
	var w: Color = BaseLight.tint(c, true)
	assert_gt(w.r, c.r)
	assert_lt(w.b, c.b)
	assert_eq(BaseLight.tint(c, false), c)
	assert_gt(BaseLight.energy(1.6, true), 1.6)
	assert_eq(BaseLight.energy(1.6, false), 1.6)


func test_flicker_is_rare_soft_and_off_after_bulb() -> void:
	var flicker_count: int = 0
	for i: int in 6:
		if BaseLight.lamp_flickers(7, i):
			flicker_count += 1
	assert_eq(flicker_count, 2, "jede dritte Lampe")
	var prev: float = 1.0
	var max_step: float = 0.0
	var dim_frames: int = 0
	for i: int in 4000:
		var t: float = float(i) / 60.0
		var f: float = BaseLight.level(1, t, 3.0, false, true, true)
		max_step = maxf(max_step, absf(f - prev))
		prev = f
		if f < 0.95:
			dim_frames += 1
		assert_eq(BaseLight.level(1, t, 3.0, true, true, true), 1.0, "Leuchtmittel: ruhig")
		assert_eq(BaseLight.level(1, t, 3.0, false, false, true), 1.0, "Einstellung: aus")
		assert_eq(BaseLight.level(1, t, 3.0, false, true, false), 1.0, "nicht flackernde Lampe")
	assert_lt(max_step, 0.03, "weich, kein Strobo")
	assert_lt(dim_frames, 1000, "selten")


func test_setting_roundtrip() -> void:
	var path: String = "user://test_flicker_setting.cfg"
	LightFlickerSetting.enabled = false
	assert_eq(LightFlickerSetting.save_to(path), OK)
	LightFlickerSetting.enabled = true
	assert_false(LightFlickerSetting.load_from(path))
	assert_true(LightFlickerSetting.load_from("user://gibt_es_nicht.cfg"), "Standard: an")
	DirAccess.remove_absolute(path)
