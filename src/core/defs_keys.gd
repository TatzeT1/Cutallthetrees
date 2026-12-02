class_name DefsKeys
extends RefCounted
## Alle Übersetzungs-Keys, die data/balance.json referenziert (für den Key-Test, Plan 4.2).
## Aus defs.gd ausgelagert (M5.5-Fix-Runde, gdlint-Grenze 1.000 Zeilen).


static func collect(d: Defs) -> PackedStringArray:
	var keys: PackedStringArray = []
	for t: Defs.ToolDef in d.tools:
		keys.append_array([t.name_key, t.desc_key])
		if t.ticker_key != "":
			keys.append(t.ticker_key)
	for p: Defs.ProducerDef in d.producers:
		keys.append_array([p.name_key, p.desc_key])
	for u: Defs.UpgradeDef in d.upgrades:
		keys.append_array([u.name_key, u.desc_key])
	for r: Defs.RefinementDef in d.refinements:
		keys.append_array([r.name_key, r.desc_key])
	keys.append_array([d.inspector.name_key, d.inspector.desc_key])
	for k: Defs.ResistanceKindDef in d.resistance.kinds:
		keys.append_array([k.name_key, k.desc_key])
		for t: String in [k.pay_key, k.ticker_key, k.settled_ticker_key]:
			if t != "":
				keys.append(t)
	for b: Defs.FinaleBandDef in d.finale.bands:
		keys.append(b.name_key)
	for t: String in [d.finale.start_ticker_key, d.finale.shutdown_ticker_key]:
		if t != "":
			keys.append(t)
	for l: Defs.LandmarkDef in d.landmarks:
		keys.append(l.name_key)
		for k: String in [l.achievement_key, l.ticker_key]:
			if k != "":
				keys.append(k)
	for n: Defs.CountNoticeDef in d.reporting.species_notices:
		keys.append(n.key)
	for rn: Defs.RateNoticeDef in d.reporting.rate_notices:
		keys.append(rn.key)
	for t: Defs.TierTextDef in d.ticker.messages:
		keys.append(t.key)
	if d.quarterly.ticker_key != "":
		keys.append(d.quarterly.ticker_key)
	for h: Defs.HeadlineDef in d.quarterly.headlines:
		keys.append(h.key)
	for t: Defs.TierTextDef in d.quarterly.notes:
		keys.append(t.key)
	for t: Defs.TierTextDef in d.quarterly.outlooks:
		keys.append(t.key)
	for v: DefsVehicles.VehicleDef in d.vehicles:
		keys.append_array([v.name_key, v.desc_key])
	for c: DefsWorld.TreeClassDef in d.world.tree_classes:
		if c.name_key != "":
			keys.append(c.name_key)
	for it: DefsFactory.ItemDef in d.factory.items:
		keys.append(it.name_key)
	for r: DefsFactory.RecipeDef in d.factory.recipes:
		if r.name_key != "":
			keys.append(r.name_key)
	for m: DefsFactory.PartDef in d.factory.parts:
		keys.append(m.name_key)
		if m.desc_key != "":
			keys.append(m.desc_key)
	if d.factory.grant_ticker_key != "":
		keys.append(d.factory.grant_ticker_key)
	var pd: DefsProgress.ProgressDef = d.progress
	for r: DefsProgress.RankDef in pd.ranks:
		keys.append(r.name_key)
		if r.ticker_key != "":
			keys.append(r.ticker_key)
	for g: DefsProgress.GymDef in pd.gym:
		keys.append(g.name_key)
	for s: DefsProgress.ShopItemDef in pd.shop:
		keys.append_array([s.name_key, s.desc_key])
	for b: DefsProgress.BuffDef in pd.buffs:
		keys.append(b.name_key)
	for c: DefsProgress.ConsumableDef in pd.consumables:
		keys.append_array([c.name_key, c.desc_key])
	for t: DefsStaff.TaskDef in d.staff.tasks:
		keys.append_array([t.name_key, t.desc_key])
	for r: DefsStaff.RoleDef in d.staff.roles:
		keys.append_array([r.name_key, r.desc_key])
	for ik: DefsIncidents.KindDef in d.incidents.kinds:
		keys.append(ik.name_key)
		keys.append_array(ik.ticker_keys)
		for extra: String in [ik.prompt_key, ik.end_key]:
			if extra != "":
				keys.append(extra)
	return keys
