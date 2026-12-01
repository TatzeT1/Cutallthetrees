class_name Migration7
extends RefCounted
## Spielstand v6 → v7 (M5.8 Teil B1, `docs/FORTSCHRITT.md` 10.2, Bestandsschutz). Reine Logik
## ohne Nodes; ausgelagert aus [SaveCodec] und [GameState] (Dateigrenze).
##
## [method migrate_v6] hebt das rohe Dictionary (ohne Spieldaten, Punkte 2–4 und 8):
## - Punkt 2: gewählte Weiche → gekaufter Knoten gleicher ID (die andere bleibt kaufbar).
## - Punkt 3: `pN_click` wird zum v6-Preis erstattet (zählt nicht zum Lebensumsatz, Ticker
##   „Restrukturierung“), `click_grip` → Arbeitshandschuhe des Hosts, `haul_strap`/`haul_cart`
##   → Tragegurt/Handkarren beim Händler (Konzernbesitz).
## - Punkt 4: SP voll, Kraft-XP = 0,5 × Schläge (begrenzt in [method sanitize]).
## - Punkt 8: Werkzeug- und Fahrzeugbesitz bleiben (neue Werte aus balance.json).
## [method sanitize] erledigt mit Spieldaten Punkt 1 (Titel) und die XP-Grenze aus Punkt 4.
## Punkte 5–7 (Logistik, Handholz-Polter, Wald, Teil B2) erledigt [MigrationB2]; Punkt 9 sind
## Checkpoints und Tests.

## Preise der Klick-Upgrades in balance.json v6 (eingefroren, für die Erstattung).
const V6_CLICK_PRICES: Dictionary[String, float] = {
	"p1_click": 200.0,
	"p2_click": 12500.0,
	"p3_click": 415000.0,
	"p4_click": 6970000.0,
	"p5_click": 86800000.0,
	"p6_click": 3560000000.0,
	"p7_click": 38300000000.0,
	"p8_click": 1360000000000.0,
	"p9_click": 62000000000000.0,
	"p10_click": 100000000000000.0,
}
## Frühere Upgrades, die zu Händler-Artikeln werden (Konzernbesitz) bzw. zur Ausrüstung des Hosts.
const TO_COMPANY_ITEM: Dictionary[String, String] = {
	"haul_strap": "strap", "haul_cart": "hand_cart"
}
const TO_HOST_GEAR: Dictionary[String, String] = {"click_grip": "gloves"}
## Kraft-XP je früherem Schlag und Obergrenze (Stufe) der geschenkten XP.
const XP_PER_STRIKE: float = 0.5
const XP_GIFT_LEVEL: int = 10


static func migrate_v6(d: Dictionary) -> Dictionary:
	var ups: Array = []
	var raw: Variant = d.get("upgrades", [])
	if typeof(raw) == TYPE_ARRAY:
		ups = (raw as Array).duplicate()
	var ch: Variant = d.get("choices", {})
	if typeof(ch) == TYPE_DICTIONARY:
		var keys: Array = (ch as Dictionary).keys()
		keys.sort()
		for k: Variant in keys:
			var opt: Variant = (ch as Dictionary)[k]
			if typeof(opt) == TYPE_STRING and opt != "" and not ups.has(opt):
				ups.append(opt)
	d.erase("choices")
	var refund: float = 0.0
	var owned: Array = []
	var gear: Array = []
	var kept: Array = []
	for u: Variant in ups:
		if typeof(u) != TYPE_STRING:
			continue
		var id: String = u
		if V6_CLICK_PRICES.has(id):
			refund += V6_CLICK_PRICES[id]
		elif TO_COMPANY_ITEM.has(id):
			owned.append(TO_COMPANY_ITEM[id])
		elif TO_HOST_GEAR.has(id):
			gear.append(TO_HOST_GEAR[id])
		else:
			kept.append(id)
	if d.has("upgrades") or not kept.is_empty():
		d["upgrades"] = kept
	var cap: Variant = d.get("capital", null)
	if refund > 0.0 and (typeof(cap) == TYPE_FLOAT or typeof(cap) == TYPE_INT):
		var c: float = cap
		d["capital"] = c + refund
	d["company"] = {"rank": 0}
	d["progress"] = {"owned": owned, "migrated_from": 6, "refund": refund}
	_players(d, gear)
	return d


static func _players(d: Dictionary, gear: Array) -> void:
	var host: String = GameState._str(d.get("host_player", ""))
	var pl: Variant = d.get("players", {})
	if typeof(pl) != TYPE_DICTIONARY:
		return
	for id: Variant in pl as Dictionary:
		var e: Variant = (pl as Dictionary)[id]
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var pd: Dictionary = e
		var strikes: int = GameState._int(pd, "strikes", 0)
		var c: Dictionary = {"sp": -1, "xp": [XP_PER_STRIKE * strikes, 0.0, 0.0]}
		if str(id) == host or (host == "" and str(id) == PlayerState.DEFAULT_ID):
			c["gear"] = gear
		pd["char"] = c


## Mit Spieldaten (aus [method GameState.sanitize]): unbekannte Artikel, Geräte und Buffs
## entfernen, offene Migrationsschritte erledigen.
static func sanitize(defs: Defs, state: GameState) -> void:
	var pd: DefsProgress.ProgressDef = defs.progress
	var owned: PackedStringArray = []
	for id: String in state.progress.owned:
		var s: DefsProgress.ShopItemDef = pd.shop_item(id)
		if s != null and s.scope == DefsProgress.SCOPE_COMPANY and not owned.has(id):
			owned.append(id)
	state.progress.owned = owned
	state.progress.rank = clampi(state.progress.rank, 0, maxi(pd.ranks.size() - 1, 0))
	for p: PlayerState in state.players.values():
		var gear: PackedStringArray = []
		for id: String in p.gear:
			var s: DefsProgress.ShopItemDef = pd.shop_item(id)
			if s != null and s.scope == DefsProgress.SCOPE_PLAYER and not gear.has(id):
				gear.append(id)
		p.gear = gear
		for k: String in p.inv.keys():
			var c: DefsProgress.ConsumableDef = pd.consumable(k)
			if c == null or c.bundle_item != "":
				p.inv.erase(k)
			else:
				p.inv[k] = mini(p.inv[k], c.max_inv)
		if pd.gym_device(p.gym) == null:
			p.gym = ""
		var buffs: Array = []
		for b: Array in p.buffs:
			if pd.buff(b[0] as String) != null:
				buffs.append(b)
		p.buffs = buffs
	_clamp_hires(defs, state)
	if state.progress.migrated_from == 6:
		MigrationB2.run(defs, state)
		state.progress.rank = Company.migrated_rank(defs, state)
		var top: float = Character.xp_for_level(pd.character, XP_GIFT_LEVEL)
		for p: PlayerState in state.players.values():
			p.xp[DefsProgress.STAT_STR] = minf(p.xp[DefsProgress.STAT_STR], top)
		state.progress.migrated_from = 0


## Abholer und Forst-Personal: unbekannte Arten verwerfen, Zähler auf `max` begrenzen (nur wenn
## die Spieldaten den Block kennen).
static func _clamp_hires(defs: Defs, state: GameState) -> void:
	var h: DefsProgress.HaulersDef = defs.progress.haulers
	if h.enabled and not h.kinds.is_empty():
		var crews: Dictionary = {}
		for k: DefsProgress.HaulerKind in h.kinds:
			var n: int = mini(state.progress.piles.crews.get(k.id, 0) as int, k.max_count)
			if n > 0:
				crews[k.id] = n
		state.progress.piles.crews = crews
	var f: DefsProgress.ForestryDef = defs.progress.forestry
	if f.enabled and not f.kinds.is_empty():
		var staff: Dictionary = {}
		for k: DefsProgress.ForestryKind in f.kinds:
			var n: int = mini(state.progress.plantation.staff.get(k.id, 0) as int, k.max_count)
			if n > 0:
				staff[k.id] = n
		state.progress.plantation.staff = staff
