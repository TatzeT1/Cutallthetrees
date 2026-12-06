class_name FactorySite
extends RefCounted
## Lage des Werksgeländes in der Welt (Rest der alten Werks-Darstellung `FactoryVisual`, Paket B1).
## Das Raster beginnt mit seiner Südwest-Ecke bei [constant SITE_ORIGIN] (Welt-x/z, vermessen mit
## `tools/factory_site.gd`; seit M5.13 die Südwest-Ecke des Baulands der Karte, X 80…240 /
## Z 30…190, eben, `manifest.json` `factory_site`). Reine Logik ohne Nodes. Das Werk in der Welt
## (F3) zieht mit Paket B4/B8 in die Basis um; dann entfällt dieses Gelände.

## Südwest-Ecke des Werksrasters in Weltmetern (x, z).
const SITE_ORIGIN: Vector2 = Vector2(88.0, 190.0)
## Kantenlänge des größten Werksgeländes (m). Dort liegen keine Stümpfe, Steine und kein Gras.
const SITE_MAX_EDGE_M: float = 144.0


## true, wenn der Weltpunkt (wx, wz) auf dem größten Werksgelände liegt (plus [param margin] m).
static func in_site(wx: float, wz: float, margin: float = 0.0) -> bool:
	return (
		wx >= SITE_ORIGIN.x - margin
		and wx <= SITE_ORIGIN.x + SITE_MAX_EDGE_M + margin
		and wz <= SITE_ORIGIN.y + margin
		and wz >= SITE_ORIGIN.y - SITE_MAX_EDGE_M - margin
	)
