class_name SkillIcons
extends RefCounted
## Austauschbare Icons der Wachstumsstrategie und des HUD (M5.5 Teil 5, Konzept 7.1/8.1).
##
## Reihenfolge je Knoten: `assets/ui/skill_icons/<id>.png` für jede ID aus
## [member SkillTree.SkillNode.icon_ids] (die erste vorhandene Datei gewinnt), sonst der
## eingebaute SVG-Platzhalter je Knotenart (`assets/icons/skill/<art>.svg`). Neue oder
## bessere Bilder ersetzt man also allein durch eine Datei mit passendem Namen.
## HUD-Icons: `assets/ui/hud_icons/<id>.png`, sonst ein vorhandenes eigenes SVG.

const ICON_DIR: String = "res://assets/ui/skill_icons/"
const FALLBACK_DIR: String = "res://assets/icons/skill/"
const HUD_DIR: String = "res://assets/ui/hud_icons/"
## Platzhalter für HUD-Icons, falls die Datei fehlt.
const HUD_FALLBACK: Dictionary[String, String] = {
	"capital": "res://assets/icons/capital.svg",
	"trees_per_second": "res://assets/icons/tree_rate.svg",
	"price_tag": "res://assets/icons/price.svg",
	"landmark_flag": "res://assets/icons/landmark.svg",
	"news": "res://assets/icons/ticker.svg",
	"overview_clipboard": "res://assets/icons/report.svg",
	"settings": "res://assets/icons/shop.svg",
	"axe": "res://assets/icons/tree.svg",
	"search": "res://assets/icons/inspector.svg",
	"species_lost": "res://assets/icons/tree.svg",
	"medal": "res://assets/icons/achievement.svg",
	"alert": "res://assets/icons/resistance.svg",
	"stopwatch": "res://assets/icons/clock.svg",
	"trophy": "res://assets/icons/achievement.svg",
}


## Pfad der Bilddatei für einen Knoten (gelieferte PNG oder Platzhalter).
static func path_for(n: SkillTree.SkillNode) -> String:
	for id: String in n.icon_ids:
		var p: String = ICON_DIR + id + ".png"
		if ResourceLoader.exists(p):
			return p
		# Eigener Platzhalter zur ID (M5.10 Teil B4: Charakter-Pfad), bis ein Bild geliefert ist.
		var svg: String = FALLBACK_DIR + id + ".svg"
		if ResourceLoader.exists(svg):
			return svg
	return fallback_path(n.kind)


## Platzhalter je Knotenart (immer vorhanden).
static func fallback_path(kind: String) -> String:
	var p: String = FALLBACK_DIR + kind + ".svg"
	return p if ResourceLoader.exists(p) else FALLBACK_DIR + "upgrade.svg"


static func texture(n: SkillTree.SkillNode) -> Texture2D:
	return ToonTheme.ui_texture(path_for(n))


## Ein benanntes Icon aus skill_icons (z. B. „path_fleet“, „badge_recommended“) oder null.
static func named(id: String) -> Texture2D:
	var tex: Texture2D = ToonTheme.ui_texture(ICON_DIR + id + ".png")
	return tex if tex != null else ToonTheme.ui_texture(FALLBACK_DIR + id + ".svg")


## HUD-Icon (z. B. „capital“), mit eigenem SVG als Ersatz; null, wenn beides fehlt.
static func hud(id: String) -> Texture2D:
	var tex: Texture2D = ToonTheme.ui_texture(HUD_DIR + id + ".png")
	if tex == null and HUD_FALLBACK.has(id):
		tex = ToonTheme.ui_texture(HUD_FALLBACK[id])
	return tex
