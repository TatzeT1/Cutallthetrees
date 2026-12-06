class_name ScreenshotInfo
extends RefCounted
## Screenshot-Zustände für Baumenü-Suche, Schnellleiste mit Gegenständen, Inventar, Rezeptbuch und
## Produktbaum (Playtest W4 bis W6), verteilt von [ScreenshotBuild] (`--hand=bau:<art>`, in der
## Suite `bau_*`):
## - `menue_suche`      Q-Menü mit Suchtext „Brett“ (Treffer über alle Reiter, Sägewerk zuerst),
## - `hotbar_bier`      Schnellleiste im Bau-Modus: Bier auf 3, Zigaretten auf 4 neben Bauteilen,
## - `inventar`         Inventarfenster mit Gegenständen und belegter Leiste,
## - `itemleiste`       Gegenstands-Leiste im Spiel (kein Bau-Modus): Bier auf 3, Flachmann auf 5,
## - `rezeptbuch`       Rezeptbuch, Maschine Tischlerei (freie und gesperrte Rezepte),
## - `produktbaum`      Produktbaum mit der Kette zum lackierten Stuhl hervorgehoben,
## - `werkzeug_rad`     Werkzeug-Rad mit vier gekauften Werkzeugen (Axt aktiv),
## - `werkzeug_inventar` Inventar mit Werkzeug-Reihe (Kettensäge übersprungen, Beil aktiv).

const SPECS: PackedStringArray = [
	"menue_suche",
	"hotbar_bier",
	"inventar",
	"itemleiste",
	"rezeptbuch",
	"produktbaum",
	"werkzeug_rad",
	"werkzeug_inventar",
]


static func handles(spec: String) -> bool:
	return SPECS.has(spec)


## Spielstand vor dem Start: Gegenstände im Inventar, Rezepte teilweise frei.
static func prepare_state(spec: String, st: GameState) -> void:
	st.capital = 5.0e4
	st.refinement_level = 2 if spec == "rezeptbuch" or spec == "produktbaum" else 1
	var me: PlayerState = st.host()
	me.inv["beer"] = 5
	me.inv["cig"] = 12
	me.inv["flask"] = 1
	if spec.begins_with("werkzeug"):
		var d: Defs = GameManager.defs
		# Frei gekauft, nicht als Leiter: Kettensäge zuerst, dann Beil und Axt, K1 gehört dazu.
		for id: String in ["chainsaw", "hatchet", "axe"]:
			ToolKit.grant(st, ToolKit.index_of(d, id))
		ToolKit.equip_id(d, st, "hatchet" if spec == "werkzeug_inventar" else "axe")


static func setup(spec: String, world: GameWorld) -> bool:
	var s: GameSession = GameManager.session
	var root: Node = world.get_parent()
	var build: BuildMode = world.get_tree().root.find_child("BuildMode", true, false) as BuildMode
	var ui: BuildUi = root.find_child("BuildUi", true, false) as BuildUi
	var info: InfoUi = root.find_child("InfoUi", true, false) as InfoUi
	if build == null or ui == null or info == null:
		push_error("SCREENSHOT: --hand=bau:%s: Oberfläche fehlt in der Szene" % spec)
		return false
	ScreenshotBuild.bind_world(build, world)
	ScreenshotBuild._view(world, "ghost_ok")
	build.require_captured_mouse = false
	match spec:
		"menue_suche":
			_assign(s, 2, "item:beer")
			_build_on(build, s)
			ui.menu.open(build.tool)
			ui.menu.set_search("Brett" if TranslationServer.get_locale() != "en" else "plank")
			ui.menu.hover_locked = true
		"hotbar_bier":
			_assign(s, 2, "item:beer")
			_assign(s, 3, "item:cig")
			_build_on(build, s)
			build.tool.select_slot(4)
		"inventar":
			_assign(s, 2, "item:beer")
			_assign(s, 4, "item:flask")
			info.inventory.open()
			info.inventory.select("beer")
		"itemleiste":
			_assign(s, 2, "item:beer")
			_assign(s, 4, "item:flask")
		"rezeptbuch":
			info.recipes.open("carpentry")
		"produktbaum":
			info.recipes.open()
			info.recipes.select_good("fine_chair")
		"werkzeug_rad":
			var wheel: ToolWheel = root.find_child("ToolWheel", true, false) as ToolWheel
			if wheel == null:
				push_error("SCREENSHOT: Werkzeug-Rad fehlt in der Szene")
				return false
			wheel.open()
		"werkzeug_inventar":
			_assign(s, 2, "item:beer")
			info.inventory.open()
			info.inventory.select("beer")
	world.sync()
	return true


static func _assign(s: GameSession, slot: int, key: String) -> void:
	var r: CommandResult = s.apply(GameCommand.hotbar_set(slot, key))
	if not r.ok:
		push_error("SCREENSHOT: hotbar_set abgelehnt: %s" % r.reason)


## Bau-Modus an, Werk steht (Teile für die Detailspalte und Schnellleiste).
static func _build_on(build: BuildMode, s: GameSession) -> void:
	build.set_active(true)
	ScreenshotBuild._line(s)
