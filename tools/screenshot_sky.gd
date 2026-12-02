class_name ScreenshotSky
extends RefCounted
## Screenshot-Zustände für Tageszeit und Wetter (M5.13 Punkt 4), ausgelagert aus
## `tools/screenshot.gd` (Dateigrenze). Argument `--sky=<zeit>[,<wetter>]`:
## - Zeit: `morgen`, `mittag`, `abend`, `nacht` (Sonnenphase 0,30 / 0,50 / 0,735 / 0,00),
## - Wetter: `klar`, `regen`, `gewitter` (Blitz steht im Moment des Einschlags, Richtung = Blick),
##   `nebel` (klar mit Morgennebel).
## (Dazu `play_to_end`, ausgelagert aus screenshot.gd wegen der Dateigrenze: Partie mit der echten
## Simulation zu Ende spielen, `--finish`.)
## Ohne `--sky` steht jede Aufnahme auf klarem Mittag ohne Nebel – wie vor M5.13, damit die älteren
## Zustände vergleichbar bleiben (ein neues Spiel beginnt sonst am Morgen).

const TIMES: Dictionary[String, float] = {
	"morgen": 0.3, "mittag": 0.5, "abend": 0.735, "nacht": 0.0
}
const WEATHER: Dictionary[String, int] = {"klar": 0, "nebel": 0, "regen": 1, "gewitter": 2}
## Blitz-Zeit (s) im Bild: auf dem Höhepunkt des ersten Pulses.
const FLASH_AT_S: float = 0.06
const STRIKE_DIST_M: float = 700.0

static var spec: String = ""


static func reset() -> void:
	spec = ""


## Liest `--sky=…`; true, wenn [param arg] das Argument war.
static func parse(arg: String) -> bool:
	if not arg.begins_with("--sky="):
		return false
	spec = arg.substr(6)
	return true


static func _time() -> float:
	var t: String = spec.get_slice(",", 0) if spec != "" else "mittag"
	return TIMES.get(t, 0.5)


static func _weather() -> String:
	return spec.get_slice(",", 1) if spec.contains(",") else "klar"


## Zeit und Wetter in den Spielstand der Partie schreiben (vor dem Aufbau der Szene).
static func apply(st: GameState, defs: Defs) -> void:
	var sk: DefsSky.SkyDef = defs.sky
	SkyCycle.set_phase(sk, st.sky, SkyCycle.phase_at_solar(sk, _time()))
	var w: String = _weather()
	var kind: int = WEATHER.get(w, 0)
	SkyCycle.force_weather(sk, st.sky, kind)
	SkyCycle.force_mist(st.sky, w == "nebel")
	if w == "gewitter":
		st.sky.strike_seq = maxi(st.sky.strike_seq, 1)
		st.sky.strike_age = 1
		st.sky.strike_dist = roundi(STRIKE_DIST_M)


## Szene einrichten: Blitz festhalten, Regen sofort in voller Stärke, Blitzrichtung in den Blick.
static func setup_view(world: GameWorld) -> void:
	if world == null or world.sky_view == null:
		return
	world.sky_view.snap = true
	if _weather() == "gewitter":
		world.sky_view.flash_hold = FLASH_AT_S
		var s: GameState = GameManager.session.state
		s.sky.strike_az = posmod(roundi(-rad_to_deg(world.rig.yaw)), 360)
