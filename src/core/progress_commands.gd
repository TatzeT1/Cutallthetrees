class_name ProgressCommands
extends RefCounted
## Befehle des Fortschritts (M5.8 Teil B1, `docs/FORTSCHRITT.md` 9.2): `shop_buy`, `shop_sell`,
## `consume`, `gym`. Ausgelagert aus [GameSession] (Dateigrenze, Muster wie [StrikeCommand]).
## Ereignisse kommen als [Typ, Nutzlast] in [param events] zurück; die Partie meldet sie danach.
##
## Prüfungen im Host: Vorgänger, Geld, Inventargrenze ([ShopCatalog]); Inventar und Stehen
## ([Character]); Gym-Abo und freies Gerät. Käufe gehen nur am Tresen, am Mobilen Verkaufsstand
## oder per Bestell-Hotline mit Aufschlag ([ShopAccess], M5.10 B3). Der Verkauf der Ladung
## (`shop_sell`) prüft den Abstand zum Holzankauf (wie `hand_drop` am Händler).


static func run(
	s: GameSession,
	type: String,
	cmd: Dictionary,
	p: PlayerState,
	r: CommandResult,
	events: Array[Array]
) -> void:
	var state: GameState = s.state
	var defs: Defs = s.defs
	if s.is_finished():
		r.reason = CommandResult.FINISHED
		return
	match type:
		GameCommand.TOOL_EQUIP:
			r.reason = ToolKit.equip_id(defs, state, GameCommand.arg_str(cmd, "tool"))
		GameCommand.SHOP_BUY:
			var item: String = GameCommand.arg_str(cmd, "item")
			var qty: int = clampi(GameCommand.arg_int(cmd, "qty", 1), 1, ShopCatalog.MAX_QTY)
			var cost: float = state.capital
			var access: ShopAccess.Mode = ShopAccess.mode(defs, state, p)
			var markup: float = ShopAccess.markup(defs, access)
			if access == ShopAccess.Mode.NONE:
				r.reason = ShopAccess.NO_ACCESS
			elif (
				markup > 0.0
				and ShopCatalog.price(defs, state, item) * qty * (1.0 + markup) > state.capital
			):
				r.reason = ShopCatalog.NO_MONEY
			else:
				r.reason = ShopCatalog.buy(defs, state, p, item, qty)
			if r.reason == "":
				# Lieferaufschlag der Bestell-Hotline (vorab geprüft: das Geld reicht).
				state.capital -= (cost - state.capital) * markup
				Fleet.ensure_instances(defs, state)
				var what: String = ShopCatalog.category(defs, item) + ":" + item
				r.data = {"what": what, "amount": qty, "cost": cost - state.capital}
				events.append([GameEvent.PURCHASED, {"player": p.id, "what": what, "amount": qty}])
		GameCommand.SHOP_SELL:
			var sell: Dictionary = GameCommand.hand_drop(HandLogs.WHERE_TRADER)
			# Fabrik F3: Waren der Trage zahlen zuerst (E beim Händler verkauft alles).
			var goods: Dictionary = FactoryCarry.sell(s, p)
			r.reason = HandLogCommands.run(
				defs, s.eco, s.concession(), state, GameCommand.HAND_DROP, sell, p, r.data
			)
			if not goods.is_empty():
				if r.reason == HandLogs.NOTHING:
					r.reason = ""
					r.data = {"what": "sell", "count": 0, "earned": 0.0, "carried": p.logs.size()}
				if r.reason == "":
					r.data["count"] = (r.data.get("count", 0) as int) + (goods["count"] as int)
					r.data["earned"] = (
						(r.data.get("earned", 0.0) as float) + (goods["earned"] as float)
					)
			if r.reason == "":
				events.append([GameEvent.HAND_LOGS, r.data.merged({"player": p.id})])
		GameCommand.PLACE_STAND:
			r.reason = ShopAccess.place_stand(
				defs, state, p, GameCommand.arg_coord(cmd, "x"), GameCommand.arg_coord(cmd, "z")
			)
		GameCommand.CONSUME:
			var item: String = GameCommand.arg_str(cmd, "item")
			var standing: bool = state.sim_tick > p.move_tick + Character.MOVE_TICKS
			r.reason = Character.consume(defs, state, p, item, standing)
			if r.reason == "":
				events.append(
					[GameEvent.CHARACTER, {"player": p.id, "what": "consume", "item": item}]
				)
		GameCommand.GYM:
			var device: String = GameCommand.arg_str(cmd, "device")
			var on: bool = GameCommand.arg_bool(cmd, "on")
			r.reason = Character.set_gym(defs, state, p, device, on)
			if r.reason == "":
				var what: String = "gym" if on else "gym_stop"
				events.append([GameEvent.CHARACTER, {"player": p.id, "what": what, "item": device}])
		GameCommand.GYM_RESULT:
			var gdev: String = GameCommand.arg_str(cmd, "device")
			var grades: PackedInt32Array = GymTraining.decode(GameCommand.arg_str(cmd, "grades"))
			var res: Dictionary = {}
			r.reason = Character.gym_result(defs, state, p, gdev, grades, res)
			if r.reason == "":
				r.data.merge(res)
				var ev: Dictionary = {"player": p.id, "what": "gym_round", "item": gdev}
				events.append([GameEvent.CHARACTER, ev.merged(res)])
	r.ok = r.reason == ""
