class_name Credits
extends RefCounted
## Mitwirkende und Lizenzen für den Lizenz-Screen (M5 Schritt 5, reine Logik): Loader und
## Validator für data/credits.json. Die Daten sind Eigennamen, Titel, Lizenzen und Links
## (keine UI-Texte); Abschnitts-Überschriften und eigene Werke laufen über
## Übersetzungs-Keys. docs/CREDITS.md bleibt die ausführliche Fassung für Menschen, ein
## GUT-Test hält beide im Gleichklang und prüft, dass jede Asset-Datei erfasst ist.
##
## Format: { "version": 1, "sections": [ { "id", "entries": [ {
##   "title" | "title_key", "author" | "author_key", "license", "license_url",
##   "url" (Quelle, außer bei eigenen Werken), "files" (Muster relativ zu res://),
##   optional "attribution" (Pflichtnennung, wörtlich), "license_file" (Volltext) } ] } ] }

const PATH: String = "res://data/credits.json"
const VERSION: int = 1
## Bekannte Lizenzen. Nur CC0, CC BY und für Schriften die OFL sind erlaubt (CLAUDE.md).
const LICENSE_CC0: String = "CC0 1.0"
const LICENSE_BY3: String = "CC BY 3.0"
const LICENSE_BY4: String = "CC BY 4.0"
const LICENSE_OFL: String = "SIL OFL 1.1"
const LICENSES: PackedStringArray = [LICENSE_CC0, LICENSE_BY3, LICENSE_BY4, LICENSE_OFL]
## Abschnitte in der Reihenfolge des Lizenz-Screens (Key: LICENSE_SECTION_<ID>).
const SECTION_IDS: PackedStringArray = [
	"music", "sfx", "ambience", "models", "textures", "fonts", "own"
]
const ENTRY_FIELDS: PackedStringArray = [
	"title",
	"title_key",
	"author",
	"author_key",
	"license",
	"license_url",
	"url",
	"files",
	"attribution",
	"license_file",
]


class Entry:
	extends RefCounted
	var section: String = ""
	var title: String = ""
	var title_key: String = ""
	var author: String = ""
	var author_key: String = ""
	var license: String = ""
	var license_url: String = ""
	var url: String = ""
	var files: PackedStringArray = []
	var attribution: String = ""
	var license_file: String = ""

	## true bei Lizenzen mit Namensnennungspflicht (CC BY).
	func needs_attribution() -> bool:
		return license == LICENSE_BY3 or license == LICENSE_BY4

	## true, wenn [param res_path] (res://… oder relativ) zu einem Muster dieses Eintrags passt.
	func covers(res_path: String) -> bool:
		var rel: String = res_path.trim_prefix("res://")
		for pattern: String in files:
			if rel.matchn(pattern):
				return true
		return false


var entries: Array[Entry] = []
var errors: PackedStringArray = []


func is_valid() -> bool:
	return errors.is_empty()


static func load_file(path: String = PATH) -> Credits:
	var text: String = FileAccess.get_file_as_string(path)
	if text == "":
		var c: Credits = Credits.new()
		c.errors.append("%s nicht lesbar" % path)
		return c
	return parse(JSON.parse_string(text))


## Prüft und übernimmt die geparsten JSON-Daten (unbekannte Felder sind Fehler).
static func parse(data: Variant) -> Credits:
	var c: Credits = Credits.new()
	if not data is Dictionary:
		c.errors.append("Wurzel ist kein Objekt")
		return c
	var root: Dictionary = data
	if root.get("version", 0) != VERSION:
		c.errors.append("version muss %d sein" % VERSION)
	var sections: Variant = root.get("sections", null)
	if not sections is Array:
		c.errors.append("sections fehlt")
		return c
	var seen: Dictionary[String, bool] = {}
	for sec: Variant in sections:
		if not sec is Dictionary:
			c.errors.append("Abschnitt ist kein Objekt")
			continue
		var sd: Dictionary = sec
		var sid: String = str(sd.get("id", ""))
		if not SECTION_IDS.has(sid):
			c.errors.append("unbekannter Abschnitt '%s'" % sid)
		if seen.has(sid):
			c.errors.append("Abschnitt doppelt: %s" % sid)
		seen[sid] = true
		var list: Variant = sd.get("entries", null)
		if not list is Array or (list as Array).is_empty():
			c.errors.append("%s: entries fehlt oder leer" % sid)
			continue
		for raw: Variant in list:
			c._parse_entry(sid, raw)
	return c


func _parse_entry(sid: String, raw: Variant) -> void:
	if not raw is Dictionary:
		errors.append("%s: Eintrag ist kein Objekt" % sid)
		return
	var d: Dictionary = raw
	for key: Variant in d:
		if not ENTRY_FIELDS.has(str(key)):
			errors.append("%s: unbekanntes Feld '%s'" % [sid, key])
	var e: Entry = Entry.new()
	e.section = sid
	e.title = str(d.get("title", ""))
	e.title_key = str(d.get("title_key", ""))
	e.author = str(d.get("author", ""))
	e.author_key = str(d.get("author_key", ""))
	e.license = str(d.get("license", ""))
	e.license_url = str(d.get("license_url", ""))
	e.url = str(d.get("url", ""))
	e.attribution = str(d.get("attribution", ""))
	e.license_file = str(d.get("license_file", ""))
	var files: Variant = d.get("files", null)
	if files is Array:
		for f: Variant in files:
			e.files.append(str(f))
	var label: String = e.title if e.title != "" else e.title_key
	if (e.title == "") == (e.title_key == ""):
		errors.append("%s: genau eines von title/title_key nötig" % sid)
	if (e.author == "") == (e.author_key == ""):
		errors.append("%s/%s: genau eines von author/author_key nötig" % [sid, label])
	if not LICENSES.has(e.license):
		errors.append("%s/%s: Lizenz '%s' nicht erlaubt" % [sid, label, e.license])
	if not e.license_url.begins_with("http"):
		errors.append("%s/%s: license_url fehlt" % [sid, label])
	if sid != "own" and not e.url.begins_with("http"):
		errors.append("%s/%s: url (Quelle) fehlt" % [sid, label])
	if e.files.is_empty():
		errors.append("%s/%s: files fehlt" % [sid, label])
	if e.needs_attribution() and e.attribution == "":
		errors.append("%s/%s: CC BY braucht attribution" % [sid, label])
	if e.license == LICENSE_OFL and e.license_file == "":
		errors.append("%s/%s: OFL braucht license_file" % [sid, label])
	entries.append(e)


## Einträge eines Abschnitts (Reihenfolge wie in der Datei).
func section(sid: String) -> Array[Entry]:
	var out: Array[Entry] = []
	for e: Entry in entries:
		if e.section == sid:
			out.append(e)
	return out


## Erster Eintrag, der [param res_path] erfasst, oder null.
func entry_for(res_path: String) -> Entry:
	for e: Entry in entries:
		if e.covers(res_path):
			return e
	return null


## Alle Einträge mit Namensnennungspflicht (CC BY).
func attributions() -> Array[Entry]:
	var out: Array[Entry] = []
	for e: Entry in entries:
		if e.needs_attribution():
			out.append(e)
	return out


## Alle Lizenz-Volltexte (Pfade res://…), ohne Doppelte.
func license_files() -> PackedStringArray:
	var out: PackedStringArray = []
	for e: Entry in entries:
		var p: String = "res://" + e.license_file if e.license_file != "" else ""
		if p != "" and not out.has(p):
			out.append(p)
	return out
