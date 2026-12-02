class_name ScreenshotPause
extends RefCounted
## Screenshot-Zustände „Bier und Zigaretten sichtbar“ (M6 Teil 1), gereicht über
## `--hand=pause:<art>` an [ScreenshotHand]:
## - `beer`         Bier: Flasche gekippt, Trinken (1,7 s),
## - `beer_open`    Flasche mit offenem Bügel auf dem Weg zum Mund (0,6 s),
## - `beer_drop`    die leere Flasche fällt aus der Hand (3,0 s),
## - `cig`          Zigarette im Zug, Glut hell (0,95 s),
## - `cig_smoke`    Ausatmen, Rauch vor dem Bild (2,0 s),
## - `cig_wisp`     Hand unten, Rauchfaden aus der Glut (1,9 s),
## - `flask`        Flachmann gekippt (1,3 s),
## - `sway`         Nebenwirkung nach Bier und Flachmann (Farbstich, Unschärfe, Schwanken),
## - `haze`         Dunst nach der Zigarette.
## Die Animation wird auf die Zeit gespult und angehalten ([method ConsumeView.seek]).

## art → [Gegenstand, Zeit (s)]
const SHOTS: Dictionary[String, Array] = {
	"beer": ["beer", 1.7],
	"beer_open": ["beer", 0.6],
	"beer_drop": ["beer", 3.0],
	"cig": ["cig", 0.95],
	"cig_smoke": ["cig", 2.0],
	"cig_wisp": ["cig", 1.9],
	"flask": ["flask", 1.3],
}


## Spielstand vor dem Start: Buffs für die Effekt-Zustände.
static func prepare_state(arg: String, st: GameState) -> void:
	var me: PlayerState = st.host()
	var until: int = st.sim_tick + 6000
	if arg == "sway":
		Character.add_buff(GameManager.defs, me, "beer", st.sim_tick, until)
		Character.add_buff(GameManager.defs, me, "flask_after", st.sim_tick, until)
		Character.add_buff(GameManager.defs, me, "residual", st.sim_tick, until)
	elif arg == "haze":
		Character.add_buff(GameManager.defs, me, "smoke", st.sim_tick, until)
		Character.add_buff(GameManager.defs, me, "lung", st.sim_tick, until)


static func setup(arg: String, world: GameWorld) -> bool:
	ConsumeOverlay.instant = true
	if arg == "sway" or arg == "haze":
		world.sync(true)
		var me: PlayerState = GameManager.session.state.player(GameManager.local_player())
		var tick: int = GameManager.session.state.sim_tick
		var look: ConsumeFx.Look = ConsumeFx.look(me, tick, 1.0)
		world.rig.sway_target = look.sway
		world.rig.consume_view.frozen = true
		return look.sway > 0.0 or look.haze > 0.0
	if not SHOTS.has(arg):
		push_error("SCREENSHOT: unbekanntes --hand=pause:%s" % arg)
		return false
	var spec: Array = SHOTS[arg]
	var cv: ConsumeView = world.rig.consume_view
	cv.frozen = true
	cv.seek(spec[1] as float, spec[0] as String)
	return true
