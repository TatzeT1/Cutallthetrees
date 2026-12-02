class_name MusicPlan
extends RefCounted
## Musik-Playlist (M5 Schritt 4, reine Logik): welche Stücke in welcher Lage laufen, wie
## laut und mit welcher Pause dazwischen. Fahrstuhl- und Konzernmusik, die zum Ende hin
## dünner wird: längere Pausen, leiser, kleinere Auswahl. Die Endsequenz ist still.
##
## Zuordnung (Konzept Freie Welt 5.6): heitere Stücke zu Fuß, „Monkeys Spinning Monkeys“ ab
## der Maschinenphase, „Wallpaper“ und Fahrstuhlmusik spät, „Local Forecast – Elevator“ in
## Dialogen und Menüs, „Sneaky Snitch“, solange der Umweltprüfer zu sehen ist. Im Hauptmenü
## (M5.6b, noch keine Partie) läuft „Happy Clappy“ als Firmen-Imagefilm-Musik.
##
## Stimmungen (M6 Teil 5, dynamische Musik): ruhig zu Fuß (die Phasen-Playlist), treibend im
## Bau-Modus und im Fahrzeug (eigene Stücke, Entprellung in [MusicMood]), Fahrstuhlmusik im
## Shop, ein eigenes Stück im Kettenzug-Finale und im Abspann. Jeder Wechsel blendet über die
## zwei Musik-Player weich über.

## Lage der Musik, nach Vorrang (siehe [method context_for]).
enum Context { SILENT, ENDED, DIALOG, FINALE, INSPECTOR, PLAY, MENU, SHOP, DRIVE, CREDITS }
## Spielphase nach Produzentenstufe.
enum Phase { EARLY, MACHINES, LATE }

const DIR: String = "res://assets/audio/music/"
## Stück-ID → Datei.
const TRACKS: Dictionary[String, String] = {
	"carefree": DIR + "incompetech_carefree.ogg",
	"fluffing_a_duck": DIR + "incompetech_fluffing_a_duck.ogg",
	"local_forecast": DIR + "incompetech_local_forecast_-_elevator.ogg",
	"monkeys": DIR + "incompetech_monkeys_spinning_monkeys.ogg",
	"sneaky_snitch": DIR + "incompetech_sneaky_snitch.ogg",
	"wallpaper": DIR + "incompetech_wallpaper.ogg",
	"elevator": DIR + "oga_elevator_music_prosensory.ogg",
	"elevator2": DIR + "oga_elevator_music2_prosensory.ogg",
	"happy_adventure": DIR + "oga_happy_adventure_tinyworlds.ogg",
	"happy_clappy": DIR + "oga_happy_clappy_owlishmedia.ogg",
	# Eigene Stücke (tools/gen_music.py, CC0).
	"drive_a": DIR + "gen/drive_a.ogg",
	"drive_b": DIR + "gen/drive_b.ogg",
	"finale": DIR + "gen/finale.ogg",
	"credits": DIR + "gen/credits.ogg",
}
## Auswahl je Phase im normalen Spiel. Spät nur noch Fahrstuhl und „Wallpaper“.
const POOL_EARLY: PackedStringArray = [
	"carefree", "fluffing_a_duck", "happy_adventure", "happy_clappy"
]
const POOL_MACHINES: PackedStringArray = ["monkeys", "carefree", "elevator", "happy_adventure"]
const POOL_LATE: PackedStringArray = ["wallpaper", "elevator", "elevator2"]
const POOL_FINALE: PackedStringArray = ["finale"]
const POOL_DIALOG: PackedStringArray = ["local_forecast"]
const POOL_INSPECTOR: PackedStringArray = ["sneaky_snitch"]
const POOL_MENU: PackedStringArray = ["happy_clappy"]
## Treibend: Bau-Modus, Fahren, Fliegen. Shop: Fahrstuhlmusik (die Dialogmusik gehört dazu,
## damit ein Wechsel Dialog ↔ Shop das Stück nicht tauscht). Abspann: eigenes Stück.
const POOL_DRIVE: PackedStringArray = ["drive_a", "drive_b"]
const POOL_SHOP: PackedStringArray = ["local_forecast", "elevator"]
const POOL_CREDITS: PackedStringArray = ["credits"]
## Phasengrenzen (Produzentenstufe): ab P3 (Bulldozer) Maschinen, ab P7 (Drohnen) spät.
const MACHINES_FROM_TIER: int = 3
const LATE_FROM_TIER: int = 7
## Pause zwischen zwei Stücken im Spiel (s): früh kurz, zum Ende lang.
const GAP_START_S: float = 2.0
const GAP_END_S: float = 45.0
const GAP_THIN_FROM: float = 0.55
const GAP_FINALE_S: float = 3.0
## Pegel im Spiel: ab LEVEL_THIN_FROM bis zum Ende auf LEVEL_END.
const LEVEL_THIN_FROM: float = 0.7
const LEVEL_END: float = 0.6
const LEVEL_DIALOG: float = 0.8
const LEVEL_INSPECTOR: float = 0.9
const LEVEL_FINALE: float = 0.45
const LEVEL_MENU: float = 0.7
const LEVEL_SHOP: float = 0.8
const LEVEL_CREDITS: float = 0.85
## Treibende Stücke sind dichter gemischt: etwas unter dem Pegel zu Fuß.
const LEVEL_DRIVE_SCALE: float = 0.9


static func phase_for_tier(tier: int) -> Phase:
	if tier >= LATE_FROM_TIER:
		return Phase.LATE
	if tier >= MACHINES_FROM_TIER:
		return Phase.MACHINES
	return Phase.EARLY


## Lage aus dem Spielzustand. Vorrang: keine Partie, Ende, Dialog, Finale, Prüfer, Spiel.
static func context_for(snap: AudioMix.Snapshot) -> Context:
	if not snap.running:
		return Context.MENU if snap.title_menu else Context.SILENT
	if snap.finished:
		return Context.CREDITS if snap.credits else Context.ENDED
	if snap.dialog_open:
		return Context.DIALOG
	if snap.shop_open:
		return Context.SHOP
	if snap.finale_active:
		return Context.FINALE
	if snap.inspector_visible:
		return Context.INSPECTOR
	if snap.driving:
		return Context.DRIVE
	return Context.PLAY


## Stücke, die in dieser Lage laufen dürfen (leer = Stille).
static func pool(ctx: Context, phase: Phase) -> PackedStringArray:
	match ctx:
		Context.DIALOG:
			return POOL_DIALOG
		Context.MENU:
			return POOL_MENU
		Context.FINALE:
			return POOL_FINALE
		Context.INSPECTOR:
			return POOL_INSPECTOR
		Context.SHOP:
			return POOL_SHOP
		Context.DRIVE:
			return POOL_DRIVE
		Context.CREDITS:
			return POOL_CREDITS
		Context.PLAY:
			match phase:
				Phase.MACHINES:
					return POOL_MACHINES
				Phase.LATE:
					return POOL_LATE
			return POOL_EARLY
	return PackedStringArray()


## Musikpegel (linear 0..1) für Lage und Fortschritt.
static func level(ctx: Context, progress: float) -> float:
	match ctx:
		Context.PLAY:
			return lerpf(1.0, LEVEL_END, smoothstep(LEVEL_THIN_FROM, 1.0, progress))
		Context.DRIVE:
			return level(Context.PLAY, progress) * LEVEL_DRIVE_SCALE
		Context.SHOP:
			return LEVEL_SHOP
		Context.CREDITS:
			return LEVEL_CREDITS
		Context.DIALOG:
			return LEVEL_DIALOG
		Context.MENU:
			return LEVEL_MENU
		Context.INSPECTOR:
			return LEVEL_INSPECTOR
		Context.FINALE:
			return LEVEL_FINALE
	return 0.0


## Pause nach einem Stück (s). Dialog, Prüfer, Shop, treibende Stücke und Abspann gehen ohne
## Pause ins nächste.
static func gap_s(ctx: Context, progress: float) -> float:
	match ctx:
		Context.PLAY:
			return lerpf(GAP_START_S, GAP_END_S, smoothstep(GAP_THIN_FROM, 1.0, progress))
		Context.FINALE:
			return GAP_FINALE_S
	return 0.0


## Nächstes Stück aus [param candidates]; [param roll] 0..1 wählt. Das zuletzt gespielte
## Stück wird nicht direkt wiederholt, wenn es eine Alternative gibt.
static func pick_next(candidates: PackedStringArray, last: String, roll: float) -> String:
	var choice: PackedStringArray = []
	for id: String in candidates:
		if id != last or candidates.size() == 1:
			choice.append(id)
	if choice.is_empty():
		return ""
	var i: int = mini(int(clampf(roll, 0.0, 1.0) * choice.size()), choice.size() - 1)
	return choice[i]


## true, wenn das laufende Stück [param current] sofort überblendet werden muss: Dialog,
## Prüfer, Finale und Ende wechseln sofort; im normalen Spiel läuft ein Stück der vorigen
## Phase zu Ende, nur ein Stück einer Sonderlage (z. B. Dialogmusik) wird abgelöst.
static func must_switch(ctx: Context, phase: Phase, current: String) -> bool:
	var p: PackedStringArray = pool(ctx, phase)
	if current == "":
		return false
	if p.is_empty():
		return true
	if p.has(current):
		return false
	if ctx != Context.PLAY:
		return true
	return not (POOL_EARLY.has(current) or POOL_MACHINES.has(current) or POOL_LATE.has(current))
