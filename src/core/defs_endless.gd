class_name DefsEndless
extends RefCounted
## Parsen und Prüfen des Abschnitts "endless" von balance.json (Endlos nach dem Abspann,
## `docs/FORTSCHRITT.md` 7.6) für [DefsProgress]. Fehlt der Abschnitt, ist Endlos ohne Titel,
## Erfolge und Upgrades (`enabled` = false). Reine Logik ohne Nodes.

const KEYS: PackedStringArray = [
	"upgrade_base_cost", "upgrade_growth", "yield_per_level", "titles", "achievements"
]
const KINDS: PackedStringArray = ["mult", "level", "harvested", "peak"]


## Titel ab dem Vielfachen [member mult] des Ziels (F / target_trees).
class TitleDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var mult: float = 1.0


## Erfolg: Art ([constant KINDS]) und Schwelle.
class AchievementDef:
	extends RefCounted
	var id: String = ""
	var name_key: String = ""
	var desc_key: String = ""
	var kind: String = "mult"
	var value: float = 0.0


class EndlessDef:
	extends RefCounted
	var enabled: bool = false
	## Endlos-Upgrade: Stufe n kostet [member upgrade_base_cost] · [member upgrade_growth]^n und
	## multipliziert den Plantagenwert mit [member yield_per_level]^Stufe.
	var upgrade_base_cost: float = 0.0
	var upgrade_growth: float = 1.5
	var yield_per_level: float = 1.0
	var titles: Array[TitleDef] = []
	var achievements: Array[AchievementDef] = []

	func achievement(id: String) -> AchievementDef:
		for a: AchievementDef in achievements:
			if a.id == id:
				return a
		return null


static func parse(d: Defs, e: Dictionary, out: EndlessDef) -> void:
	var p: String = "endless"
	d._check_keys(e, KEYS, p)
	out.enabled = true
	out.upgrade_base_cost = d._req_num(e, "upgrade_base_cost", p)
	out.upgrade_growth = d._req_num(e, "upgrade_growth", p)
	out.yield_per_level = d._req_num(e, "yield_per_level", p)
	for t: Dictionary in d._opt_list(e, "titles", p):
		var tp: String = "endless.titles[%d]" % out.titles.size()
		d._check_keys(t, ["id", "name_key", "mult"], tp)
		var td: TitleDef = TitleDef.new()
		td.id = d._req_id(t, tp)
		td.name_key = d._req_key(t, "name_key", tp)
		td.mult = d._req_num(t, "mult", tp)
		out.titles.append(td)
	for a: Dictionary in d._opt_list(e, "achievements", p):
		var ap: String = "endless.achievements[%d]" % out.achievements.size()
		d._check_keys(a, ["id", "name_key", "desc_key", "kind", "value"], ap)
		var ad: AchievementDef = AchievementDef.new()
		ad.id = d._req_id(a, ap)
		ad.name_key = d._req_key(a, "name_key", ap)
		ad.desc_key = d._req_key(a, "desc_key", ap)
		ad.kind = d._opt_str(a, "kind", ap, "mult")
		ad.value = d._req_num(a, "value", ap)
		out.achievements.append(ad)


static func validate(d: Defs, x: EndlessDef) -> void:
	if not x.enabled:
		return
	var p: String = "endless"
	d._positive(x.upgrade_base_cost, p + ".upgrade_base_cost")
	d._at_least(x.upgrade_growth, 1.0, p + ".upgrade_growth")
	d._at_least(x.yield_per_level, 1.0, p + ".yield_per_level")
	var ids: Dictionary[String, String] = {}
	for i: int in x.titles.size():
		var t: TitleDef = x.titles[i]
		var tp: String = "%s.titles[%d]" % [p, i]
		d._unique(t.id, tp, ids)
		d._positive(t.mult, tp + ".mult")
		if i > 0 and t.mult <= x.titles[i - 1].mult:
			d._err(tp + ".mult", "Schwellen müssen aufsteigen")
	for i: int in x.achievements.size():
		var a: AchievementDef = x.achievements[i]
		var ap: String = "%s.achievements[%d]" % [p, i]
		d._unique(a.id, ap, ids)
		d._positive(a.value, ap + ".value")
		if not KINDS.has(a.kind):
			d._err(ap + ".kind", "unbekannte Art '%s'" % a.kind)
