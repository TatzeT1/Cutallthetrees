// Wasser, Stufe Hoch (Grafik-Runde 2026-12-05): wie water.gdshader, dazu Vertex-Wellen, Tiefen-
// textur (Kontaktschaum) und Refraktion des Grundes. Liest die Bildschirm- und Tiefentextur,
// deshalb zeichnet es im Transparenz-Durchgang (depth_draw_always schreibt die Tiefe trotzdem).
shader_type spatial;
render_mode depth_draw_always;

#define WATER_HIGH
#include "res://src/world/shaders/water_body.gdshaderinc"
