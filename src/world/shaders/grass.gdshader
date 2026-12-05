// Grasbüschel um die Kamera (M5.5 Teil 2, Konzept 6.4): ein MultiMesh mit einem festen Gitter
// aus Büscheln (GrassField). Der Vertex-Shader legt jedes Büschel ringförmig um die Kamera
// (Gitterzelle = Instanz-Nummer modulo Gitter), würfelt Lage, Größe, Drehung und Farbe aus der
// Weltzelle, setzt es auf die Geländehöhe (terrain.gdshaderinc) und blendet es zum Rand aus;
// im Wasser gibt es keins. Kein CPU-Aufwand beim Laufen.
shader_type spatial;
render_mode cull_disabled, specular_disabled;

// Grafik-Stufe (0 Niedrig, 1 Mittel, 2 Hoch; project.godot [shader_globals]). Niedrig: Wind und
// Farbe wie vor der Stylized-AAA-Runde; Mittel: laufende Böen, Wurzel-Schatten, Farbverlauf;
// Hoch: dazu Durchlicht gegen die Sonne, Farbvariation je Gruppe und Reaktion auf Spieler/Fahrzeug.
global uniform float gfx_quality;
// Durchlicht (toon_light.gdshaderinc, TOON_TRANSLUCENT): Anteil je Halm, im Vertex-Shader gesetzt.
varying float v_trans;
#define TOON_TRANSLUCENT
#include "res://src/world/shaders/toon_light.gdshaderinc"
#include "res://src/world/shaders/terrain.gdshaderinc"
#include "res://src/world/shaders/chase_cut.gdshaderinc"

uniform vec3 col_base : source_color = vec3(0.2, 0.52, 0.16);
uniform vec3 col_tip : source_color = vec3(0.62, 0.86, 0.3);
uniform vec3 col_dry : source_color = vec3(0.93, 0.71, 0.36);
// Gitter: Zellen je Kante, Zellweite (m), Kamera-Zelle (lokal, ganzzahlig).
uniform float grid_cells = 56.0;
uniform float grid_step = 1.0;
uniform vec2 grid_center = vec2(0.0);
// Ausblenden zwischen diesen Abständen (m).
uniform vec2 fade = vec2(18.0, 27.0);
// Trockenheit (WorldMood.ground_state): Spitzen werden ockerfarben.
uniform float dryness = 0.0;
// Befestigte Flächen ohne Gras (Weltmeter): Parkplatz und Flugfeld (Mitte xy, halbe Kanten zw),
// Straßen und Gehwege der Werkssiedlung (halbe Breite, Beginn der Zufahrt; Lage aus terrain_pad).
uniform vec4 free_park = vec4(0.0);
uniform vec4 free_runway = vec4(0.0);
uniform vec2 free_roads = vec2(0.0, 1.0e9);
// Werksgelände (M5.7 Teil 3, FactoryVisual.in_site): Mitte xy, halbe Kanten zw.
uniform vec4 free_factory = vec4(0.0);
// Begehbare Gebäude (Playtest-Runde 2, Paket W): Grundstücke der Siedlung hinter den Gehwegen
// (Tiefe in m) und die Grundrisse im Basislager (Mitte xy, halbe Kanten zw; Drehung cos/sin).
uniform float free_lots = 0.0;
uniform vec4 free_bldg[6];
uniform vec2 free_bldg_rot[6];
// Geräumte und überbaute Flächen des Werks (M5.11 Teil 3): Mitte xy, halbe Kanten zw.
uniform vec4 free_clear[12];

bool g_paved(vec2 w) {
	if (all(lessThan(abs(w - free_park.xy), free_park.zw))
			|| all(lessThan(abs(w - free_runway.xy), free_runway.zw))
			|| all(lessThan(abs(w - free_factory.xy), free_factory.zw))) {
		return true;
	}
	for (int i = 0; i < 6; i++) {
		vec2 d = w - free_bldg[i].xy;
		vec2 c = free_bldg_rot[i];
		vec2 l = vec2(d.x * c.x - d.y * c.y, d.x * c.y + d.y * c.x);
		if (all(lessThan(abs(l), free_bldg[i].zw))) {
			return true;
		}
	}
	for (int i = 0; i < 12; i++) {
		if (all(lessThan(abs(w - free_clear[i].xy), free_clear[i].zw))) {
			return true;
		}
	}
	vec2 q = abs(w - terrain_pad.xy);
	bool main_road = q.y < free_roads.x + free_lots && q.x < terrain_pad.z;
	bool cross_road = q.x < free_roads.x && w.y > free_roads.y
		&& w.y < terrain_pad.y + terrain_pad.w;
	return main_road || cross_road;
}

// Blender-Karte (M5.13, TerrainLook.apply_masks): kein Gras auf Sand, Schlamm, Wegen, Fels und im Bach.
uniform sampler2D terrain_masks : filter_linear_mipmap;
uniform sampler2D terrain_water_tex : filter_linear_mipmap;

// Anteil (0..1), zu dem die Karte am Weltpunkt w keinen Graswuchs zulässt.
float g_bare(vec2 w) {
	if (terrain_map_on < 0.5) {
		return 0.0;
	}
	float full = 2.0 * terrain_map_info.z;
	float px_n = full / 4.0 + 1.0;
	vec2 uv = (w + vec2(terrain_map_info.z)) / full * ((px_n - 1.0) / px_n) + vec2(0.5 / px_n);
	vec4 m = textureLod(terrain_masks, uv, 0.0);
	vec4 wt = textureLod(terrain_water_tex, uv, 0.0);
	float v = max(max(smoothstep(0.2, 0.45, m.a), smoothstep(0.25, 0.5, m.g)), smoothstep(0.25, 0.5, m.b));
	v = max(v, smoothstep(0.2, 0.45, m.r));
	return max(v, smoothstep(0.1, 0.3, wt.g));
}

varying vec3 tint;

float g_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float g_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(g_hash(i), g_hash(i + vec2(1.0, 0.0)), u.x),
		mix(g_hash(i + vec2(0.0, 1.0)), g_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	// Gitter-Index der Instanz steht in ihrer Verschiebung (0 … grid_cells − 1).
	vec2 idx = MODEL_MATRIX[3].xz;
	vec2 lo = grid_center - floor(grid_cells * 0.5);
	vec2 cell = lo + mod(idx - lo, grid_cells);
	vec2 wcell = cell + floor(world_origin / grid_step);
	vec2 jit = vec2(g_hash(wcell), g_hash(wcell + 17.3)) - 0.5;
	vec2 base = (cell + 0.5 + jit * 0.9) * grid_step;
	float d = distance(base, CAMERA_POSITION_WORLD.xz);
	// Büschel in Gruppen (Rauschen über ~7 m), dazwischen kahle Stellen.
	float clump = g_noise(wcell / 7.0 + 31.7);
	// Direkt vor der Kamera kein Büschel (ein Halm würde das halbe Bild füllen).
	float s = (1.0 - smoothstep(fade.x, fade.y, d)) * smoothstep(0.9, 1.8, d);
	s *= mix(0.5, 1.15, g_hash(wcell + 5.1));
	s *= smoothstep(0.32, 0.5, clump);
	if (gfx_quality > 0.5) {
		// Trockene Welt: lichter (einzelne Büschel fehlen), niedriger.
		s *= step(dryness * 0.55, g_hash(wcell + 13.0)) * mix(1.0, 0.78, dryness);
	}
	float h = terrain_height(base);
	if (h < terrain_water_at(base + world_origin) + 0.08 || h > terrain_zones.z - 150.0 || g_hash(wcell + 9.7) < 0.15
			|| g_paved(base + world_origin)) {
		s = 0.0;
	}
	s *= 1.0 - g_bare(base + world_origin);
	float a = g_hash(wcell + 3.3) * 6.2831;
	vec3 v = VERTEX * s;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz;
	float tip = UV.y;
	float gust = 0.0;
	v_trans = 0.0;
	if (gfx_quality < 0.5) {
		// Wind an der Spitze.
		v.xz += vec2(0.7, 0.4) * sin(TIME * 1.7 + base.x * 0.35 + base.y * 0.2) * 0.06 * UV.y * s;
	} else {
		// Böen laufen als Wellenfront über das Feld (Weltkoordinaten: Phase springt beim Ursprung nicht);
		// dazwischen wiegen die Halme leise, an der Gust-Front legen sie sich um und blitzen heller.
		vec2 wpos = base + world_origin;
		vec2 wd = vec2(0.87, 0.5);
		float front = g_noise((wpos - wd * TIME * 4.0) / 16.0) * 0.7 + g_noise((wpos - wd * TIME * 6.5) / 5.0 + 3.0) * 0.3;
		gust = smoothstep(0.45, 0.8, front);
		float sway = sin(TIME * 1.7 + wpos.x * 0.35 + wpos.y * 0.2) * 0.05 + sin(TIME * 3.3 + wpos.x * 0.9 + wpos.y * 0.5) * 0.015;
		float flutter = sin(TIME * 7.0 + wcell.x * 1.7 + wcell.y * 2.3) * 0.03 * gust;
		float bend = (sway + gust * (0.07 + flutter)) * tip * tip * 1.3 * s;
		v.xz += wd * bend + vec2(-wd.y, wd.x) * sway * 0.4 * tip * s;
		v.y -= abs(bend) * 0.5;
		if (gfx_quality > 1.5) {
			// Spieler: Halme weichen aus, wenn man hindurchgeht; Fahrzeug: sie legen sich um.
			vec2 pc = CAMERA_POSITION_WORLD.xz;
			float on_foot = 1.0 - smoothstep(2.5, 4.0, CAMERA_POSITION_WORLD.y - h);
			float pk = (1.0 - smoothstep(0.9, 2.8, distance(base, pc))) * on_foot;
			vec2 pd = normalize(base - pc + vec2(1e-4));
			v.xz += pd * pk * 0.3 * tip * tip * s;
			v.y -= pk * 0.18 * tip * s;
			if (chase_eye.w > 0.0) {
				vec2 vt = chase_target.xz;
				float vk = 1.0 - smoothstep(1.8, 4.4, distance(base, vt));
				v.xz += normalize(base - vt + vec2(1e-4)) * vk * 0.5 * tip * tip * s;
				v.y -= vk * 0.3 * tip * s;
			}
			v_trans = 1.6 * tip * s;
		}
	}
	vec3 wp = vec3(base.x, h, base.y) + v;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
	NORMAL = normalize((inverse(MODEL_MATRIX) * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	vec3 tip_col = mix(col_tip, col_dry, dryness * 0.7);
	vec3 root_col = col_base;
	if (gfx_quality > 0.5) {
		// Trockenes Gras: gelblich schon an der Wurzel, die Spitzen ocker.
		root_col = mix(col_base, col_base * vec3(1.45, 1.2, 0.55), dryness * 0.5);
	}
	tint = mix(root_col, tip_col, UV.y) * mix(0.85, 1.12, g_hash(wcell + 7.7));
	if (gfx_quality > 0.5) {
		// Dunkler Wurzelfuß (Selbstverschattung), Farbvariation je Gruppe, helle Gust-Front.
		tint *= mix(0.6, 1.0, smoothstep(0.0, 0.5, UV.y));
		tint *= mix(vec3(1.06, 1.0, 0.88), vec3(0.94, 1.04, 1.02), g_noise(wcell / 3.0 + 9.0));
		tint += gust * UV.y * vec3(0.05, 0.07, 0.02) * s;
	}
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
}
