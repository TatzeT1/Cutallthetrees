class_name FactoryPricing
extends RefCounted
## Preis und Weltstämme der Fabrik F3 (Rest der früheren `Factory`-Klasse, Paket B1): Rohholzpreis
## je Baum mit Fremdvergabe und Weltstämme je Sekunde. Reine Logik ohne Nodes.


## true, wenn die Fabrik F3 läuft ([member DefsFactory3.Factory3Def.active]).
static func f3(defs: Defs) -> bool:
	return defs.factory3.enabled and defs.factory3.active


## Rohholzpreis je Baum auf Stufe [param level] mit Fremdvergabe (Konzept 1.2, F3): `P_0 + Σ ΔP_k ·
## o_k` mit der Tabelle `factory3.settings.outsourcing`, ohne Preis-Multiplikatoren.
static func price_raw(defs: Defs, level: int) -> float:
	var out: PackedFloat64Array = defs.factory3.outsourcing
	var lv: int = clampi(level, 0, defs.refinements.size() - 1)
	var p: float = defs.refinements[0].price_per_tree
	for k: int in range(1, lv + 1):
		var dp: float = defs.refinements[k].price_per_tree - defs.refinements[k - 1].price_per_tree
		p += dp * (out[k] if k < out.size() else 0.0)
	return p


## Weltstämme je Sekunde wS: [param base_rate] Statistik-Bäume/s (automatisch, ohne Ereignisse
## und Klicks): Weltbäume der Konzession mal [param logs_per_tree] Stämme je Weltbaum
## (`progress.haulers.logs_per_tree`, M5.8 B2).
static func world_stems(
	conc: Concession, base_rate: float, felled: float, logs_per_tree: float
) -> float:
	return conc.world_rate(base_rate, felled) * logs_per_tree
