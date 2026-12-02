extends GutTest
## Inhalt (M4 Schritt 1): alle 10 Produzenten mit erreichbaren Upgrades, Veredelungskette,
## Entweder-oder über das ganze Spiel verteilt, DE-Texte mit Gag und Ton-Regeln (CLAUDE.md).

const CSV_PATH: String = "res://data/i18n/strings.csv"
## Plan 2.3: Kapital bleibt <= ~1e15. Teurere Angebote wären nie kaufbar (toter Inhalt).
const CAPITAL_BUDGET: float = 1e15
## Satzende: Punkt oder Fragezeichen mit Leerzeichen bzw. Textende.
const SENTENCE_END: String = "[.?](\\s|$)"

var defs: Defs
var de: Dictionary[String, String] = {}


func before_all() -> void:
	defs = Defs.load_file()
	var f: FileAccess = FileAccess.open(CSV_PATH, FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var line: PackedStringArray = f.get_csv_line()
		if line.size() >= 2:
			de[line[0]] = line[1]


func _items() -> Array[Defs.UpgradeDef]:
	var items: Array[Defs.UpgradeDef] = []
	items.append_array(defs.upgrades)
	return items


func _sentences(text: String) -> int:
	return RegEx.create_from_string(SENTENCE_END).search_all(text).size()


# --- Produzenten und Upgrades --------------------------------------------------------------


func test_every_offer_fits_capital_budget() -> void:
	for u: Defs.UpgradeDef in _items():
		assert_lte(u.cost, CAPITAL_BUDGET, "%s bezahlbar im Kapitalbudget" % u.id)
	for r: Defs.RefinementDef in defs.refinements:
		assert_lte(r.cost, CAPITAL_BUDGET, "%s bezahlbar im Kapitalbudget" % r.id)
	for t: Defs.ToolDef in defs.tools:
		assert_lte(t.cost, CAPITAL_BUDGET, "%s bezahlbar" % t.id)


func test_upgrade_requirements_are_reachable_counts() -> void:
	# Späte Stufen werden nur in kleinen Stückzahlen gekauft (Simulator: P9 ~10–15, P10 1–4).
	# Voraussetzungen jenseits davon wären toter Inhalt.
	var limits: Dictionary[String, int] = {"p8": 25, "p9": 15, "p10": 2}
	for u: Defs.UpgradeDef in defs.upgrades:
		var limit: int = limits.get(u.req_producer, 50) as int
		assert_lte(u.req_count, limit, "%s: Voraussetzung %d erreichbar" % [u.id, u.req_count])


func test_upgrade_ids_follow_producer() -> void:
	# Upgrades eines Produzenten heißen p<n>_…, damit Shop-Ausblick und Texte zusammenpassen.
	# Knoten der Pfade (z. B. plantation_cycle im Forst, `req` = Vorgänger) gehören nicht dazu.
	var producer_id: RegEx = RegEx.create_from_string("^p\\d+_")
	for u: Defs.UpgradeDef in defs.upgrades:
		if producer_id.search(u.id) != null and u.path != DefsProgress.PATH_FACTORY:
			assert_true(
				u.id.begins_with(u.req_producer + "_"), "%s hängt an %s" % [u.id, u.req_producer]
			)


func test_former_choices_are_branch_pairs() -> void:
	# M5.8 (`docs/FORTSCHRITT.md` 4.2): die vier Weichen sind je zwei normale Knoten im Pfad
	# Belegschaft, beide kaufbar und gleich teuer, über das ganze Spiel verteilt.
	var anchors: Array[int] = []
	for n: int in range(1, 5):
		var pair: Array[Defs.UpgradeDef] = []
		for u: Defs.UpgradeDef in defs.upgrades:
			if u.id.begins_with("c%d_" % n):
				pair.append(u)
		assert_eq(pair.size(), 2, "c%d: zwei Knoten" % n)
		if pair.size() != 2:
			continue
		assert_eq(pair[0].cost, pair[1].cost, "c%d: beide gleich teuer" % n)
		for u: Defs.UpgradeDef in pair:
			assert_eq(u.path, DefsProgress.PATH_WORKFORCE, "%s im Pfad Belegschaft" % u.id)
			assert_false(u.placeholder, "%s wirkt" % u.id)
		anchors.append(defs.producer_index(pair[0].req_producer))
	var sorted_idx: Array[int] = anchors.duplicate()
	sorted_idx.sort()
	assert_eq(anchors, sorted_idx, "Abzweige in Spielreihenfolge")
	assert_lte(anchors[0], 2, "erster Abzweig früh (bis P3)")
	assert_gte(anchors[anchors.size() - 1], 6, "letzter Abzweig spät (ab P7)")


func test_refinement_chain_one_stage_per_producer() -> void:
	assert_eq(defs.refinements.size(), defs.producers.size(), "eine Veredelung je Stufe")
	assert_eq(defs.refinements[0].cost, 0.0, "Brennholz ist der Start")
	for i: int in range(1, defs.refinements.size()):
		var r: Defs.RefinementDef = defs.refinements[i]
		var ratio: float = r.price_per_tree / defs.refinements[i - 1].price_per_tree
		assert_between(ratio, 2.0, 4.0, "%s: Preis ×2–4 (Plan 2.3)" % r.id)


func test_current_refinement_is_the_product_on_sale() -> void:
	var eco: Economy = Economy.new(defs)
	var st: GameState = GameState.new_game(defs)
	assert_eq(eco.current_refinement(st).id, "firewood", "Start: Brennholz")
	st.refinement_level = 2
	assert_eq(eco.current_refinement(st).id, defs.refinements[2].id)
	st.refinement_level = 99
	assert_eq(eco.current_refinement(st).id, defs.refinements[-1].id, "begrenzt wie der Preis")
	st.refinement_level = -3
	assert_eq(eco.current_refinement(st).id, "firewood")
	var empty: Defs = Defs.new()
	assert_null(Economy.new(empty).current_refinement(st), "leere Kette")


# --- Texte und Ton -------------------------------------------------------------------------


func test_every_upgrade_text_has_effect_and_gag() -> void:
	# Erster Satz = Wirkung (prüft test_i18n_keys), mindestens ein weiterer Satz = Gag.
	for u: Defs.UpgradeDef in _items():
		var text: String = de.get(u.desc_key, "") as String
		assert_gte(_sentences(text), 2, "%s: Wirkung + Gag: %s" % [u.id, text])


func test_descriptions_are_unique() -> void:
	var seen: Dictionary[String, String] = {}
	var keys: PackedStringArray = []
	for p: Defs.ProducerDef in defs.producers:
		keys.append(p.desc_key)
	for u: Defs.UpgradeDef in _items():
		keys.append(u.desc_key)
	for r: Defs.RefinementDef in defs.refinements:
		keys.append(r.desc_key)
	for k: String in keys:
		var text: String = de.get(k, "") as String
		# Ränge einer Fertigkeit teilen sich ihren Text (M5.8, „je Rang“).
		if seen.get(text, "") == k:
			continue
		assert_false(seen.has(text), "%s und %s haben denselben Text" % [k, seen.get(text, "")])
		seen[text] = k


func test_tone_rules_in_content_texts() -> void:
	# Nüchtern statt predigend (keine Ausrufezeichen), keine Emojis (die Schrift stellt sie
	# nicht dar), keine Platzhalter-Reste im deutschen Text.
	var emoji: RegEx = RegEx.create_from_string("[\\x{1F000}-\\x{1FFFF}\\x{2600}-\\x{27BF}]")
	for k: String in defs.referenced_keys():
		var text: String = de.get(k, "") as String
		assert_false(text.contains("!"), "%s: kein Ausrufezeichen" % k)
		assert_null(emoji.search(text), "%s: kein Emoji" % k)
		assert_false(text.contains("[EN"), "%s: deutscher Text" % k)
		assert_false(text.contains("TODO"), "%s: kein TODO" % k)


func test_corporate_kind_labels_escalate() -> void:
	# Plan 2.5: Die Upgrade-Texte werden mit der Zeit immer „corporater“.
	var labels: PackedStringArray = []
	for k: String in ShopModel.UPGRADE_TIER_KEYS:
		assert_true(de.has(k), "Key %s" % k)
		labels.append(de.get(k, "") as String)
	assert_eq(labels.size(), 5)
	for i: int in range(1, labels.size()):
		assert_ne(labels[i], labels[i - 1])
