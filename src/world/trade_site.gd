class_name TradeSite
extends Node3D
## Holzhandel am Spawn (M5.10 Teil B3, `docs/FORTSCHRITT.md` 5): der Laden „Holzhandel & Bedarf
## Gebr. Ast“ (`assets/models/merchant/merchant_shop.glb`, offener Verkaufsstand mit Tresen) mit
## Händler-Figur, die Figur am Holzankauf (Waage, [HandLogView]) und der Mobile Verkaufsstand
## (Skill). Beide Händler sind dieselbe Figur (`merchant.glb`, die Brüder Ast) mit Actions
## wave, point_at_goods, count_money, thumbs_up, shrug (Laden) bzw. take_logs und count_money
## (Ankauf).
##
## Hängt als Kind am [HandLogView]-Wurzelknoten: Kinder tragen Weltkoordinaten relativ zum
## Weltursprung. Liest den Spielstand nur; Befehle laufen über [method GameManager.submit]
## (`place_stand`).

const SHOP_MODEL: String = "res://assets/models/merchant/merchant_shop.glb"
const FIGURE_MODEL: String = "res://assets/models/merchant/merchant.glb"
## Halbe Ausdehnung des Ladens für den Blickstrahl (m; Hüllquader des Modells).
const SHOP_HALF: Vector3 = Vector3(2.55, 1.76, 1.85)
## Händlerplatz im Laden (Modell-Koordinaten, Godot) und am Holzankauf.
const MERCHANT_SPOT: Vector3 = Vector3(0.45, 0.08, 0.15)
const BUYER_SPOT: Vector3 = Vector3(0.0, 0.0, 0.3)
## Wände des Ladens: Mitte x, z und halbe Kante x, z (Modell-Koordinaten, `col_*` des Manifests).
const SHOP_COLS: Array[Array] = [
	[0.0, -0.67, 2.46, 0.4],
	[0.0, 1.8, 2.46, 0.06],
	[-2.4, 0.715, 0.06, 1.085],
	[2.4, 0.715, 0.06, 1.085],
	[-0.7, 1.55, 1.4, 0.2],
	[-1.7, -1.35, 0.5, 0.3],
	[1.85, -1.3, 0.25, 0.22],
]
## Mobiler Stand: halbe Ausdehnung (Breite, Höhe, Tiefe) für den Blickstrahl.
const STAND_HALF: Vector3 = Vector3(1.0, 1.1, 0.6)
## Der Händler winkt ab dieser Nähe (m) und erst nach so vielen Sekunden wieder.
const WAVE_RANGE: float = 14.0
const WAVE_COOLDOWN_S: float = 40.0
const REFRESH_S: float = 0.4
## So weit vor dem Spieler steht der neu aufgestellte Stand (m).
const PLACE_DIST: float = 2.6

var terrain: Terrain = null
var shop: Node3D = null
var shop_figure: Node3D = null
var buyer_figure: Node3D = null
var stand: Node3D = null
## Wie oft der Händler gewinkt hat bzw. Geld gezählt wurde (Tests, Screenshots).
var waves: int = 0
var counts: int = 0

var _world: GameWorld = null
var _defs: Defs = null
var _wave_cd: float = 0.0
var _refresh: float = 0.0
var _stand_cm: PackedInt32Array = []
var _queue: Dictionary[Node3D, Array] = {}


func setup(p_world: GameWorld, p_defs: Defs, p_terrain: Terrain, p_stand: Node3D) -> void:
	name = "TradeSite"
	_world = p_world
	_defs = p_defs
	terrain = p_terrain
	if p_defs == null or not p_defs.progress.enabled:
		return
	var a: DefsProgress.ShopAccessDef = p_defs.progress.shop_access
	if ResourceLoader.exists(SHOP_MODEL):
		shop = (load(SHOP_MODEL) as PackedScene).instantiate() as Node3D
		shop.name = "Shop"
		AssetMeshes.toonify(shop)
		shop.position = Vector3(a.site.x, _y(a.site.x, a.site.y), a.site.y)
		shop.rotation.y = a.yaw
		add_child(shop)
		_idle(shop)
		shop_figure = _make_figure("ShopMerchant", shop, MERCHANT_SPOT)
	if p_stand != null:
		buyer_figure = _make_figure("BuyerMerchant", p_stand, BUYER_SPOT)
	GameManager.hand_logs_changed.connect(_on_hand_logs)


func _process(delta: float) -> void:
	_wave_cd = maxf(_wave_cd - delta, 0.0)
	_refresh -= delta
	if _refresh > 0.0 or not GameManager.is_running():
		return
	_refresh = REFRESH_S
	_sync_stand()
	if shop_figure != null and _wave_cd <= 0.0 and _world != null:
		var pw: PackedFloat64Array = _world.player_world()
		var a: DefsProgress.ShopAccessDef = _defs.progress.shop_access
		if Vector2(pw[0], pw[1]).distance_to(a.site) <= WAVE_RANGE:
			wave()


func _unhandled_input(event: InputEvent) -> void:
	if (
		InputMap.has_action("place_stand")
		and event.is_action_pressed("place_stand", false, true)
		and _world != null
		and _world.input_enabled
		and GameManager.is_running()
		and place_stand_here()
	):
		get_viewport().set_input_as_handled()


## Taste K: Mobilen Verkaufsstand 2,6 m vor dem Spieler aufstellen (Befehl `place_stand`).
## false ohne Skill oder wenn die Stelle nicht geht (dann kommt eine Meldung).
func place_stand_here() -> bool:
	var s: GameSession = GameManager.session
	var me: PlayerState = s.state.player(GameManager.local_player())
	if me == null or s.is_finished() or me.vehicle != "":
		return false
	if Character.base_mods(s.defs, s.state, me).f(DefsProgress.FX_MOBILE_STAND) <= 0.0:
		return false
	_world.report_body()
	var f: Vector3 = _world.rig.forward()
	var dir: Vector2 = (
		Vector2(f.x, f.z).normalized() if Vector2(f.x, f.z).length() > 0.01 else Vector2(0.0, -1.0)
	)
	var pw: PackedFloat64Array = _world.player_world()
	var at: Vector2 = Vector2(pw[0], pw[1]) + dir * PLACE_DIST
	var r: CommandResult = GameManager.submit(GameCommand.place_stand(at.x, at.y))
	if not r.ok:
		_world.interact.notice.emit("INTERACT_STAND_FAIL")
		return false
	_world.interact.notice.emit("INTERACT_STAND_PLACED")
	sync_now()
	return true


# --- Händler-Figuren -------------------------------------------------------------------------


func _make_figure(node_name: String, parent: Node3D, spot: Vector3) -> Node3D:
	if not ResourceLoader.exists(FIGURE_MODEL):
		return null
	var f: Node3D = (load(FIGURE_MODEL) as PackedScene).instantiate() as Node3D
	f.name = node_name
	AssetMeshes.toonify(f)
	f.position = spot
	parent.add_child(f)
	var ap: AnimationPlayer = VehicleModels.player_of(f)
	if ap != null:
		for a: StringName in ap.get_animation_list():
			var loops: bool = a == &"idle" or a == &"sleep_standing"
			ap.get_animation(a).loop_mode = Animation.LOOP_LINEAR if loops else Animation.LOOP_NONE
		ap.animation_finished.connect(_on_figure_done.bind(f))
		_idle(f)
	return f


func _idle(n: Node3D) -> void:
	var ap: AnimationPlayer = VehicleModels.player_of(n)
	if ap != null and ap.has_animation("idle"):
		ap.play("idle")


## Eine Action der Figur [param f] abspielen; danach die Folge [param then], zuletzt „idle“.
func act(f: Node3D, action: String, then: Array = []) -> bool:
	var ap: AnimationPlayer = VehicleModels.player_of(f) if f != null else null
	if ap == null or not ap.has_animation(action):
		return false
	_queue[f] = then
	ap.play(action)
	ap.seek(0.0, true)
	return true


## Aktuelle Action der Figur (Tests, Screenshots; "" = keine).
func action_of(f: Node3D) -> String:
	var ap: AnimationPlayer = VehicleModels.player_of(f) if f != null else null
	return String(ap.current_animation) if ap != null else ""


## Die Figur an Action [param action] bei Anteil [param phase] (0..1) anhalten (Screenshots).
func hold(f: Node3D, action: String, phase: float) -> void:
	_wave_cd = WAVE_COOLDOWN_S * 1000.0
	if not act(f, action):
		return
	var ap: AnimationPlayer = VehicleModels.player_of(f)
	ap.seek(clampf(phase, 0.0, 1.0) * ap.current_animation_length, true)
	ap.pause()


func _on_figure_done(_anim: StringName, f: Node3D) -> void:
	var next: Array = _queue.get(f, [])
	if not next.is_empty():
		act(f, str(next[0]), next.slice(1))
		return
	_idle(f)


## Der Händler im Laden winkt (Annäherung) und zeigt dann auf die Ware.
func wave() -> void:
	_wave_cd = WAVE_COOLDOWN_S
	if act(shop_figure, "wave", ["point_at_goods"]):
		waves += 1


## Ergebnis eines Kaufversuchs im Shop-Fenster: Geld zählen und Daumen hoch bzw. Achselzucken.
func on_shop_result(ok: bool) -> void:
	if ok:
		counts += 1
		act(shop_figure, "count_money", ["thumbs_up"])
	else:
		act(shop_figure, "shrug")


## Verkauf am Holzankauf: Händler nimmt die Stämme, zählt das Geld.
func _on_hand_logs(e: Dictionary) -> void:
	if GameEvent.text(e, "what") != "sell":
		return
	counts += 1
	act(buyer_figure, "take_logs", ["count_money"])


# --- Blick, Kollision --------------------------------------------------------------------------


## Nächster Treffer des Blickstrahls (global) auf den Laden bzw. Mobilen Stand; null ohne Treffer.
func target_at(from: Vector3, dir: Vector3) -> Interaction.Target:
	var lf: Vector3 = to_local(from)
	var best: Interaction.Target = null
	if shop != null:
		var a: DefsProgress.ShopAccessDef = _defs.progress.shop_access
		var base: Vector3 = Vector3(a.site.x, _y(a.site.x, a.site.y), a.site.y)
		var t: float = Interaction.ray_box(lf, dir, base, SHOP_HALF, a.yaw)
		if t >= 0.0:
			best = Interaction.Target.of(Interaction.Kind.SHOP, t, a.site)
			best.id = "shop"
			best.name_key = "MERCHANT_TITLE"
	if stand != null:
		var sp: Vector2 = ShopAccess.stand_pos(GameManager.session.state)
		var base_s: Vector3 = Vector3(sp.x, _y(sp.x, sp.y), sp.y)
		var ts: float = Interaction.ray_box(lf, dir, base_s, STAND_HALF, stand_yaw(sp))
		if ts >= 0.0 and (best == null or ts < best.distance):
			best = Interaction.Target.of(Interaction.Kind.SHOP, ts, sp)
			best.id = "stand"
			best.name_key = "SHOP_STAND_NAME"
	return best


## Drehung des Mobilen Stands am Ort [param at]: die Front zeigt zum Basislager.
static func stand_yaw(at: Vector2) -> float:
	var d: Vector2 = -at
	return atan2(-d.x, -d.y) if d.length() > 0.1 else 0.0


## Kollision (Weltkoordinaten, [WallBoxes]): Wände des Ladens und der Mobile Stand.
func walls() -> PackedFloat32Array:
	var out: PackedFloat32Array = []
	if shop != null:
		var a: DefsProgress.ShopAccessDef = _defs.progress.shop_access
		var c: float = cos(a.yaw)
		var s: float = sin(a.yaw)
		for e: Array in SHOP_COLS:
			var lx: float = e[0]
			var lz: float = e[1]
			var hx: float = e[2]
			var hz: float = e[3]
			var wx: float = a.site.x + lx * c + lz * s
			var wz: float = a.site.y - lx * s + lz * c
			WallBoxes.add(out, wx, wz, hx, hz, a.yaw)
	if stand != null:
		var sp: Vector2 = ShopAccess.stand_pos(GameManager.session.state)
		WallBoxes.add(out, sp.x, sp.y, STAND_HALF.x, 0.35, stand_yaw(sp))
	return out


# --- Mobiler Verkaufsstand -------------------------------------------------------------------


func _sync_stand() -> void:
	var cm: PackedInt32Array = GameManager.session.state.progress.stand_cm
	if cm == _stand_cm:
		return
	_stand_cm = cm.duplicate()
	if stand != null:
		stand.queue_free()
		stand = null
	if cm.size() != 2:
		return
	var sp: Vector2 = ShopAccess.stand_pos(GameManager.session.state)
	stand = StandModel.build()
	stand.position = Vector3(sp.x, _y(sp.x, sp.y), sp.y)
	stand.rotation.y = stand_yaw(sp)
	add_child(stand)


## Sofort nachführen (Tests, Screenshots).
func sync_now() -> void:
	_stand_cm = PackedInt32Array([-1])
	_sync_stand()


func _y(wx: float, wz: float) -> float:
	return terrain.height(wx, wz) if terrain != null else 0.0
