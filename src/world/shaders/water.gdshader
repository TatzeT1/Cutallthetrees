// Seen und Flussarme (M5.5 Teil 2, Konzept 6.4; Grafik-Runde 2026-12-05): eine flache Scheibe auf
// dem Wasserspiegel, die der Kamera folgt (WaterSurface). Dies ist die Fassung für Niedrig und
// Mittel: deckend, ohne Tiefen- und Bildschirmtextur (kein Zusatzaufwand im Renderer). Hoch nutzt
// water_high.gdshader. Der gemeinsame Körper steht in water_body.gdshaderinc.
shader_type spatial;

#include "res://src/world/shaders/water_body.gdshaderinc"
