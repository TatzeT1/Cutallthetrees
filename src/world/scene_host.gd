class_name SceneHost
extends Node
## Szenen-Host (Basis-Umbau B7, `docs/PLAN_BASIS.md` 4.1): zeigt je Spieler genau einen Ort, die
## Basis ([BaseWorld]) oder die Welt ([GameWorld]), und wechselt per Warp dazwischen. Die
## Szene ist nur eine Ansicht des Kerns (4.2): Der Ort steht in [member PlayerState.loc], der
## Befehl `travel` ([TravelCommand]) ändert ihn, der Host zieht die Anzeige nach.
##
## Ablauf eines Warps ([method travel]): Befehl senden (abgelehnt = kein Warp, Signal [signal
## refused]); Eingabe sperren; Overlay ([TravelFx]) in [constant FADE_S] einblenden; unter dem
## geschlossenen Bild die Szenen tauschen; mindestens [constant SETTLE_FRAMES] Bilder warten
## (Shader, erste Chunks); ausblenden. Gesamtdauer mindestens [constant WARP_MIN_S].
##
## B14: Der Tunnel ist ein Shader, beim Einblenden der Ankunft baut er die Szene Zelle für Zelle
## auf („Materialisieren“). Dauert das Laden nach dem Tausch länger, läuft der Tunnel einfach
## weiter (kein Ladebalken): Der Host hält das Bild zu, bis [constant CALM_FRAMES] Bilder in Folge
## schneller als [constant CALM_STEP_S] waren, höchstens [constant WARP_MAX_S]. Ton: [constant
## AudioCues.WARP_OUT] beim Start, [constant AudioCues.WARP_IN] beim Aufbau. Beim ersten Start
## wärmt [method begin_prewarm] Shader und Welt unter dem Tunnel vor, damit der erste Warp nicht
## hängt.
##
## Abweichung vom Plan 4.1: Die Welt bleibt als Knoten bestehen und ruht nur ([method
## GameWorld.park]); die Oberfläche (HUD, Bau-Modus, Aufgaben, Ton) hält Verweise auf sie, und ein
## Neuaufbau des Waldes kostete Sekunden. Die Basis wird je Besuch frisch instanziert und beim
## Verlassen freigegeben (klein, ohne Zustand). Kein Doppel-Laden: Es gibt je Ort höchstens
## eine Instanz.
##
## Der Host ist erst nach [method enable] aktiv; Werkzeuge und Tests, die die Spielszene direkt
## instanzieren, bleiben so in der Welt.

## Der angezeigte Ort hat gewechselt ([constant PLACE_BASE] bzw. [constant PLACE_WORLD]).
signal place_changed(place: String)
## Ein Reisewunsch wurde abgelehnt (Grund wie in [TravelCommand], dazu "flight", "busy").
signal refused(reason: String)
## Ein Warp ist zu Ende (Eingabe wieder freigeben).
signal warp_finished
## Die Basis wurde neu aufgebaut (Oberfläche hängt sich an Kartentisch und Werkzeugstand).
signal base_entered(base: BaseWorld)

enum Phase { IDLE, OUT, HOLD, IN, PREWARM }

const PLACE_BASE: String = "base"
const PLACE_WORLD: String = "world"
const BASE_SCENE: PackedScene = preload("res://scenes/base.tscn")
const WARP_MIN_S: float = 2.2
const FADE_S: float = 0.7
const SETTLE_FRAMES: int = 3
## Ruhige Bilder in Folge, bevor der Tunnel aufgeht, und was als ruhig zählt (echter Zeitschritt).
const CALM_FRAMES: int = 5
const CALM_STEP_S: float = 0.05
## Längste Haltezeit des Tunnels bei langsamem Laden (danach geht er trotzdem auf).
const WARP_MAX_S: float = 8.0
## Bilder des Vorwärmens, in denen die Welt unter dem Tunnel gezeichnet wird.
const PREWARM_FRAMES: int = 4
## Längster Zeitschritt, den ein Warp-Bild zählt (nach dem Tausch bleibt das Ausblenden sichtbar).
const MAX_STEP_S: float = 0.1
const ACTION_HOME: String = "go_home"

## Das Vorwärmen lief in diesem Prozess schon.
static var prewarmed: bool = false

var enabled: bool = false
var place: String = PLACE_WORLD
var base: BaseWorld = null
## Reiseziel des Teleporters, am Kartentisch gewählt ("" = aktive Welt); gilt für alle Besuche.
var selected_world: String = ""
## Haltezeit der Taste „Heimkehr“ ([HomeHold]).
var home: HomeHold = HomeHold.new()
## Dauer des letzten Warps in Sekunden (Echtzeit, Messung).
var last_warp_s: float = 0.0
## Dauer des Szenentauschs im letzten Warp in Millisekunden (Messung).
var last_swap_ms: int = 0

var _main: Node = null
var _world: GameWorld = null
var _fx: TravelFx = null
var _phase: Phase = Phase.IDLE
var _t: float = 0.0
var _in_start: float = 0.0
var _settle: int = 0
var _dest_place: String = PLACE_WORLD
var _started_ms: int = 0
var _calm: int = 0


func setup(main: Node, world: GameWorld, fx: TravelFx) -> void:
	_main = main
	_world = world
	_fx = fx


## Schaltet den Host ein und zeigt den Ort aus dem Kern (ohne Warp). Neue Spieler stehen in der
## Basis.
func enable() -> void:
	if enabled:
		return
	enabled = true
	if not GameManager.session_started.is_connected(_on_session_started):
		GameManager.session_started.connect(_on_session_started)
	_show(_wanted_place(), false)


## Schaltet den Host aus: Die Welt wird (falls nötig) wieder gezeigt, der Ort im Kern bleibt.
func disable() -> void:
	if not enabled:
		return
	enabled = false
	_phase = Phase.IDLE
	_fx.clear_warp()
	_fx.set_hold(0.0)
	if GameManager.session_started.is_connected(_on_session_started):
		GameManager.session_started.disconnect(_on_session_started)
	_show(PLACE_WORLD, false)
	warp_finished.emit()


func busy() -> bool:
	return _phase != Phase.IDLE


func in_base() -> bool:
	return place == PLACE_BASE


## Anteil Wald am Ort für die Tonkulisse (in der Basis keiner).
func forest_share() -> float:
	return 0.0 if in_base() else _world.local_forest_share()


## Text-Key des Hinweises in der Basis ("" = keiner).
func base_hint() -> String:
	if base == null:
		return ""
	return "HINT_BASE_TELEPORTER" if base.near_pad() else "HINT_BASE_WALK"


## Reise zum Ziel [param dest] ([constant PlayerState.LOC_BASE] oder Welt-ID). "" = Warp läuft,
## sonst der Ablehnungsgrund (auch als [signal refused]).
func travel(dest: String) -> String:
	if not enabled or not GameManager.is_running():
		return "disabled"
	if busy():
		return "busy"
	if place == PLACE_WORLD:
		if not _world.fleet.on_ground():
			refused.emit("flight")
			return "flight"
		_world.report_body()
	elif base != null:
		base.report_body()
	var r: CommandResult = GameManager.submit(GameCommand.travel(dest))
	if not r.ok:
		refused.emit(r.reason)
		return r.reason
	_dest_place = PLACE_BASE if dest == PlayerState.LOC_BASE else PLACE_WORLD
	_start_warp()
	return ""


## Zurück in die Basis (Taste H, 1 s gehalten, von überall in der Welt).
func go_home() -> String:
	return travel(PlayerState.LOC_BASE)


## Vom Teleporter in die am Kartentisch gewählte Welt (ohne Wahl die aktive).
func go_world() -> String:
	return travel(MapTable.destination(GameManager.session.state, selected_world))


## Reiseziel wählen (Kartentisch); gilt auch für die laufende Basis-Szene.
func select_world(id: String) -> void:
	selected_world = id
	if base != null:
		base.destination = id


func _process(delta: float) -> void:
	if not enabled:
		return
	advance(delta)
	if base != null:
		base.input_enabled = _world.input_enabled and not busy()


## Ein Bild: Warp-Ablauf bzw. Haltetaste. Öffentlich, damit Werkzeuge und Tests die Zeit steuern.
func advance(delta: float) -> void:
	var dt: float = minf(delta, MAX_STEP_S)
	_calm = _calm + 1 if delta < CALM_STEP_S else 0
	match _phase:
		Phase.IDLE:
			_poll_home(dt)
		Phase.OUT:
			_t += dt
			_fx.set_warp(smoothstep(0.0, 1.0, _t / FADE_S), _t)
			if _t >= FADE_S:
				_swap()
				_phase = Phase.HOLD
				_settle = 0
				_calm = 0
		Phase.HOLD:
			_t += dt
			_settle += 1
			_fx.set_warp(1.0, _t)
			var calm_ok: bool = (
				_settle >= SETTLE_FRAMES and (_calm >= CALM_FRAMES or _waited_too_long())
			)
			if _t >= WARP_MIN_S - FADE_S and calm_ok:
				_begin_in()
		Phase.IN:
			_t += dt
			_step_in()
		Phase.PREWARM:
			_t += dt
			_settle += 1
			_fx.set_warp(1.0, _t)
			if _settle == 2:
				_world.unpark()
			elif _settle >= 2 + PREWARM_FRAMES and _calm >= CALM_FRAMES:
				_world.park()
				base.rig.camera().make_current()
				_begin_in()


## Ort für den Bau-Modus: der Raumboden der Basis (null ohne Basis).
func build_space() -> BuildSpace:
	return base.build_space() if base != null else null


## Vorwärmen beim ersten Start in der Basis: Unter dem geschlossenen Tunnel wird die Welt kurz
## gezeichnet (Shader, Chunks, Meshes), dann baut sich die Basis auf. Nur einmal je Prozess;
## false, wenn nichts zu tun ist.
func begin_prewarm() -> bool:
	if not enabled or busy() or prewarmed or place != PLACE_BASE or base == null:
		return false
	prewarmed = true
	_phase = Phase.PREWARM
	_t = 0.0
	_settle = 0
	_calm = 0
	_started_ms = Time.get_ticks_msec()
	_world.input_enabled = false
	base.input_enabled = false
	_fx.set_warp(1.0, 0.0)
	return true


## Dauert der Warp (Echtzeit) länger als [constant WARP_MAX_S]?
func _waited_too_long() -> bool:
	return Time.get_ticks_msec() - _started_ms >= int(WARP_MAX_S * 1000.0)


func _begin_in() -> void:
	_phase = Phase.IN
	_in_start = _t
	AudioManager.play(AudioCues.WARP_IN)


func _step_in() -> void:
	var k: float = clampf((_t - _in_start) / FADE_S, 0.0, 1.0)
	_fx.set_warp(1.0, _t, smoothstep(0.0, 1.0, k))
	if k >= 1.0:
		_finish()


## Zeit seit Warp-Beginn in Sekunden (Werkzeuge, Tests).
func warp_progress() -> float:
	return _t


func _poll_home(dt: float) -> void:
	var can: bool = (
		place == PLACE_WORLD
		and _world.input_enabled
		and InputMap.has_action(ACTION_HOME)
		and GameManager.is_running()
	)
	var pressed: bool = can and Input.is_action_pressed(ACTION_HOME)
	if home.step(pressed, dt):
		home.reset()
		go_home()
	_fx.set_hold(home.progress() if pressed else 0.0)


func _start_warp() -> void:
	_phase = Phase.OUT
	_t = 0.0
	_settle = 0
	_started_ms = Time.get_ticks_msec()
	home.reset()
	_fx.set_hold(0.0)
	_world.input_enabled = false
	if base != null:
		base.input_enabled = false
	_fx.set_warp(0.0, 0.0)
	AudioManager.play(AudioCues.WARP_OUT)


func _swap() -> void:
	var t0: int = Time.get_ticks_msec()
	_show(_dest_place, true)
	last_swap_ms = Time.get_ticks_msec() - t0


func _finish() -> void:
	_phase = Phase.IDLE
	_t = 0.0
	last_warp_s = (Time.get_ticks_msec() - _started_ms) / 1000.0
	_fx.clear_warp()
	warp_finished.emit()


func _me() -> PlayerState:
	if not GameManager.is_running():
		return null
	var st: GameState = GameManager.session.state
	return st.player(GameManager.local_player())


func _wanted_place() -> String:
	var me: PlayerState = _me()
	return PLACE_BASE if me == null or me.in_base() else PLACE_WORLD


func _on_session_started(_offline: Simulation.OfflineResult) -> void:
	if enabled and not busy():
		_show(_wanted_place(), false)


## Zeigt den Ort [param p]. [param arrived]: Ankunft per Warp (Basis: Platz vor dem Feld).
func _show(p: String, arrived: bool) -> void:
	if p == PLACE_BASE:
		if base == null:
			base = BASE_SCENE.instantiate() as BaseWorld
			base.destination = selected_world
			base.pad_triggered.connect(_on_pad_triggered)
			add_child(base)
			base_entered.emit(base)
		_world.park()
		base.enter(_me(), arrived)
	else:
		var from_base: bool = base != null
		if from_base:
			base.leave()
			remove_child(base)
			base.queue_free()
			base = null
		if from_base or _world.parked:
			_world.unpark()
	var changed: bool = place != p
	place = p
	if changed:
		place_changed.emit(p)


func _on_pad_triggered() -> void:
	if not busy():
		go_world()
