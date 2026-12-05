// Boden der Ego-Welt (M3 Teil B, Cartoon-Look M5): Waldboden, Rodungsfläche und
// Kronendach-Impostor über alle Größenordnungen; seit der kompakten Welt (M5.5b Teil 3) ein
// Konzessionsgebiet mit Nachwuchs-Plantagen, Werkssiedlung und Bergwald ringsum. Das Rodungsmuster ist dieselbe Formel wie ClearingPattern.gain()
// (src/core/clearing_pattern.gd); diese Parameter setzt ForestRenderer aus shader_params(),
// alle Farben aus Palette.ground_shader_params() (src/core/palette.gd).
//
// M5: klare, flächige Farben statt Rauschen (Cartoon), Kanten geglättet nach Bildpunkt-
// größe (keine Treppen, kein Flimmern), Felder als Patchwork mit hellen Wegen, Kronendach
// mit Licht- und Schattenseite, Wolkenschatten, Atmosphären-Dunst am Erdrand, Toon-Licht.
//
// M5.5 Teil 2 (Gelände): zwei Netze mit diesem Material. Netze mit UV.x = 1 sind die
// Geometrie-Clipmap (TerrainClipmap): Der Vertex-Shader setzt die Höhe aus
// terrain.gdshaderinc, mittelt an den Ringrändern (keine Risse) und rechnet die Normale.
// Das Polar-Netz (UV.x = 0) liegt flach 60 m tiefer und zeichnet nur außerhalb der Clipmap
// (Loch über clip_outer). Bodenbild: vier ambientCG-Fotos liefern nur Helligkeit (drei Stufen)
// unter den Palettenfarben – Waldboden, Gras, trockene Rodung, Fels an steilen Hängen –, dazu
// ein dunkler, feuchter Uferstreifen; das Detail blendet bis 80 m aus.
shader_type spatial;
render_mode specular_disabled;

#include "res://src/world/shaders/toon_light.gdshaderinc"
#include "res://src/world/shaders/clouds.gdshaderinc"
#include "res://src/world/shaders/terrain.gdshaderinc"

// Wetter (M5.13 Punkt 4, SkyView): Nässe der Flächen und Leucht-Anteil (nachts/Gewitter).
global uniform float sky_wet;
global uniform float sky_lamp;
// Grafik-Stufe (0 Niedrig, 1 Mittel, 2 Hoch; project.godot [shader_globals]): Niedrig rechnet
// exakt wie vor der Stylized-AAA-Runde, Mittel Nah-Detail ohne Wurzeln, Steine, Pfützen und
// Risse, Hoch alles.
global uniform float gfx_quality;

// Clipmap: halbe Kante eines Rings in Zellen; Loch des Polar-Netzes: Mitte (lokal), halbe Kante.
uniform float clip_half_cells = 32.0;
// Geomorphing (Paket W3): Anfang und Ende als Anteil der halben Ringkante (ClipmapMorph).
uniform vec2 clip_morph = vec2(0.62, 0.9);
uniform vec3 clip_outer = vec3(0.0, 0.0, -1.0);
// Höhe des Polar-Netzes (unter allem Gelände).
uniform float polar_drop = -60.0;
// Helligkeitskarte (R Waldboden, G Gras, B trockene Rodung, A Fels), siehe TerrainLook.
uniform sampler2D ground_luma : filter_linear_mipmap, repeat_enable;
// Bodenbild bis zu diesem Abstand (m), danach ausgeblendet (x = Beginn, y = Ende).
uniform vec2 luma_fade = vec2(40.0, 80.0);
uniform vec3 col_shore : source_color = vec3(0.36, 0.3, 0.2);
// Blender-Karte (M5.13, TerrainLook.apply_masks): R Fels, G Schlamm, B Weg/Platz, A Sand (masks) und
// R Wassertiefe, G Fließgewässer (water), beide 4 m/px über die ganze Karte.
uniform sampler2D terrain_masks : filter_linear_mipmap;
uniform sampler2D terrain_water_tex : filter_linear_mipmap;
uniform vec3 col_sand : source_color = vec3(0.86, 0.78, 0.58);
uniform vec3 col_trail : source_color = vec3(0.62, 0.46, 0.3);
uniform vec3 col_cliff : source_color = vec3(0.86, 0.56, 0.4);
// Höhenstufen (Nachtrag 6.1b): Gebirgsfels, Hochgras über der Baumgrenze, Bergnebelwald-Ton,
// Wasserfall; Schnee ist col_snow, Seen col_lake.
uniform vec3 col_mountain_rock : source_color = vec3(0.6, 0.58, 0.66);
// Kalkstein der Schlucht des Nebenflusses (Paket W2), passend zu den Klippen des Dschungel-Kits.
uniform vec3 col_ravine_rock : source_color = vec3(0.37, 0.41, 0.34);
uniform vec3 col_alpine : source_color = vec3(0.62, 0.74, 0.44);
uniform vec3 col_cloud_forest : source_color = vec3(0.16, 0.48, 0.42);
uniform vec3 col_waterfall : source_color = vec3(0.72, 0.93, 1.0);
uniform vec3 col_lake : source_color = vec3(0.1, 0.48, 0.86);
// Wasserfälle am Tafelberg (Paket Q, H5; Waterfalls.shader_params): je Fall Strahl aus einer
// Mitte (waterfall_center; Richtung x, z, Abstand der Kante, des Fußes) und (halbe Breite, Fuß-Höhe,
// Kanten-Höhe, aktiv); dazu halbe Breite und Länge des Bachs oben, Radius des Beckens.
uniform vec4 waterfall_ray[5];
uniform vec4 waterfall_info[5];
uniform vec2 waterfall_center[5];
uniform vec3 waterfall_shape = vec3(2.6, 55.0, 13.0);
// 1 = der Fall ist ein Netz (WaterfallSheets): der Boden malt nur die nasse, dunkle Wand.
uniform float waterfall_sheet = 0.0;
// 1 = Bäche sind Wasserbänder (MapStreams): kein aufgemalter Streifen.
uniform float map_stream_mesh = 0.0;

uniform float amazon_radius = 1331706.0;
uniform float spoke_angles[5];
// Länge jeder Hauptstraße (m; ClearingPattern.spoke_len): mit der Karte endet sie vor Fluss und Tepui.
uniform float spoke_len[5];
uniform float branch_phases[5];
uniform float outline_coef[15];
uniform float outline_norm = 1.0;
uniform float wave_coef[12];
uniform float spoke_gain = 0.85;
uniform float spoke_half_width = 0.022;
uniform float branch_step = 0.19885;
uniform float branch_gain = 0.55;
uniform float branch_half_width = 0.014;
uniform float branch_length = 0.24;
uniform vec2 detail_fade = vec2(0.3, 0.85);
// Wellen und Straßen erst ab diesen Radien (m), innen ein glatter Kreis (ClearingPattern).
uniform vec2 near_fade = vec2(40.0, 160.0);
uniform vec2 outline_blend = vec2(0.004, 0.4);
// Rodungsradius ρ(gefällt + Start-Lichtung) in Metern.
uniform float clear_radius = 8.0;
// Nachwuchs (M5.5b Teil 3, Concession.plant_bounds als Radien): Plantage bei eff ≤ x und bei
// y < eff ≤ z; −1 = Bereich leer.
uniform vec3 plant_radii = vec3(-1.0);
// Betriebsgelände um das Basislager: dort wächst nie etwas nach (Radius, Concession.keep).
uniform float plant_keep = 0.0;
// Frisch geschlagener Saum an der Front (M5.5 Teil 4, Konzept 5.3): 1–2 Bildpunkte heller,
// nur aus der Höhe, damit die Bewegung der Front auch aus 5 km sichtbar ist.
uniform float front_seam = 1.0;
uniform vec3 col_seam : source_color = vec3(0.97, 0.86, 0.58);
// Innerhalb stehen Einzelbäume (Boden = Waldboden), außerhalb Kacheln/Kronendach.
// Einzelbaum-Radius um die Kamera (m): innen Waldboden, außen Kronendach-Impostor.
uniform float trees_radius = 360.0;
uniform float earth_radius = 6371000.0;
// Welt-Feedback (WorldMood): Bodenfarbe der Rodung an der Front und auf altem Rodungsland,
// Zustand 0 = Gras, 0,5 = Ocker, 1 = Terrakotta-Sand.
uniform vec3 ground_fresh : source_color = vec3(0.6, 0.82, 0.3);
uniform vec3 ground_old : source_color = vec3(0.75, 0.78, 0.33);
uniform float ground_state = 0.0;
// Wolkenschatten (0 = aus) und Höhe der Wolkenschicht (m); Sonnenrichtung zur Sonne hin.
uniform float cloud_shadow = 0.0;
uniform float cloud_height = 2600.0;
uniform vec3 sun_dir = vec3(0.35, 0.7, 0.6);
// Atmosphären-Dunst am Erdrand (aus großer Höhe), 0 = aus.
uniform float limb_haze = 0.0;
// Dunst vor der Fernebene (Paket W3): Anfang, Ende (m Abstand zur Kamera; 0 = aus), Farbe =
// Horizontfarbe des Himmels (WorldLook).
uniform vec2 far_haze = vec2(0.0);
uniform vec3 haze_color : source_color = vec3(0.78, 0.95, 0.93);
uniform vec3 limb_color : source_color = vec3(0.45, 0.72, 1.0);

// Palette (Palette.ground_shader_params()).
uniform vec3 col_floor : source_color = vec3(0.26, 0.45, 0.17);
// Lehm der Kahlfläche: feucht (frisch) und trocken (alt).
uniform vec3 col_loam_wet : source_color = vec3(0.55, 0.38, 0.25);
uniform vec3 col_loam_dry : source_color = vec3(0.77, 0.6, 0.4);
uniform vec3 col_soil : source_color = vec3(0.86, 0.53, 0.26);
uniform vec3 col_soil_red : source_color = vec3(0.82, 0.36, 0.22);
uniform vec3 col_pasture : source_color = vec3(0.72, 0.87, 0.35);
uniform vec3 col_soy : source_color = vec3(0.98, 0.85, 0.4);
uniform vec3 col_stump : source_color = vec3(0.55, 0.34, 0.2);
uniform vec3 col_leaf_deep : source_color = vec3(0.1, 0.5, 0.29);
uniform vec3 col_leaf_mid : source_color = vec3(0.2, 0.66, 0.28);
uniform vec3 col_leaf_light : source_color = vec3(0.58, 0.85, 0.27);
uniform vec3 col_leaf_teal : source_color = vec3(0.07, 0.6, 0.5);
uniform vec3 col_bloom_pink : source_color = vec3(0.96, 0.47, 0.72);
uniform vec3 col_bloom_yellow : source_color = vec3(1.0, 0.83, 0.25);
uniform vec3 col_savanna : source_color = vec3(0.78, 0.82, 0.34);
uniform vec3 col_savanna_dry : source_color = vec3(0.92, 0.78, 0.38);
uniform vec3 col_rock : source_color = vec3(0.66, 0.5, 0.45);
uniform vec3 col_snow : source_color = vec3(0.97, 0.98, 1.0);
uniform vec3 col_ocean : source_color = vec3(0.07, 0.36, 0.8);
uniform vec3 col_ocean_shallow : source_color = vec3(0.18, 0.8, 0.88);
uniform vec3 col_surf : source_color = vec3(0.86, 0.97, 1.0);
uniform vec3 col_river : source_color = vec3(0.2, 0.7, 0.95);
uniform vec3 col_road : source_color = vec3(0.99, 0.92, 0.74);

varying vec3 world_pos;
varying vec3 world_nrm;
varying float clip_mode;
// Geländehöhe ohne Erdkrümmung (für Höhenstufen und Seen).
varying float ground_h;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.103, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash12(i);
	float b = hash12(i + vec2(1.0, 0.0));
	float c = hash12(i + vec2(0.0, 1.0));
	float d = hash12(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Glatte Schwelle mit Kantenbreite w (in Einheiten von x): klar, aber ohne Treppen.
float aastep(float edge, float x, float w) {
	float h = max(w, 1e-4);
	return smoothstep(edge - h, edge + h, x);
}

// Foto-Helligkeit in drei klaren Stufen (Cartoon statt Foto).
float luma_steps(float l) {
	return 0.86 + 0.14 * smoothstep(0.38, 0.44, l) + 0.12 * smoothstep(0.6, 0.66, l);
}

// Sichtbarkeit eines Musters mit Zellgröße s bei px Metern je Bildpunkt.
float lod_vis(float px, float s) {
	return 1.0 - smoothstep(0.08, 0.35, px / s);
}

// Rauschwert an Maßstab s, unterhalb weniger Bildpunkte durch den Mittelwert ersetzt.
float lnoise(vec2 p, float s, float px) {
	return mix(0.5, vnoise(p / s), lod_vis(px, s));
}

// Nächster Zellpunkt: xy = Vektor vom Punkt zum Zellpunkt (Zelleinheiten), z = Abstand,
// w = Zufallswert der Zelle.
vec4 voronoi(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float best = 8.0;
	vec2 bd = vec2(0.0);
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash22(i + g);
			vec2 d = g + 0.15 + o * 0.7 - f;
			float dd = dot(d, d);
			if (dd < best) {
				best = dd;
				bd = d;
				id = hash12(i + g + 17.0);
			}
		}
	}
	return vec4(bd, sqrt(best), id);
}

float outline_f(float th) {
	float o = 1.0;
	for (int i = 0; i < 5; i++) {
		o += outline_coef[i * 3] * cos(outline_coef[i * 3 + 1] * th + outline_coef[i * 3 + 2]);
	}
	return o * outline_norm;
}

float road_gain(float r, float th, int k) {
	float d = mod(th - spoke_angles[k] + PI, TAU) - PI;
	if (abs(d) >= PI * 0.5) {
		return 0.0;
	}
	float sd = sin(d);
	float lam = sd / spoke_half_width;
	float best = spoke_gain * exp(-lam * lam);
	float a = r * cos(d);
	float lateral = abs(r * sd);
	float open = 1.0 - smoothstep(spoke_len[k] - 80.0, spoke_len[k], a);
	best *= open;
	if (a > 1e-6) {
		float j = round((log(a) - branch_phases[k]) / branch_step);
		float s = exp(j * branch_step + branch_phases[k]);
		float along = (a - s) / (s * branch_half_width);
		float reach = 1.0 - lateral / (s * branch_length);
		if (reach > 0.0) {
			best = max(best, branch_gain * exp(-along * along) * reach * open);
		}
	}
	return best;
}

float gain_f(float r, float th) {
	float ra = amazon_radius;
	float u = log(max(r, 1e-6));
	float detail = (1.0 - smoothstep(detail_fade.x * ra, detail_fade.y * ra, r))
		* smoothstep(near_fade.x, near_fade.y, r);
	float lo = log(outline_blend.x * ra);
	float hi = log(outline_blend.y * ra);
	float blend = smoothstep(0.0, 1.0, (u - lo) / (hi - lo));
	float shape = mix(1.0, outline_f(th), blend);
	float wave = 0.0;
	for (int w = 0; w < 3; w++) {
		wave += wave_coef[w * 4] * sin(wave_coef[w * 4 + 1] * th + wave_coef[w * 4 + 2] * u + wave_coef[w * 4 + 3]);
	}
	float road = 0.0;
	for (int k = 0; k < 5; k++) {
		road = max(road, road_gain(r, th, k));
	}
	return shape * (1.0 + detail * wave) * (1.0 + detail * road);
}

// Linie mit Breite w (m) bei Abstand dist (m): mindestens etwa ein Bildpunkt breit, unterhalb
// davon schwächer statt flimmernd.
float line_mask(float dist, float w, float px) {
	float ww = max(w, px * 1.1);
	float fade = mix(0.5, 1.0, clamp(w / (px * 1.1), 0.0, 1.0));
	return (1.0 - smoothstep(ww * 0.5 - px * 0.5, ww * 0.5 + px * 0.5, dist)) * fade;
}

// Eine Erdstraße quer zur Entfernung dist (m), Breite w (m): x = Fahrbahn, y = dunklerer
// Randstreifen, z = Fahrspuren (nur aus der Nähe).
vec3 road_profile(float dist, float w, float px) {
	float core = line_mask(dist, w, px);
	float verge = max(line_mask(dist, w * 1.5, px) - core, 0.0) * lod_vis(px, w * 2.0);
	float tv = lod_vis(px, w * 0.5);
	float tracks = 0.0;
	if (tv > 0.001) {
		tracks = line_mask(abs(dist - w * 0.24), w * 0.12, px) * tv * core;
	}
	return vec3(core, verge, tracks);
}

// Erdstraßen auf gerodetem Land (ab ~250 m Rodungsradius, also ab Stufe 3): Hauptstraßen
// entlang der Speichen (9 m) als helle Pisten; x = Fahrbahn, y = dunklerer Randstreifen,
// z = Fahrspuren, w = Rückegassen der Fischgräte. Die Rückegassen (Paket Q, M2) sind keine
// hellen Striche mehr (aus der Höhe wirkten sie wie ein Debug-Raster), sondern dunklere,
// aufgewühlte Erdbahnen mit zwei Reifenspuren: leicht geschwungen, am Ende auslaufend, je
// Gasse etwas anders breit.
vec4 roads(float r, float th, float px, float q) {
	vec4 m = vec4(0.0);
	for (int k = 0; k < 5; k++) {
		float d = mod(th - spoke_angles[k] + PI, TAU) - PI;
		if (abs(d) >= PI * 0.5) {
			continue;
		}
		float lateral = abs(r * sin(d));
		float a = r * cos(d);
		m.xyz = max(m.xyz, road_profile(lateral, 9.0, px));
		if (a > 1.0) {
			float j = round((log(a) - branch_phases[k]) / branch_step);
			float sj = exp(j * branch_step + branch_phases[k]);
			float reach = sj * branch_length;
			// Seitenstraßen nur im äußeren Teil der Rodung (innen ist alles Fläche); hinter der
			// Front bleiben sie als Pisten sichtbar, damit die Fischgräte lesbar ist.
			if (lateral < reach && q > 0.3) {
				float seed = j * 7.13 + float(k) * 3.7;
				float bend = (vnoise(vec2(lateral / 55.0, seed)) - 0.5) * 14.0;
				float w = 6.0 * mix(0.8, 1.2, hash12(vec2(seed, 1.0)));
				w *= 1.0 - 0.45 * smoothstep(0.55, 1.0, lateral / reach);
				vec3 trail = road_profile(abs(a + bend - sj), w, px);
				float fade = smoothstep(0.3, 0.6, q) * (1.0 - smoothstep(0.8, 1.0, lateral / reach));
				m.w = max(m.w, trail.x * fade * 0.8);
				m.z = max(m.z, trail.z * fade);
			}
		}
	}
	return m;
}

vec3 leaf_color(float id) {
	if (id < 0.3) {
		return col_leaf_mid;
	} else if (id < 0.55) {
		return col_leaf_light;
	} else if (id < 0.8) {
		return col_leaf_deep;
	}
	return col_leaf_teal;
}

// Kronen-Kuppeln von 3,8 km bis 24 m über der Grundfarbe [param c] mit Licht- und
// Schattenseite und dunkler Fuge, vereinzelt Blütenkronen; [param color_amt] = Anteil der
// eigenen Kronenfarbe (Fernwald: gedämpft). Jede Ebene blendet unter wenigen Bildpunkten aus.
vec3 crowns(vec2 p, float px, vec3 c, float color_amt, int first) {
	vec2 sun2 = normalize(sun_dir.xz + vec2(1e-4));
	float scale = 3800.0 / pow(5.4, float(first));
	for (int k = first; k < 4; k++) {
		float vis = lod_vis(px, scale);
		if (vis > 0.001) {
			vec4 v = voronoi(p / scale + float(k) * 7.31);
			// Kuppel: Normale zeigt vom Zellpunkt weg; Sonnenseite hell, Gegenseite dunkler.
			float facing = dot(-v.xy, sun2) / max(v.z, 0.05);
			float lit = smoothstep(-0.25, 0.25, facing * v.z * 2.2);
			float seam = smoothstep(0.42, 0.62, v.z);
			vec3 tint = mix(c, leaf_color(v.w), (k >= 2 ? 1.0 : 0.5) * color_amt);
			vec3 crown = mix(tint * 0.78, tint * 1.12, lit);
			if (k >= 2 && v.w > 0.94) {
				crown = mix(crown, v.w > 0.97 ? col_bloom_pink : col_bloom_yellow, 0.7 * color_amt);
			}
			crown *= 1.0 - seam * 0.35;
			c = mix(c, crown, vis * (k >= 2 ? 0.9 : 0.6) * mix(0.6, 1.0, color_amt));
		}
		scale /= 5.4;
	}
	return c;
}

// Kronendach von oben (Cartoon): großräumig vier klar abgesetzte Grüntöne (posterisiertes
// Rauschen), darin Kronen-Kuppeln von 3,8 km bis 24 m mit Licht- und Schattenseite und
// dunkler Fuge, vereinzelt Blütenkronen. Jede Ebene blendet unter wenigen Bildpunkten aus.
vec3 canopy(vec2 p, float px) {
	float big = vnoise(p / 70000.0) * 0.5 + lnoise(p, 21000.0, px) * 0.3 + lnoise(p + 7.7, 6500.0, px) * 0.2;
	float bw = clamp(px / 6500.0 * 0.6, 0.015, 0.12);
	vec3 c = mix(col_leaf_deep, col_leaf_mid, aastep(0.4, big, bw));
	c = mix(c, col_leaf_light, aastep(0.62, big, bw) * 0.85);
	float teal = vnoise(p / 45000.0 + 3.3) * 0.7 + lnoise(p - 3.1, 9000.0, px) * 0.3;
	c = mix(c, col_leaf_teal, aastep(0.66, teal, bw) * 0.8);
	return crowns(p, px, c, 1.0, 0);
}

// Nah-Detail (Stylized-AAA): Anteil 0..1, ab Stufe Mittel und aus der Nähe; blendet zwischen
// 28 und 70 m aus (danach ist es der ruhige Mittelwert wie bisher, kein Flimmern).
float near_k(float cam_d) {
	return gfx_quality > 0.5 ? 1.0 - smoothstep(28.0, 70.0, cam_d) : 0.0;
}

// Höhenfeld der Feinstruktur (Laubstreu, Erdklumpen) nur für Licht, 0..1.
float relief_h(vec2 p, float cleared) {
	float litter = vnoise(p * 3.1) * 0.6 + vnoise(p * 7.3 + 4.0) * 0.4;
	float clod = vnoise(p * 2.2 + 9.0) * 0.65 + vnoise(p * 6.1) * 0.35;
	return mix(litter, clod, cleared);
}

// Abstand zur nächsten Zellgrenze (Zelleinheiten, Differenz der zwei nächsten Punkte) für
// Trockenrisse; y = Zufallswert der Zelle.
vec2 voro_edge(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash22(i + g);
			float d = length(g + 0.1 + o * 0.8 - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = hash12(i + g + 5.5);
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(d2 - d1, id);
}

// Waldboden unter den Einzelbäumen: dunkles Moosgrün mit helleren Flecken; aus der Nähe mit
// der Helligkeit des Waldboden-Fotos ([param lum], schon gestuft, 1 = neutral). Nah (ab Stufe
// Mittel): Laubstreu, bei Hoch dazu Wurzeln, Steine und feuchte Stellen mit Pfützen-Glanz; mit
// dem Bodenzustand wird er erdiger. rgb = Farbe, a = Glanz (Pfützen, 0..1).
vec4 forest_floor(vec2 p, float px, float lum, float cam_d) {
	float n = lnoise(p, 2.3, px) * 0.6 + lnoise(p, 9.0, px) * 0.4;
	vec3 c = col_floor * mix(0.86, 1.14, aastep(0.52, n, 0.06)) * lum;
	float gloss = 0.0;
	float nk = near_k(cam_d);
	if (nk > 0.001) {
		float dry = ground_state;
		vec2 sun2 = normalize(sun_dir.xz + vec2(1e-4));
		c *= 1.0 + 0.07 * nk;
		// Trockenheit: das Moos weicht, der Boden wird erdiger.
		c = mix(c, mix(col_loam_wet, col_loam_dry, 0.5) * lum * 0.8, dry * 0.38 * nk);
		// Laubstreu: viele kleine, unregelmäßige Blätter (um 0,22 m), olivbraun aus der Bodenfarbe, schwacher Kontrast.
		float lv = lod_vis(px, 0.22) * nk;
		if (lv > 0.001) {
			vec2 lp = p / 0.22 + (vec2(vnoise(p / 0.3), vnoise(p / 0.3 + 4.4)) - 0.5) * 0.9;
			vec2 li = floor(lp);
			float lh = hash12(li + 3.7);
			float la = hash12(li + 12.1) * 6.2832;
			vec2 ld = fract(lp) - (hash22(li) * 0.4 + 0.3);
			ld = mat2(vec2(cos(la), sin(la)), vec2(-sin(la), cos(la))) * ld * vec2(1.0, mix(1.6, 3.0, hash12(li + 9.1)));
			float leaf = (1.0 - smoothstep(0.1, 0.2, length(ld))) * step(0.1, hash12(li + 7.7));
			float kind = hash12(li + 21.3);
			vec3 brown = mix(col_floor * 0.8, col_loam_dry * 0.62, 0.55);
			vec3 olive = col_floor * 1.3 + vec3(0.02, 0.02, 0.0);
			vec3 lc = mix(brown, olive, smoothstep(0.35 + dry * 0.35, 0.8, kind));
			lc *= mix(0.85, 1.12, lh);
			c = mix(c, lc * lum, leaf * lv * 0.8);
		}
		if (gfx_quality > 1.5) {
			// Wurzeln: geschwungene Linien dort, wo Rauschen es zulässt, mit hellem Grat.
			float rv = lod_vis(px, 0.4) * nk;
			if (rv > 0.001) {
				vec2 rp = p + (vec2(vnoise(p / 2.7), vnoise(p / 2.7 + 5.3)) - 0.5) * 1.6;
				float rn = abs(vnoise(rp / 2.1 + 11.0) - 0.5);
				float rm = smoothstep(0.55, 0.7, vnoise(p / 7.0 + 21.0));
				float rw = 0.035;
				float brk = smoothstep(0.35, 0.55, vnoise(p / 1.1 + 14.0));
				float root = (1.0 - smoothstep(rw * 0.5, rw, rn)) * rm * rv * brk;
				float ridge = (1.0 - smoothstep(rw * 0.2, rw * 0.5, abs(rn - rw * 0.2))) * rm * rv * brk;
				c = mix(c, col_floor * 0.55 * lum, root * 0.5);
				c *= 1.0 + ridge * 0.12;
			}
			// Steine: einzelne runde Kiesel mit Schlagschatten und heller Sonnenseite.
			float sv = lod_vis(px, 0.3) * nk;
			if (sv > 0.001) {
				vec2 sp = p / 1.3;
				vec2 si = floor(sp);
				if (hash12(si + 51.0) > 0.78) {
					vec2 sd = fract(sp) - (hash22(si + 9.0) * 0.5 + 0.25);
					float sr = mix(0.05, 0.12, hash12(si + 3.0));
					float dist = length(sd);
					float w = max(px / 1.3, 0.004);
					float stone = 1.0 - smoothstep(sr - w, sr + w, dist);
					float contact = (1.0 - smoothstep(sr, sr * 1.7 + w, dist)) - stone;
					float lit = clamp(dot(sd / max(dist, 1e-3), sun2) * 0.5 + 0.5, 0.0, 1.0) * (1.0 - dist / sr * 0.4);
					vec3 st = mix(col_rock * 0.66, col_loam_dry * 0.8, hash12(si + 17.0) * 0.5) * mix(0.72, 1.22, lit);
					c = mix(c * (1.0 - clamp(contact, 0.0, 1.0) * 0.35 * sv), st, stone * sv);
				}
			}
			// Feuchte Stellen: dunkler und kühler, darin kleine Pfützen mit Himmelsglanz.
			float mo = vnoise(p / 5.5 + 40.0) * 0.7 + lnoise(p + 3.0, 1.7, px) * 0.3;
			float moist = smoothstep(0.58, 0.74, mo) * (1.0 - dry * 0.85) * 0.6;
			moist = max(moist, sky_wet * 0.5);
			c *= mix(1.0, 0.74, moist * nk) * mix(vec3(1.0), vec3(0.93, 1.0, 1.05), moist * nk);
			float pud = smoothstep(0.86 - 0.1 * sky_wet, 0.93 - 0.1 * sky_wet, vnoise(p / 3.4 + 77.0)) * (1.0 - dry) * nk;
			c = mix(c, c * 0.38, pud);
			gloss = pud;
		}
	}
	return vec4(c, gloss);
}

vec3 use_color(float id) {
	if (id < 0.36) {
		return col_pasture;
	} else if (id < 0.6) {
		return col_soy;
	} else if (id < 0.78) {
		return col_soil;
	} else if (id < 0.9) {
		return col_soil_red;
	}
	return ground_old;
}

// Folgenutzung als Patchwork (Cartoon-Landkarte): Betriebe im Ziegelraster 2,4 × 1,6 km mit
// eigener Hauptnutzung, darin Parzellen 600 × 400 m, dazwischen helle Feldwege. Kleiner als
// ein paar Bildpunkte: Mittelwerte (Betrieb, dann Region), damit nichts flimmert.
vec3 fields(vec2 p, float px) {
	vec2 pp = p + vec2(1731.0, -977.0);
	// Grenzen gewellt (handgezeichnet statt Raster; auch aus großer Höhe, sonst Treppen).
	pp += (vec2(vnoise(pp / 2900.0), vnoise(pp / 2900.0 + 9.3)) - 0.5) * 900.0;
	pp += (vec2(vnoise(pp / 9000.0 + 3.1), vnoise(pp / 9000.0 - 6.2)) - 0.5) * 2200.0;
	vec2 fs = vec2(2400.0, 1600.0);
	float row = floor(pp.y / fs.y);
	vec2 fp = vec2(pp.x / fs.x + 0.5 * mod(row, 2.0), pp.y / fs.y);
	vec2 farm_cell = floor(fp);
	vec3 farm = use_color(hash12(farm_cell + 41.0));
	// Regionen (Dutzende km): wärmere oder grünere Gegenden, in klaren Stufen.
	float reg = vnoise(p / 52000.0 + 11.0) * 0.65 + lnoise(p - 4.0, 16000.0, px) * 0.35;
	float rw = clamp(px / 16000.0, 0.02, 0.1);
	vec3 region = mix(col_soil_red, ground_old, aastep(0.38, reg, rw));
	region = mix(region, col_soy, aastep(0.55, reg, rw) * 0.7);
	region = mix(region, col_pasture, aastep(0.68, reg, rw) * 0.75);
	farm = mix(region, farm, 0.7);
	vec2 sub = fract(fp) * vec2(4.0, 4.0);
	vec2 parcel_cell = floor(sub);
	vec3 parcel = mix(farm, use_color(hash12(parcel_cell + farm_cell * 7.0 + 3.0)), 0.3);
	parcel *= 0.95 + 0.1 * hash12(parcel_cell + farm_cell * 3.0);
	vec3 col = mix(farm, parcel, lod_vis(px, 400.0));
	// Feldwege an den Parzellengrenzen (6 m) und breitere an den Betriebsgrenzen (14 m).
	vec2 pe = (0.5 - abs(fract(sub) - 0.5)) * fs / 4.0;
	vec2 fe = (0.5 - abs(fract(fp) - 0.5)) * fs;
	float lane = line_mask(min(pe.x, pe.y), 6.0, px) * lod_vis(px, 400.0);
	float track = line_mask(min(fe.x, fe.y), 14.0, px) * mix(0.4, 0.8, lod_vis(px, 300.0));
	col = mix(col, col_road, max(lane * 0.55, track * 0.7));
	vec3 farm_avg = mix(region, (col_pasture + col_soy + col_soil + col_soil_red + ground_old) * 0.2, 0.35);
	col = mix(mix(region, farm_avg, 0.5), col, lod_vis(px, 700.0));
	return col;
}

// Gerodeter Boden (FORTSCHRITT 7.1: Kahlfläche, Erde und Lehm mit Fahrspuren, kein Grün): frisch
// dunkler, feuchter Lehm, mit dem Alter und dem Bodenzustand trockener und heller; nur weiche,
// großräumige Helligkeitsunterschiede (keine Kleckse), dazu lange Reifenspuren-Paare aus der Nähe.
// Stümpfe auf dem Baumraster, weit hinter der Front das Patchwork der Folgenutzung (nur ohne Karte).
// [param mul] = Nah-Detail (Klumpen, Risse, Staub, Reifenprofil) als Farbfaktor; er wird erst nach
// der Kartenschicht (Sand, Weg, Schlamm) aufgetragen, damit auch dort Risse und Klumpen stehen.
vec4 cleared_ground(vec2 p, float px, float q, float depth_m, float cam_d, vec2 lum, out vec3 mul) {
	float big = lnoise(p + 5.0, 160.0, px);
	// Alter: innen (q klein) bzw. weit hinter der Front älter als an der Front.
	float age = max(smoothstep(0.0, 0.65, 1.0 - q), smoothstep(40.0, 900.0, depth_m) * 0.7);
	age = clamp(age + (big - 0.5) * 0.25, 0.0, 1.0);
	float dry = smoothstep(0.0, 1.0, clamp(age * 0.65 + ground_state * 0.45, 0.0, 1.0));
	vec3 base = mix(col_loam_wet, col_loam_dry, dry) * mix(lum.x, lum.y, 0.6);
	// Weiche Unterschiede: feuchtere, dunklere und trockenere, rötlichere Lehmschläge.
	float soft = lnoise(p + 2.3, 90.0, px) * 0.5 + lnoise(p - 6.1, 700.0, px) * 0.5;
	base *= mix(0.92, 1.07, smoothstep(0.25, 0.75, soft));
	base = mix(base, base * vec3(1.06, 0.93, 0.86), smoothstep(0.45, 0.8, lnoise(p + 8.8, 1500.0, px)) * 0.6);
	vec3 soil = base;
	float rut_m = 0.0;
	float tread = 0.0;
	// Fahrspuren: Reifenspuren-Paare in langen, leicht geschwungenen Bahnen (Rückefahrzeuge).
	float rut_vis = lod_vis(px, 1.1) * (1.0 - smoothstep(60.0, 260.0, cam_d));
	if (rut_vis > 0.001) {
		vec2 rp = p + (vec2(vnoise(p / 160.0), vnoise(p / 160.0 + 7.7)) - 0.5) * 90.0;
		vec2 rd = vec2(0.87, 0.5);
		float cell = dot(rp, vec2(-rd.y, rd.x)) / 15.0;
		float lane = floor(cell);
		float present = step(0.5, hash12(vec2(lane, 3.1)));
		float seg = smoothstep(0.3, 0.5, vnoise(vec2(dot(rp, rd) / 70.0, lane * 1.7)));
		float fx = (fract(cell) - 0.5) * 15.0;
		float rut = line_mask(abs(abs(fx) - 0.95), 0.55, px) * present * seg * rut_vis;
		rut_m = rut;
		// Nah: Profil der Reifen als Fischgräten quer zur Spur.
		tread = smoothstep(0.3, 0.7, abs(fract((dot(rp, rd) + (abs(fx) - 0.95) * 1.7) / 0.3) - 0.5) * 2.0) * lod_vis(px, 0.3);
		soil = mix(soil, soil * vec3(0.6, 0.55, 0.5), rut * 0.75);
	}
	float gloss = 0.0;
	float nk = near_k(cam_d);
	vec3 soil_base = soil;
	mul = vec3(1.0);
	if (nk > 0.001) {
		float dry = smoothstep(0.1, 0.85, ground_state);
		float gv = lod_vis(px, 0.5) * nk;
		// Klumpen und Körnung der Erde.
		float clod = vnoise(p / 0.55 + 3.0) * 0.6 + vnoise(p / 0.21) * 0.4;
		soil *= mix(1.0, mix(0.84, 1.1, smoothstep(0.3, 0.7, clod)), gv);
		soil *= 1.0 + (vnoise(p / 0.13) - 0.5) * 0.12 * lod_vis(px, 0.13) * nk;
		// Reifenprofil in den Spuren.
		soil = mix(soil, soil * (0.7 + 0.3 * tread), rut_m * lod_vis(px, 0.3) * nk * 0.8);
		// Trockenrisse: Platten mit Rissen, mit dem Bodenzustand mehr, breiter und heller Rand.
		float crack_amt = smoothstep(0.3, 0.9, ground_state);
		float cnear = 1.0 - smoothstep(8.0, 24.0, cam_d);
		if (crack_amt > 0.01 && gfx_quality > 1.5 && cnear > 0.001) {
			float cv = lod_vis(px, 0.3) * nk * cnear;
			// Nur fleckenweise (Rausch-Maske), auch bei voller Trockenheit bleibt Boden dazwischen.
			float cm = smoothstep(0.5, 0.72, vnoise(p / 3.5 + 30.0) * 0.75 + vnoise(p / 11.0 + 5.0) * 0.25 + crack_amt * 0.3);
			if (cv > 0.001 && cm > 0.001) {
				float sc = mix(0.45, 1.1, vnoise(p / 8.0 + 60.0));
				vec2 cp = p + (vec2(vnoise(p / 1.1), vnoise(p / 1.1 + 3.1)) - 0.5) * 0.9 + (vec2(vnoise(p / 0.35), vnoise(p / 0.35 + 8.7)) - 0.5) * 0.18;
				vec2 ve = voro_edge(cp / sc);
				float cw = mix(0.008, 0.03, crack_amt) * (0.5 + 0.9 * vnoise(p / 0.7 + 2.0));
				float aa = max(px / sc, 0.004);
				// Kanten brechen auf: nicht jede Fuge ist durchgehend.
				float open = smoothstep(0.38, 0.6, vnoise(p / 0.55 + ve.y * 40.0));
				float crack = (1.0 - smoothstep(cw * 0.3, cw + cw * 0.8 + aa, ve.x)) * cm * cv * open;
				float rim = (1.0 - smoothstep(cw, cw * 4.0 + aa, ve.x)) * cm * cv * open;
				soil = mix(soil, soil * 0.93, rim * 0.5);
				soil = mix(soil, soil * 0.7, crack);
			}
		}
		// Staub: heller, blasser, in Schwaden.
		float dust = smoothstep(0.3, 0.9, ground_state) * (0.5 + 0.5 * vnoise(p / 3.0 + 14.0));
		float lu = dot(soil, vec3(0.3, 0.59, 0.11));
		soil = mix(soil, soil * 1.08 + vec3(0.05, 0.045, 0.03), dust * 0.45 * nk);
		soil = mix(soil, vec3(lu * 1.05), dust * 0.2 * nk);
		// Feuchte: in den Spuren des frischen Kahlschlags stehen Pfützen.
		if (gfx_quality > 1.5) {
			float puddle = rut_m * smoothstep(0.35, 0.6, vnoise(p / 4.0 + 55.0)) * (1.0 - dry) * nk;
			soil = mix(soil, soil * 0.55, puddle * 0.8);
			gloss = puddle;
		}
		mul = clamp(soil / max(soil_base, vec3(0.03)), vec3(0.3), vec3(1.6));
		soil = soil_base;
	}
	// Stümpfe auf dem Baumraster (3,8 m), solange sie größer als ein Bildpunkt sind; erst
	// jenseits der 3D-Stümpfe (ForestRenderer.STUMP_RANGE = 150 m).
	float sv = lod_vis(px, 3.78) * smoothstep(120.0, 150.0, cam_d);
	if (sv > 0.001) {
		vec2 cell = floor(p / 3.78);
		vec2 o = hash22(cell) * 0.6 + 0.2;
		float d = length(fract(p / 3.78) - o) * 3.78;
		float has = step(0.25, hash12(cell + 9.0));
		// Von oben sieht man die helle Schnittfläche mit dunklem Rindenring.
		float stump = 1.0 - smoothstep(0.32, 0.42, d);
		float face = 1.0 - smoothstep(0.18, 0.26, d);
		soil = mix(soil, mix(col_stump, col_road * 0.92, face), stump * has * sv);
	}
	vec3 field = fields(p, px);
	// Ausgelaugte Felder bleichen mit dem Bodenzustand zum Sand hin aus (bleiben warm).
	field = mix(field, ground_old, smoothstep(0.45, 1.0, ground_state) * 0.4);
	// Folgenutzung erst weit hinter der Front (ab ~1,5–5 km), vorne frischer Kahlschlag.
	float later = (1.0 - smoothstep(0.35, 0.75, q)) * smoothstep(1500.0, 5000.0, depth_m);
	return vec4(mix(soil, field, later * 0.8 * (1.0 - terrain_map_on)), gloss);
}

// Außerhalb des Konzessionsgebiets (kompakte Welt, M5.5b Teil 3): Fernwald der
// Nachbarkonzessionen. Paket W3: statt zweier Tarnfarben (Wald/Hochweide) ein geschlossenes
// Kronendach, großräumig stetig zwischen tiefem Grün, Mittelgrün und Blaugrün abgestuft, mit
// gedämpften Kronen-Kuppeln; Relief, Täler und Flüsse zeichnen das Gelände darüber. Fels und
// Schnee legen die Höhenstufen darüber.
vec3 outside(vec2 p, float th, float dout, float px) {
	float reg = vnoise(p / 38000.0 + 4.1) * 0.55 + lnoise(p - 2.3, 12000.0, px) * 0.3
		+ lnoise(p + 5.7, 3500.0, px) * 0.15;
	vec3 c = mix(col_leaf_deep, col_leaf_mid, smoothstep(0.3, 0.8, reg) * 0.75);
	float cool = vnoise(p / 21000.0 - 7.3) * 0.7 + lnoise(p + 1.9, 5000.0, px) * 0.3;
	c = mix(c, mix(col_leaf_teal, col_cloud_forest, 0.4), smoothstep(0.45, 0.8, cool) * 0.5);
	// Kronengruppen als weiche Helligkeitswolken (keine Zellen mit Fugen: die wirkten aus dem
	// Flugzeug wie Schuppen), darin nur die feinsten Kronen.
	float clump = lnoise(p + 3.3, 420.0, px) * 0.6 + lnoise(p - 8.1, 150.0, px) * 0.4;
	c *= mix(0.86, 1.1, smoothstep(0.25, 0.75, clump));
	return crowns(p, px, c, 0.35, 3);
}

// Nachwuchs (M5.5b Teil 3): Plantage in Reihen (4 × 3,5 m), Kronen wachsen mit [param grow];
// kleiner als ein paar Bildpunkte die mittlere Bedeckung.
vec3 plantation(vec2 p, float px, vec3 bare, float grow) {
	vec2 q = vec2(dot(p, vec2(0.8, 0.6)), dot(p, vec2(-0.6, 0.8)));
	vec2 cell = vec2(abs(fract(q.x / 3.5) - 0.5) * 3.5, abs(fract(q.y / 4.0) - 0.5) * 4.0);
	float r = mix(0.35, 1.75, grow);
	float w = max(px * 0.5, 0.05);
	float crown = 1.0 - smoothstep(r - w, r + w, length(cell));
	float cover = clamp(PI * r * r / 14.0, 0.0, 1.0);
	float m = mix(cover, crown, lod_vis(px, 3.5));
	vec3 leaf = mix(col_leaf_light, col_pasture, 0.35) * mix(0.94, 1.04, smoothstep(0.3, 0.7, lnoise(p, 60.0, px)));
	return mix(bare * 0.92, leaf, m);
}

// Wasserfälle (Paket Q, H5): rgb = Farbe, a = Deckung. Statt Kacheln aus Spalten und
// Höhenbändern (wirkte wie eine fehlende Textur) fließen lange, weiche Schlieren senkrecht nach
// unten (Rauschen, in der Höhe gestreckt, mit der Zeit verschoben); der Rand franst leicht aus,
// unten wird es weiß (Gischt), das Becken zeigt Schaumringe. Kleiner als ein paar Bildpunkte:
// die mittlere Farbe statt flimmernder Streifen.
vec4 waterfalls(vec2 p, float px, float gh) {
	float soft = max(px, 0.35);
	vec4 res = vec4(0.0);
	// Fall und Becken: weißlich-türkis statt des Flussblaus (sonst Neon-Bögen im Fall).
	vec3 fall_river = mix(col_river, col_waterfall, 0.6);
	for (int i = 0; i < 5; i++) {
		vec4 ray = waterfall_ray[i];
		vec4 info = waterfall_info[i];
		if (info.w < 0.5) {
			continue;
		}
		vec2 mc = waterfall_center[i];
		vec2 d = p - mc;
		float fi = float(i) * 17.3;
		float along = dot(d, ray.xy);
		float lat = dot(d, vec2(-ray.y, ray.x));
		vec2 foot = mc + ray.xy * ray.w;
		float to_foot = length(p - foot);
		float pool_r = waterfall_shape.z;
		if (along < ray.z - waterfall_shape.y - 4.0 || along > ray.w + pool_r + 4.0 || abs(lat) > pool_r + 4.0) {
			continue;
		}
		float drop = clamp((info.z - gh) / max(info.z - info.y, 1.0), 0.0, 1.0);
		vec3 c;
		float m;
		if (along < ray.z) {
			// Bach auf dem Plateau: schmal, Wellen laufen zur Kante.
			float hw = waterfall_shape.x * mix(0.6, 1.0, smoothstep(ray.z - waterfall_shape.y, ray.z, along));
			hw += (vnoise(vec2(along * 0.08, fi)) - 0.5) * 1.2;
			m = 1.0 - smoothstep(hw - soft, hw + soft, abs(lat));
			m *= smoothstep(ray.z - waterfall_shape.y, ray.z - waterfall_shape.y + 8.0, along);
			float rip = vnoise(vec2(lat / 1.1 + fi, (along - TIME * 5.0) / 2.6));
			c = mix(mix(fall_river, col_lake, 0.35), col_waterfall, smoothstep(0.55, 0.75, rip) * lod_vis(px, 1.2) * 0.8);
		} else {
			// Fall: unten breiter, Rand franst aus, Schlieren fließen nach unten.
			float hw = info.x * mix(0.75, 1.3, drop);
			hw += (vnoise(vec2(gh * 0.09 + TIME * 1.3, fi)) - 0.5) * 1.6;
			m = 1.0 - smoothstep(hw - soft, hw + soft, abs(lat));
			float n = vnoise(vec2(lat / 1.7 + fi, (gh + TIME * 11.0) / 9.0)) * 0.65
				+ vnoise(vec2(lat / 0.8 - fi, (gh + TIME * 16.0) / 4.0)) * 0.35;
			float streak = mix(0.5, smoothstep(0.42, 0.68, n), lod_vis(px, 1.6));
			c = mix(col_waterfall * 0.86, vec3(1.0), 0.25 + streak * 0.6);
			// Ränder etwas dunkler (Wasservorhang), unten weiß (Gischt).
			c = mix(c, col_waterfall * 0.78, smoothstep(0.55, 1.0, abs(lat) / max(hw, 0.1)) * 0.6);
			c = mix(c, vec3(1.0), (1.0 - smoothstep(0.0, 14.0, gh - info.y)) * 0.75);
			if (waterfall_sheet > 0.5) {
				// Nasse Wand unter dem Wasservorhang: dunkler Fels, weich auslaufend.
				c = mix(col_river * 0.32, col_waterfall * 0.3, 0.25);
				m *= 0.5 * (1.0 - smoothstep(0.3, 1.0, abs(lat) / max(hw, 0.1)));
			}
		}
		// Becken am Fuß: Schaumringe laufen vom Aufprall nach außen.
		float pool = 1.0 - smoothstep(pool_r - soft * 2.0, pool_r + soft * 2.0, to_foot + (vnoise(vec2(atan(p.y - foot.y, p.x - foot.x) * 2.0, fi)) - 0.5) * 3.0);
		if (pool > 0.0) {
			float ring = vnoise(vec2((to_foot - TIME * 2.2) / 2.2, atan(p.y - foot.y, p.x - foot.x) * 1.6 + fi));
			vec3 pc = mix(mix(fall_river, col_lake, 0.5), col_waterfall, smoothstep(0.55, 0.72, ring) * lod_vis(px, 1.5));
			pc = mix(pc, vec3(1.0), (1.0 - smoothstep(info.x * 0.6, info.x * 1.6, to_foot)) * 0.85);
			// Wo der Fall ins Becken trifft, bleibt er sichtbar (Gischt), sonst Becken.
			c = mix(c, pc, pool * (1.0 - m * 0.4));
			m = max(m, pool);
		}
		if (m > res.a) {
			res = vec4(c, m);
		}
	}
	return res;
}

float river_mask(float dist, float width, float px) {
	return line_mask(dist, width, px);
}

// Tafelberge der Karte (TerrainLook.apply_masks): Mitte x, z und Radius (m) je Berg.
uniform vec3 map_mesa[2];

// Gestein der Karte: am Tafelberg warmer Sandstein, sonst graubrauner Dschungelfels mit Grünstich
// (passend zu den Karst-Modellen des Dschungel-Kits).
vec3 map_cliff(vec2 p) {
	float m = 0.0;
	for (int i = 0; i < 2; i++) {
		m = max(m, 1.0 - smoothstep(map_mesa[i].z, map_mesa[i].z + 160.0, length(p - map_mesa[i].xy)));
	}
	vec3 sandstone = vec3(0.7, 0.5, 0.34);
	vec3 jungle = mix(vec3(0.5, 0.46, 0.4), col_leaf_deep, 0.18);
	return mix(jungle, sandstone, m);
}

// Boden der Blender-Karte (M5.13): Masken über der Waldfarbe – Fels und Steilwand, Schlamm und
// Ufer, Wege und Plätze (zu Spielbeginn baumfrei), Sandbänke, flache Bäche (Fließgewässer über
// dem Hauptspiegel). Alles aus dem 4-m-Raster; die Ränder laufen weich (breite Schwellen, glattes
// Rauschen über Dutzende Meter) statt als Bildpunkt-Raster.
vec3 map_surface(vec3 col, vec2 p, float px, float gh, vec3 wn, float cam_d) {
	float full = 2.0 * terrain_map_info.z;
	float px_n = full / 4.0 + 1.0;
	vec2 uv = (p + vec2(terrain_map_info.z)) / full * ((px_n - 1.0) / px_n) + vec2(0.5 / px_n);
	vec4 m = texture(terrain_masks, uv);
	vec4 w = texture(terrain_water_tex, uv);
	// Nah zusätzlich feines Rauschen: Sand, Schlamm, Weg und Fels laufen ausgefranst ineinander.
	float nk = near_k(cam_d);
	float nz = (vnoise(p / 14.0) - 0.5) * 0.3 + (vnoise(p / 1.6) - 0.5) * 0.22 * nk + (vnoise(p / 4.5 + 8.0) - 0.5) * 0.4 * nk;
	float sw = 0.2 * nk;
	float fine = mix(0.95, 1.05, vnoise(p / 2.2));
	// Sand und Kies: helle Bänke.
	float sand = smoothstep(0.3 - sw, 0.7 + sw, m.a + nz);
	col = mix(col, col_sand * fine, sand * 0.95);
	// Schlamm, Sumpf und Ufer: dunkle, feuchte Erde mit Olivton (Sumpfboden, keine braunen Flecken).
	float mud = smoothstep(0.3 - sw, 0.8 + sw, m.g + nz);
	vec3 mud_col = mix(col_soil * 0.5, col_leaf_deep * 0.55, 0.45) * fine;
	col = mix(col, mud_col, mud * 0.7);
	// Weg, Gasse, Platz: festgetretene Erde.
	float path = smoothstep(0.35 - sw, 0.7 + sw, m.b + nz * 0.6);
	col = mix(col, col_trail * fine, path * 0.92);
	// Fels nur an wirklich steilen Stellen (ab etwa 40°), dort wo die Karte Fels sagt; der Übergang
	// ist breit, damit am Hang keine Flecken entstehen.
	float rock = smoothstep(0.45, 0.85, m.r + nz * 0.5) * (1.0 - smoothstep(0.62, 0.8, wn.y));
	float band = aastep(0.5, fract(gh / 9.0), clamp(px / 9.0, 0.03, 0.3));
	band = mix(band, 0.5, smoothstep(40.0, 100.0, cam_d));
	vec3 rc = mix(map_cliff(p), col_mountain_rock, smoothstep(450.0, 900.0, gh)) * mix(0.9, 1.04, band);
	col = mix(col, rc, rock);
	// Bäche und Tümpel über dem Hauptspiegel (noch ohne Wasserspiegel-Netz): Wasserfarbe auf dem Bett.
	float stream = smoothstep(0.25, 0.55, w.g) * smoothstep(0.004, 0.02, w.r) * step(terrain_water_level + 0.3, gh)
		* smoothstep(0.8, 0.93, wn.y);
	// Mit Wasserband ([MapStreams]) liegt echtes Wasser darüber: der Boden zeigt nur das nasse, dunkle Bett.
	col = mix(col, mix(col_river, col_lake, 0.45), stream * 0.9 * (1.0 - map_stream_mesh));
	col = mix(col, col * 0.62, stream * map_stream_mesh);
	return col;
}

// Mittel aus fünf Stichproben der Höhe auf der Breite [w] (0 = ungefiltert).
float terrain_height_s(vec2 p, float w) {
	if (w <= 0.0) {
		return terrain_height(p);
	}
	float o = w * 0.5;
	return (terrain_height(p) * 2.0 + terrain_height(p + vec2(o, 0.0)) + terrain_height(p - vec2(o, 0.0))
		+ terrain_height(p + vec2(0.0, o)) + terrain_height(p - vec2(0.0, o))) / 6.0;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 n = vec3(0.0, 1.0, 0.0);
	clip_mode = UV.x;
	if (UV.x > 0.5) {
		// Clipmap: Zellgröße aus der (gleichmäßigen) Skalierung des Rings.
		float cell = length(MODEL_MATRIX[0].xyz);
		vec2 g = VERTEX.xz;
		bool edge = abs(g.x) > clip_half_cells - 0.5 || abs(g.y) > clip_half_cells - 0.5;
		// Geomorphing (Paket W3, wie ClipmapMorph): Im äußeren Teil des Rings blendet die Höhe
		// stetig zu der des gröberen Rings (Mittel zweier Ecken des groben Gitters, bei
		// ungerade/ungerade entlang der Diagonale der groben Zelle). Am Rand immer voll: keine
		// Risse, und beim Einrasten der Ringe springt nichts mehr.
		vec2 gi = round(wp.xz / cell);
		vec2 par = mod(gi, 2.0);
		// Karte: Die Höhe wird über die Zellbreite gemittelt (fünf Stichproben, im groben Ring
		// doppelt so breit wie im feinen: gleiche Funktion auf beiden Seiten, keine Risse). Sonst
		// verläuft die Kante einer Steilwand (Tafelberg, Schlucht) im groben Ring als Treppe und
		// zackt zwischen den Rasterpunkten.
		float fw = terrain_map_on > 0.5 ? cell : 0.0;
		float h0 = terrain_height_s(wp.xz, fw);
		float hc = h0;
		if (par.x > 0.5 && par.y > 0.5) {
			vec2 cc = floor(gi * 0.5);
			vec2 o = mod(cc.x + cc.y, 2.0) < 0.5 ? vec2(cell, cell) : vec2(cell, -cell);
			hc = 0.5 * (terrain_height_s(wp.xz - o, fw * 2.0) + terrain_height_s(wp.xz + o, fw * 2.0));
		} else if (par.x > 0.5) {
			hc = 0.5 * (terrain_height_s(wp.xz - vec2(cell, 0.0), fw * 2.0) + terrain_height_s(wp.xz + vec2(cell, 0.0), fw * 2.0));
		} else if (par.y > 0.5) {
			hc = 0.5 * (terrain_height_s(wp.xz - vec2(0.0, cell), fw * 2.0) + terrain_height_s(wp.xz + vec2(0.0, cell), fw * 2.0));
		}
		vec2 dc = abs(wp.xz - CAMERA_POSITION_WORLD.xz) / (clip_half_cells * cell);
		float mt = edge ? 1.0 : smoothstep(clip_morph.x, clip_morph.y, max(dc.x, dc.y));
		float h = mix(h0, hc, mt);
		// Normale: Differenzen über eine Zelle, beim Überblenden über bis zu zwei.
		float e = max(cell * (1.0 + mt), 1.0);
		float hx = terrain_height(wp.xz + vec2(e, 0.0)) - terrain_height(wp.xz - vec2(e, 0.0));
		float hz = terrain_height(wp.xz + vec2(0.0, e)) - terrain_height(wp.xz - vec2(0.0, e));
		n = normalize(vec3(-hx, 2.0 * e, -hz));
		wp.y = h;
		NORMAL = n;
		ground_h = h;
	} else {
		wp.y = polar_drop;
		ground_h = 0.0;
	}
	world_nrm = n;
	// Erdkrümmung (Parabel um die Kamera): in Bodennähe vernachlässigbar, aus der
	// Höhe liegt der Horizont dadurch an der richtigen Stelle.
	float dd = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	wp.y -= dd * dd / (2.0 * earth_radius);
	world_pos = wp;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}

void fragment() {
	if (clip_mode < 0.5 && clip_outer.z > 0.0) {
		// Polar-Netz: innerhalb der Clipmap zeichnet sie.
		vec2 dc = abs(world_pos.xz - clip_outer.xy);
		if (max(dc.x, dc.y) < clip_outer.z) {
			discard;
		}
	}
	// Glattes Ufer (Konzept 0c.7): Nahe am Wasserspiegel entscheidet die Höhe je Bildpunkt statt
	// der Netz-Dreiecke. Liegt sie unter Wasser, fällt der Boden weg und der Wasserspiegel (der
	// seinerseits über Land verworfen wird) zeigt die Uferlinie als glatte Kurve.
	// Karte (M5.13): Die Netzzellen sind gröber als das 2-m-Höhenraster, die Ufer liegen weiter
	// vom Netzwert entfernt; das Band ist breiter, und die Wasser-/Uferfarbe folgt der genauen Höhe.
	float shore_h = ground_h;
	float shore_band = terrain_map_on > 0.5 ? 9.0 : 2.5;
	if (clip_mode > 0.5 && terrain_enabled > 0.5 && abs(ground_h - terrain_water_level) < shore_band) {
		shore_h = terrain_height(world_pos.xz);
		if (shore_h < terrain_water_level) {
			discard;
		}
	}
	// Weltkoordinate (gleitender Render-Ursprung, M5.5).
	vec2 p = world_pos.xz + world_origin;
	float r_cam = length(world_pos.xz - CAMERA_POSITION_WORLD.xz);
	// Bodenfläche je Bildpunkt analytisch statt fwidth(p): Das Bodennetz ist wegen der
	// Erdkrümmung aus ebenen Dreiecken zusammengesetzt, fwidth springt an jeder Kante,
	// und die Detailstufen (lod_vis) zeigen dann Dreiecksfacetten.
	// Blickrichtung (Ansicht) ändert sich glatt über den Bildschirm, unabhängig vom Netz.
	float cam_d = length(VERTEX);
	float px_ang = length(fwidth(VERTEX / cam_d));
	float px = max(cam_d * px_ang / max(abs(dot(VERTEX / cam_d, NORMAL)), 0.03), 1e-4);
	// Höhenänderung je Bildpunkt (für die Gesteinsbänder; außerhalb aller Verzweigungen).
	float gh_px = fwidth(ground_h);
	float r = length(p);
	float th = atan(p.y, p.x);
	float orad = amazon_radius * outline_f(th);
	// Bodenbild (lokale Koordinaten: die Kachelweiten teilen das Ursprungsraster 2.048 m).
	vec3 wn = normalize(world_nrm);
	// Höhe und Normale je Bildpunkt aus der Höhenkarte (M5.13): Die Netz-Dreiecke (bis 32 m Zelle)
	// zeichneten Gesteinsbänder und Steilhang-Grenze an den Wänden als Zickzack nach. Aus der
	// Karte sind die Höhenlinien glatt; weit weg (grobes Netz, kleine Bildpunkte) bleibt das Netz.
	float gh = ground_h;
	if (clip_mode > 0.5 && terrain_map_on > 0.5 && cam_d < 1800.0) {
		float te = max(2.0, min(cam_d / 120.0, 8.0) * 2.0);
		vec2 tp = world_pos.xz;
		gh = terrain_height(tp);
		float thx = terrain_height(tp + vec2(te, 0.0)) - terrain_height(tp - vec2(te, 0.0));
		float thz = terrain_height(tp + vec2(0.0, te)) - terrain_height(tp - vec2(0.0, te));
		vec3 tn = normalize(vec3(-thx, 2.0 * te, -thz));
		float tmix = 1.0 - smoothstep(900.0, 1800.0, cam_d);
		gh = mix(ground_h, gh, tmix);
		wn = normalize(mix(wn, tn, tmix));
		// Auch das Licht rechnet mit der Karten-Normale (sonst Zickzack der Netz-Dreiecke an Wänden).
		NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);
	}
	gh_px = fwidth(gh);
	float tex_vis = clip_mode > 0.5 ? 1.0 - smoothstep(luma_fade.x, luma_fade.y, cam_d) : 0.0;
	vec4 lum = vec4(1.0);
	if (tex_vis > 0.001) {
		vec2 lp = world_pos.xz;
		lum.r = luma_steps(texture(ground_luma, lp / 4.0).r);
		lum.g = luma_steps(texture(ground_luma, lp / 2.0).g);
		lum.b = luma_steps(texture(ground_luma, lp / 4.0 + 0.37).b);
		lum = mix(vec4(1.0), lum, tex_vis);
	}
	vec3 col;
	vec3 water_glow = vec3(0.0);
	float ground_gloss = 0.0;
	vec3 det_mul = vec3(1.0);
	float det_w = 0.0;
	if (r >= orad) {
		col = outside(p, th, r - orad, px);
	} else {
		float g = gain_f(max(r, 1e-3), th);
		float eff = r / g;
		float ew = max(fwidth(eff), 1e-5);
		// s > 0: Wald, s < 0: gerodet (in Bildpunkten).
		float s = (eff - clear_radius) / ew;
		// Werkssiedlung (vorgebaut, M5.5b Teil 3): nie Wald, gemähter Rasen.
		vec2 qd = abs(p - terrain_pad.xy) - terrain_pad.zw;
		float in_pad = 1.0 - smoothstep(0.0, 6.0, max(qd.x, qd.y));
		s = mix(s, -10.0, in_pad);
		// Entfernung relativ zur Front ohne Straßen-Vorsprung (sonst Geisterstreifen).
		float q = r / max(clear_radius, 1e-3);
		vec4 forest4 = r_cam < trees_radius ? forest_floor(p, px, lum.r, cam_d) : vec4(canopy(p, px), 0.0);
	vec3 forest = forest4.rgb;
		// Zwischen den nahen Baumgruppen liegt Schatten; aus großer Höhe zählt nur das Dach.
		forest *= mix(0.66, 1.0, smoothstep(2.0, 25.0, px));
		float dist_m = max(clear_radius - eff, 0.0) * g;
		vec3 bare_mul;
		vec4 bare4 = cleared_ground(p, px, q, dist_m, cam_d, lum.gb, bare_mul);
	vec3 bare = bare4.rgb;
		vec4 rd = roads(r, th, px, q) * (1.0 - smoothstep(0.85, 1.0, q))
			* smoothstep(250.0, 600.0, clear_radius);
		bare = mix(bare, bare * 0.78, rd.y);
		bare = mix(bare, col_road, rd.x * 0.85);
		// Rückegassen: aufgewühlte, dunklere Erde (mit Bodenzustand rötlicher), mit Krümeln.
		vec3 trail_col = mix(col_soil, col_soil_red, smoothstep(0.2, 0.6, ground_state)) * 0.82;
		trail_col *= mix(0.92, 1.06, aastep(0.5, lnoise(p + 9.1, 3.0, px), 0.1));
		bare = mix(bare, trail_col, rd.w);
		bare = mix(bare, col_soil * 0.7, rd.z * 0.5);
		float pl = 0.0;
		float grow = 0.0;
		if (plant_radii.x >= 0.0 && eff <= plant_radii.x && eff > plant_keep) {
			pl = 1.0;
			grow = clamp((plant_radii.x - eff) / (plant_radii.x * 0.15 + 40.0), 0.0, 1.0);
		}
		if (plant_radii.y >= 0.0 && eff > plant_radii.y && eff <= plant_radii.z) {
			pl = 1.0;
			grow = clamp((plant_radii.z - eff) / (plant_radii.z * 0.15 + 40.0), 0.0, 1.0);
		}
		pl *= 1.0 - in_pad;
		if (pl > 0.0) {
			// Nah stehen die 3D-Bäume des Nachwuchses: darunter nur dunklerer Boden.
			vec3 under = mix(bare, col_floor * 1.15, 0.45 * grow);
			bare = mix(bare, r_cam < trees_radius ? under : plantation(p, px, bare, grow), pl);
		}
		bare = mix(bare, col_pasture * lum.g, in_pad * 0.85);
		// Schatten des Waldrands (bis ~8 m bzw. 2 Bildpunkte), kühl getönt.
		float shadow = max(1.0 - smoothstep(0.0, 8.0, dist_m), 1.0 - smoothstep(0.5, 2.5, -s));
		bare = mix(bare, bare * toon_shadow_tint * 0.75, 0.6 * shadow * step(s, 0.0));
		float wf = smoothstep(-0.7, 0.7, s);
		float nk = near_k(cam_d);
		if (nk > 0.001) {
			// Weicher Übergang Wald/Rodung: der Rand wellt sich um etwa einen Meter und läuft über
			// 0,9 m aus (Weltmaß), statt als scharfe Kreislinie zu stehen.
			float em = mix(s * ew * g, -50.0, in_pad);
			float soft = (vnoise(p / 2.4 + 6.0) - 0.5) * 1.6 + (vnoise(p / 0.6) - 0.5) * 0.5;
			float wm = max(0.9 * nk, 0.7 * ew * g);
			wf = smoothstep(-wm, wm, em + soft * nk);
		}
		col = mix(bare, forest, wf);
		ground_gloss = mix(bare4.a, forest4.a, wf);
		det_mul = bare_mul;
		det_w = 1.0 - wf;
		if (nk > 0.001) {
			// Feinrelief: nur im Licht (Albedo) und als leicht gekippte Normale.
			float h0 = relief_h(p, 1.0 - wf);
			vec2 gr = vec2(relief_h(p + vec2(0.1, 0.0), 1.0 - wf) - h0, relief_h(p + vec2(0.0, 0.1), 1.0 - wf) - h0) * 10.0;
			vec2 sun2 = normalize(sun_dir.xz + vec2(1e-4));
			col *= 1.0 - clamp(dot(gr, sun2) * 0.05, -0.11, 0.11) * nk;
			vec3 wn2 = normalize(wn + vec3(-gr.x, 0.0, -gr.y) * 0.06 * nk);
			NORMAL = normalize((VIEW_MATRIX * vec4(wn2, 0.0)).xyz);
		}
		float seam = (1.0 - smoothstep(1.0, 2.6, -s)) * step(s, 0.0) * smoothstep(3.0, 10.0, px);
		col = mix(col, col_seam, seam * 0.85 * front_seam);
		// Waldgrenze zur Savanne weich.
		float to_edge = (orad - r) / max(px, 1.0);
		col = mix(col, outside(p, th, 0.0, px), (1.0 - smoothstep(0.0, 3.0, to_edge)) * 0.5);
	}
	// Höhenstufen (Nachtrag 6.1b): Bergnebelwald dunkler und bläulich, über der Baumgrenze
	// Hochgras mit Felsflecken, darüber Schnee (weiß-bläulich, nicht an Steilwänden).
	// Fels ab etwa 35° Neigung. Die Grenze ist leicht verrauscht (Paket Q, N6): Mit der
	// Normale je Netz-Ecke zeichnete sie am Fuß des Tafelbergs die Dreiecke als Sägezahn nach.
	// Weiche Hang-Schattierung (Paket W2): Die Toon-Beleuchtung kennt nur Licht und Schatten, Hügel
	// auf gerodeter Fläche wirkten dadurch flach. Zur Sonne geneigte Hänge etwas heller, abgewandte
	// dunkler (relativ zur Ebene, flacher Boden bleibt unverändert).
	if (clip_mode > 0.5) {
		vec3 sd = normalize(sun_dir);
		float tilt = dot(wn, sd) - sd.y;
		// Paket W3: Hinter dem Bergkranz (Bergland, Täler) kräftiger, damit das Relief auch aus
		// dem Flugzeug lesbar ist.
		float far_k = terrain_map_on > 0.5
			? smoothstep(250.0, 800.0, gh)
			: smoothstep(terrain_far.x - 0.3, terrain_far.y, terrain_ring_ratio(p, length(p)));
		col *= 1.0 + clamp(tilt * mix(0.75, 1.3, far_k), mix(-0.22, -0.34, far_k), mix(0.1, 0.16, far_k));
	}
	float steep_n = wn.y + (vnoise(p / 7.0) - 0.5) * 0.14 + (vnoise(p / 23.0) - 0.5) * 0.1 + (vnoise(p / 1.3) - 0.5) * 0.1 * near_k(cam_d);
	// Paket W3: Im Gebirge (Dschungel-Bergland) bleibt Wald bis etwa 45°, erst steiler Fels.
	float mtn_zone = 0.0;
	if (clip_mode > 0.5) {
		// Karte: Bewachsene Berghänge halten Wald bis etwa 45° wie der Bergkranz der Formel.
		mtn_zone = terrain_map_on > 0.5
			? 1.0
			: smoothstep(0.02, 0.3, terrain_mountain_mask(terrain_ring_ratio(p, length(p))));
	}
	float steep = clip_mode > 0.5 ? 1.0 - smoothstep(mix(0.7, 0.58, mtn_zone), mix(0.86, 0.74, mtn_zone), steep_n) : 0.0;
	if (clip_mode > 0.5 && gh > terrain_zones.x - 50.0) {
		float zn = vnoise(p / 700.0) - 0.5;
		float cloud = smoothstep(terrain_zones.x, terrain_zones.y, gh);
		col = mix(col, mix(col * 0.82, col_cloud_forest, 0.35), cloud * 0.7);
		float alpine = smoothstep(terrain_zones.y - 120.0, terrain_zones.y + 120.0, gh + zn * 160.0);
		vec3 alp = mix(col_alpine, col_mountain_rock, aastep(0.62, lnoise(p, 160.0, px), 0.05) * 0.8);
		col = mix(col, alp, alpine);
		float snow = smoothstep(terrain_zones.z - 70.0, terrain_zones.z + 70.0, gh + zn * 240.0);
		vec3 snow_col = mix(col_snow, col_snow * vec3(0.84, 0.9, 1.0), aastep(0.55, lnoise(p, 90.0, px), 0.05));
		col = mix(col, snow_col, snow * (1.0 - steep * 0.85));
	}
	if (clip_mode > 0.5) {
		// Fels an steilen Hängen (Tafelberg-Wände, Grate; dort stehen keine Bäume), dreiseitig
		// projiziert, mit gestufter Foto-Helligkeit und waagerechten Bändern; unten Sandstein,
		// im Gebirge grauer Fels.
		if (steep > 0.001) {
			float rl = 1.0;
			if (tex_vis > 0.001 || cam_d < 400.0) {
				vec3 bw = abs(wn) / (abs(wn.x) + abs(wn.y) + abs(wn.z));
				float t3 = texture(ground_luma, world_pos.zy / 8.0).a * bw.x
					+ texture(ground_luma, world_pos.xz / 8.0).a * bw.y
					+ texture(ground_luma, world_pos.xy / 8.0).a * bw.z;
				rl = mix(1.0, luma_steps(t3), 1.0 - (terrain_map_on > 0.5 ? smoothstep(30.0, 110.0, cam_d) : smoothstep(150.0, 400.0, cam_d)));
			}
			// Waagerechte Gesteinsbänder nur am Tafelberg und an Ufern (Sandstein), im Bergkranz
			// keine (Paket Q, H6: aus der Ferne lagen sie als feine Zeilen wie auf einem Röhren-
			// monitor über allen Bergen). Sie blenden aus, sobald zwei Bänder auf dem Bildschirm
			// weniger als rund 20 bis 50 Bildpunkte auseinanderliegen (Bildschirm-Ableitung der Höhe).
			float mgray = terrain_map_on > 0.5
				? smoothstep(500.0, 800.0, gh)
				: smoothstep(0.02, 0.2, terrain_mountain_mask(terrain_ring_ratio(p, length(p))));
			// Schlucht des Nebenflusses (Paket W2): grauer Kalkstein wie die Klippen des Kits.
			float ravine = 0.0;
			if (terrain_map_on < 0.5) {
				vec3 tfr = terrain_trib_frame(p);
				float tra = smoothstep(terrain_trib_coef[8] - 40.0, terrain_trib_coef[8] + 60.0, tfr.x)
					* (1.0 - smoothstep(terrain_trib_coef[9] + 80.0, terrain_trib_coef[9] + 140.0, tfr.x));
				ravine = tra * (1.0 - smoothstep(terrain_trib_ravine.x + terrain_trib_ravine.y + 2.0,
					terrain_trib_ravine.x + terrain_trib_ravine.y + 14.0, abs(tfr.y)));
			}
			float band_ph = gh / 23.0 + vnoise(p / 90.0) * 0.35;
			float band_px = max(gh_px / 23.0, px / 23.0);
			float band = aastep(0.5, fract(band_ph), clamp(band_px * 1.5, 0.03, 0.25));
			band = mix(0.5, band, (1.0 - smoothstep(0.02, 0.05, band_px)) * (1.0 - mgray));
			if (terrain_map_on > 0.5) {
				// Karte: Bänder nur aus der Nähe (aus der Ferne flimmerten sie als feine Zeilen).
				// Die Netzzellen (bis 32 m) zeichnen Höhenlinien als Zickzack: Bänder nur dort, wo die
				// Zelle klein gegen das Band ist (bis etwa 80 m Abstand).
				band = mix(0.5, band, 1.0 - smoothstep(40.0, 100.0, cam_d));
			}
			vec3 stone = mix(terrain_map_on > 0.5 ? map_cliff(p) : col_cliff, col_mountain_rock, max(mgray, smoothstep(600.0, 900.0, gh)));
			stone = mix(stone, col_ravine_rock, ravine);
			vec3 rock = stone * mix(0.84, 1.06, band) * rl;
			// Gebirge: Felsflecken statt Bändern, Schnee auch an steilen Graten.
			rock *= mix(1.0, mix(0.88, 1.08, aastep(0.5, lnoise(p, 140.0, px), 0.1)), mgray);
			if (terrain_map_on > 0.5) {
				// Karte: weiche, hohe Mineralstreifen (Sandstein läuft senkrecht aus) über große Höhen-
				// stufen statt feiner Höhenlinien.
				float strk = vnoise(vec2((p.x + p.y) / 22.0, gh / 140.0)) * 0.6 + vnoise(vec2((p.x - p.y) / 9.0, gh / 90.0 + 4.0)) * 0.4;
				rock *= mix(0.86, 1.08, smoothstep(0.3, 0.7, strk));
			}
			float msnow = smoothstep(terrain_zones.z - 60.0, terrain_zones.z + 60.0,
				gh + (vnoise(p / 300.0) - 0.5) * 300.0) * mgray;
			rock = mix(rock, col_snow * 0.97, msnow * 0.9);
			col = mix(col, rock, steep);
		}
		if (terrain_map_on > 0.5) {
			col = map_surface(col, p, px, gh, wn, cam_d);
		}
		// Nah-Detail der Rodung (Risse, Klumpen, Staub) über Boden, Sand und Weg, nicht an Wänden.
		col *= mix(vec3(1.0), det_mul, det_w * (1.0 - steep));
		// Wasserfälle: Bach über das Plateau, Fall die Wand hinab, Becken mit Gischt am Fuß.
		vec4 wf = waterfalls(p, px, gh);
		col = mix(col, wf.rgb, wf.a);
		// Wasser leuchtet etwas aus sich heraus, damit die Licht- und Schattenseiten der
		// Wand-Dreiecke nicht als Facetten durch den Fall scheinen.
		water_glow = wf.rgb * wf.a * 0.3;
		// Feuchter, dunkler Uferstreifen am Wasserspiegel (auch auf gerodeter Fläche: Schlamm).
		// Nur aus der Nähe: weiter weg liegt das gröbere Netz über dem echten Ufer.
		float shore = 1.0 - smoothstep(0.1, 0.5, shore_h - terrain_water_level);
		shore *= step(-1.5, shore_h - terrain_water_level) * (1.0 - smoothstep(600.0, 1500.0, cam_d));
		col = mix(col, mix(col * 0.78, col_shore, 0.3), shore);
	}
	// Wasser aus jeder Entfernung (Nachtrag 6.1b): Seen nach der Netzhöhe, Flussarme analytisch
	// (unabhängig von Rodung, Kacheln und Ebene). Aus der Nähe liegt der Wasserspiegel darüber.
	if (terrain_enabled > 0.5) {
		float lake = clip_mode > 0.5 ? 1.0 - smoothstep(terrain_water_level - 0.4, terrain_water_level + 0.05, shore_h) : 0.0;
		bool formula = terrain_map_on < 0.5;
		float edge = formula ? terrain_river_edge_at(world_pos.xz) : 1.0e5;
		// Linie mit mindestens einem Bildpunkt Breite (mittlere Flussbreite 28 m), aus großer Höhe
		// schwächer, damit das Flussnetz nicht als Gitter aufdrängt.
		float river = line_mask(max(edge + 14.0, 0.0), 28.0, px) * clamp(150.0 / px, 0.0, 1.0);
		// Nebenfluss (Paket W2) aus der Ferne; aus der Nähe liegt sein Wasserband darüber.
		float trib = 0.0;
		if (formula) {
			vec3 tf = terrain_trib_frame(p);
			float tch = smoothstep(terrain_trib_coef[8] - 30.0, terrain_trib_coef[8], tf.x)
				* (1.0 - smoothstep(terrain_trib_coef[9] - 5.0, terrain_trib_coef[9] + 5.0, tf.x));
			trib = tch > 0.0 ? line_mask(abs(tf.y), 2.0 * tf.z, px) * tch * clamp(60.0 / px, 0.0, 1.0) : 0.0;
		}
		// Flüsse der Fernwelt (Paket W3): im Talboden gemalt (Fernkulisse ohne Wasserspiegel).
		float far_rv = 0.0;
		if (formula && dot(p, p) > terrain_far_river.x * terrain_far_river.x * 0.8) {
			vec2 fn = terrain_far_river_near(p);
			far_rv = line_mask(fn.x, 2.0 * fn.y, px) * clamp(400.0 / px, 0.0, 1.0);
		}
		float wet = max(max(max(lake, river), trib), far_rv);
		if (wet > 0.001) {
			col = mix(col, mix(col_river, col_lake, 0.45), wet);
		}
	}
	// Wolkenschatten (gleiche Dichtefunktion wie die Wolkenschicht, zur Sonne versetzt).
	if (cloud_shadow > 0.001) {
		vec2 sp = p + sun_dir.xz / max(sun_dir.y, 0.2) * cloud_height;
		float d = cloud_field(sp, px);
		float sh = aastep(0.5, d, clamp(fwidth(d) * 0.8, 0.12, 0.3));
		col = mix(col, col * toon_shadow_tint * 0.88, sh * 0.28 * cloud_shadow);
	}
	// Nässe (M5.13): der Boden wird dunkler und kühler, an flachen Blickwinkeln glänzt er leicht.
	float wet_sheen = 0.0;
	if (sky_wet > 0.001) {
		col = mix(col, col * vec3(0.84, 0.88, 0.93), sky_wet);
		wet_sheen = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * sky_wet * 0.16;
	}
	// Pfützen-Glanz: Himmelsfarbe, an flachen Blickwinkeln stärker (nachts kaum).
	wet_sheen += ground_gloss * (0.02 + 0.15 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5)) * (1.0 - sky_lamp * 0.8);
	// Atmosphären-Dunst am Erdrand: je flacher der Blick, desto blauer (Cartoon-Erdkugel).
	if (limb_haze > 0.001) {
		vec2 rel = world_pos.xz - CAMERA_POSITION_WORLD.xz;
		vec3 n = normalize(vec3(rel.x / earth_radius, 1.0, rel.y / earth_radius));
		vec3 v = normalize(CAMERA_POSITION_WORLD - world_pos);
		float graze = 1.0 - clamp(dot(n, v), 0.0, 1.0);
		col = mix(col, limb_color, pow(graze, 3.0) * 0.75 * limb_haze);
	}
	// Dunst vor der Fernebene (Paket W3): Der Boden verschwindet in der Horizontfarbe des Himmels
	// statt mit einer Kante zu enden (vorher „eckige Platte“ hinter dem Bergkranz). Als
	// Leuchten, damit er genau so hell ist wie der (unbeleuchtete) Himmel dahinter.
	float hz = far_haze.y > 0.0 ? smoothstep(far_haze.x, far_haze.y, cam_d) : 0.0;
	ALBEDO = col * (1.0 - hz);
	EMISSION = (water_glow * (1.0 - sky_lamp * 0.85) + haze_color * wet_sheen) * (1.0 - hz) + haze_color * hz;
	ROUGHNESS = 1.0;
}
