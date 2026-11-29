// Boden der Ego-Welt (M3 Teil B, Cartoon-Look M5): Waldboden, Rodungsfläche und
// Kronendach-Impostor über alle Größenordnungen, stilisierter Amazonas-Umriss mit Flüssen,
// Savanne, Anden, Atlantik. Das Rodungsmuster ist dieselbe Formel wie ClearingPattern.gain()
// (src/core/clearing_pattern.gd); diese Parameter setzt ForestRenderer aus shader_params(),
// alle Farben aus Palette.ground_shader_params() (src/core/palette.gd).
//
// M5: klare, flächige Farben statt Rauschen (Cartoon), Kanten geglättet nach Bildpunkt-
// größe (keine Treppen, kein Flimmern), Felder als Patchwork mit hellen Wegen, Kronendach
// mit Licht- und Schattenseite, Wolkenschatten, Atmosphären-Dunst am Erdrand, Toon-Licht.
shader_type spatial;
render_mode specular_disabled;

#include "res://src/world/shaders/toon_light.gdshaderinc"
#include "res://src/world/shaders/clouds.gdshaderinc"

uniform float amazon_radius = 1331706.0;
uniform float spoke_angles[5];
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
uniform vec2 outline_blend = vec2(0.004, 0.4);
// Rodungsradius ρ(gefällt + Start-Lichtung) in Metern.
uniform float clear_radius = 8.0;
// Innerhalb stehen Einzelbäume (Boden = Waldboden), außerhalb Kacheln/Kronendach.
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
uniform vec3 limb_color : source_color = vec3(0.45, 0.72, 1.0);

// Palette (Palette.ground_shader_params()).
uniform vec3 col_floor : source_color = vec3(0.26, 0.45, 0.17);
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
	if (a > 1e-6) {
		float j = round((log(a) - branch_phases[k]) / branch_step);
		float s = exp(j * branch_step + branch_phases[k]);
		float along = (a - s) / (s * branch_half_width);
		float reach = 1.0 - lateral / (s * branch_length);
		if (reach > 0.0) {
			best = max(best, branch_gain * exp(-along * along) * reach);
		}
	}
	return best;
}

float gain_f(float r, float th) {
	float ra = amazon_radius;
	float u = log(max(r, 1e-6));
	float detail = 1.0 - smoothstep(detail_fade.x * ra, detail_fade.y * ra, r);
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
// entlang der Speichen (9 m), Seitenstraßen der Fischgräte (6 m); aus jeder Höhe als feine
// helle Linie lesbar, aus der Nähe mit Randstreifen und Fahrspuren.
vec3 roads(float r, float th, float px, float q) {
	vec3 m = vec3(0.0);
	for (int k = 0; k < 5; k++) {
		float d = mod(th - spoke_angles[k] + PI, TAU) - PI;
		if (abs(d) >= PI * 0.5) {
			continue;
		}
		float lateral = abs(r * sin(d));
		float a = r * cos(d);
		m = max(m, road_profile(lateral, 9.0, px));
		if (a > 1.0) {
			float j = round((log(a) - branch_phases[k]) / branch_step);
			float sj = exp(j * branch_step + branch_phases[k]);
			// Seitenstraßen nur im äußeren Teil der Rodung (innen ist alles Fläche); hinter der
			// Front bleiben sie als Pisten sichtbar, damit die Fischgräte lesbar ist.
			if (lateral < sj * branch_length && q > 0.3) {
				m = max(m, road_profile(abs(a - sj), 6.0, px) * 0.9 * smoothstep(0.3, 0.6, q));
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
	vec2 sun2 = normalize(sun_dir.xz + vec2(1e-4));
	float scale = 3800.0;
	for (int k = 0; k < 4; k++) {
		float vis = lod_vis(px, scale);
		if (vis > 0.001) {
			vec4 v = voronoi(p / scale + float(k) * 7.31);
			// Kuppel: Normale zeigt vom Zellpunkt weg; Sonnenseite hell, Gegenseite dunkler.
			float facing = dot(-v.xy, sun2) / max(v.z, 0.05);
			float lit = smoothstep(-0.25, 0.25, facing * v.z * 2.2);
			float seam = smoothstep(0.42, 0.62, v.z);
			vec3 tint = k >= 2 ? leaf_color(v.w) : mix(c, leaf_color(v.w), 0.5);
			vec3 crown = mix(tint * 0.78, tint * 1.12, lit);
			if (k >= 2 && v.w > 0.94) {
				crown = mix(crown, v.w > 0.97 ? col_bloom_pink : col_bloom_yellow, 0.7);
			}
			crown *= 1.0 - seam * 0.35;
			c = mix(c, crown, vis * (k >= 2 ? 0.9 : 0.6));
		}
		scale /= 5.4;
	}
	return c;
}

// Waldboden unter den Einzelbäumen: dunkles Moosgrün mit helleren Flecken.
vec3 forest_floor(vec2 p, float px) {
	float n = lnoise(p, 2.3, px) * 0.6 + lnoise(p, 9.0, px) * 0.4;
	return col_floor * mix(0.86, 1.14, aastep(0.52, n, 0.06));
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

// Gerodeter Boden: Farbe nach Bodenzustand (frisch an der Front, älter innen) in klaren
// Stufen, Erdflecken als Kleckse, Stümpfe auf dem Baumraster, weit hinter der Front das
// Patchwork der Folgenutzung, das mit dem Zustand zum Sand hin ausbleicht.
vec3 cleared_ground(vec2 p, float px, float q, float depth_m, float cam_d) {
	float big = lnoise(p + 5.0, 160.0, px);
	// Alter: innen (q klein) bzw. weit hinter der Front älter als an der Front.
	float age = max(smoothstep(0.0, 0.65, 1.0 - q), smoothstep(40.0, 900.0, depth_m) * 0.7);
	age = clamp(age + (big - 0.5) * 0.4, 0.0, 1.0);
	// Drei Stufen statt Verlauf (Cartoon): frisch, mittel, alt.
	float age_steps = aastep(0.33, age, 0.04) * 0.5 + aastep(0.66, age, 0.04) * 0.5;
	vec3 base = mix(ground_fresh, ground_old, age_steps);
	// Erdflecken (Fahrspuren, aufgewühlter Boden) als klare Kleckse: im frischen Zustand
	// erdig-orange, später rot; je trockener, desto größer.
	float dirt_amt = mix(0.12, 0.45, ground_state);
	float dn = lnoise(p + 2.3, 7.0, px) * 0.55 + big * 0.45;
	float dirt = aastep(0.68 - dirt_amt * 0.3, dn, clamp(px / 7.0 * 0.5, 0.02, 0.2)) * lod_vis(px, 25.0);
	vec3 dirt_col = mix(col_soil, col_soil_red, smoothstep(0.2, 0.6, ground_state));
	vec3 soil = mix(base, dirt_col, dirt * 0.6);
	// Großflächige Schläge unterschiedlichen Alters (km): heller und dunkler in zwei Stufen.
	float patches = lnoise(p + 3.7, 1800.0, px) * 0.55 + lnoise(p - 1.3, 9000.0, px) * 0.45;
	soil *= mix(0.94, 1.06, aastep(0.55, patches, clamp(px / 1800.0, 0.02, 0.12)));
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
	return mix(soil, field, later * 0.8);
}

// Außerhalb des Regenwalds: Atlantik (Nordosten) mit Tiefenstufen, Brandung und Strand,
// Anden (Westen) mit Schneegipfeln, sonst Savanne in zwei Tönen.
vec3 outside(vec2 p, float th, float dout, float px) {
	float ra = amazon_radius;
	float n = vnoise(p / 40000.0);
	float sw = clamp(px / 30000.0, 0.02, 0.1);
	float sv = vnoise(p / 120000.0 + 2.0) * 0.7 + lnoise(p, 30000.0, px) * 0.3;
	vec3 sav = mix(col_savanna, col_savanna_dry, aastep(0.52, sv, sw));
	sav *= mix(0.95, 1.05, aastep(0.5, lnoise(p, 9000.0, px), 0.08));
	float west = smoothstep(2.35, 2.75, abs(th));
	if (west > 0.0) {
		float ridge = 1.0 - abs(vnoise(p / 26000.0) * 2.0 - 1.0);
		float band = smoothstep(0.02 * ra, 0.08 * ra, dout) * (1.0 - smoothstep(0.22 * ra, 0.35 * ra, dout));
		vec3 rock = mix(col_rock * 0.85, col_rock * 1.12, aastep(0.55, ridge, 0.05));
		rock = mix(rock, col_snow, aastep(0.82, ridge, 0.03) * band);
		sav = mix(sav, rock, band * west);
	}
	float east = smoothstep(-1.95, -1.6, th) * (1.0 - smoothstep(0.05, 0.4, th));
	float coast = 0.04 * ra * (0.6 + 0.8 * n);
	float cw = max(px * 0.8, 600.0);
	float sea = aastep(coast, dout, cw) * east;
	// Tiefenstufen: flach türkis, dann mittel, dann tiefblau.
	float depth = (dout - coast) / (0.12 * ra);
	vec3 ocean = mix(col_ocean_shallow, mix(col_ocean_shallow, col_ocean, 0.55), aastep(0.12, depth, 0.02));
	ocean = mix(ocean, col_ocean, aastep(0.4, depth, 0.03));
	// Brandung als heller Saum vor der Küste, dahinter ein Strandstreifen.
	float surf = line_mask(abs(dout - coast - 2500.0), 1800.0, px) * east;
	ocean = mix(ocean, col_surf, surf * 0.8);
	float beach = line_mask(abs(dout - coast + 1500.0), 2400.0, px) * east * (1.0 - sea);
	sav = mix(sav, col_soy, beach * 0.7);
	return mix(sav, ocean, sea);
}

float river_mask(float dist, float width, float px) {
	return line_mask(dist, width, px);
}

// Amazonas mit zwei Nebenflüssen (stilisiert, weit weg von der Mitte).
float rivers(vec2 p, float px) {
	float ra = amazon_radius;
	float zr = -0.2 * ra + 0.05 * ra * sin(p.x / (0.25 * ra) + 1.3) + 0.012 * ra * sin(p.x / (0.05 * ra));
	float m = 0.0;
	if (p.x > -1.25 * ra && p.x < 1.9 * ra) {
		float width = mix(2500.0, 9000.0, smoothstep(-ra, ra, p.x));
		m = river_mask(abs(p.y - zr) * 0.97, width, px);
	}
	if (p.y > zr && p.y < 0.62 * ra) {
		float xm = -0.28 * ra + 0.18 * p.y + 0.03 * ra * sin(p.y / (0.08 * ra));
		m = max(m, river_mask(abs(p.x - xm) * 0.98, 2200.0, px));
	}
	if (p.y < zr && p.y > -0.62 * ra) {
		float xn = -0.45 * ra - 0.3 * (p.y + 0.2 * ra) + 0.02 * ra * sin(p.y / (0.06 * ra));
		m = max(m, river_mask(abs(p.x - xn) * 0.96, 2000.0, px));
	}
	return m;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Erdkrümmung (Parabel um den Ursprung): in Bodennähe vernachlässigbar, aus der
	// Höhe liegt der Horizont dadurch an der richtigen Stelle.
	float dd = length(wp.xz);
	wp.y -= dd * dd / (2.0 * earth_radius);
	world_pos = wp;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	// Bodenfläche je Bildpunkt analytisch statt fwidth(p): Das Bodennetz ist wegen der
	// Erdkrümmung aus ebenen Dreiecken zusammengesetzt, fwidth springt an jeder Kante,
	// und die Detailstufen (lod_vis) zeigen dann Dreiecksfacetten.
	// Blickrichtung (Ansicht) ändert sich glatt über den Bildschirm, unabhängig vom Netz.
	float cam_d = length(VERTEX);
	float px_ang = length(fwidth(VERTEX / cam_d));
	float px = max(cam_d * px_ang / max(abs(dot(VERTEX / cam_d, NORMAL)), 0.03), 1e-4);
	float r = length(p);
	float th = atan(p.y, p.x);
	float orad = amazon_radius * outline_f(th);
	vec3 col;
	if (r >= orad) {
		col = outside(p, th, r - orad, px);
	} else {
		float g = gain_f(max(r, 1e-3), th);
		float eff = r / g;
		float ew = max(fwidth(eff), 1e-5);
		// s > 0: Wald, s < 0: gerodet (in Bildpunkten).
		float s = (eff - clear_radius) / ew;
		// Entfernung relativ zur Front ohne Straßen-Vorsprung (sonst Geisterstreifen).
		float q = r / max(clear_radius, 1e-3);
		vec3 forest = r < trees_radius ? forest_floor(p, px) : canopy(p, px);
		// Zwischen den nahen Baumgruppen liegt Schatten; aus großer Höhe zählt nur das Dach.
		forest *= mix(0.66, 1.0, smoothstep(2.0, 25.0, px));
		float dist_m = max(clear_radius - eff, 0.0) * g;
		vec3 bare = cleared_ground(p, px, q, dist_m, cam_d);
		vec3 rd = roads(r, th, px, q) * (1.0 - smoothstep(0.85, 1.0, q))
			* smoothstep(250.0, 600.0, clear_radius);
		bare = mix(bare, bare * 0.78, rd.y);
		bare = mix(bare, col_road, rd.x * 0.85);
		bare = mix(bare, col_soil * 0.95, rd.z * 0.6);
		// Schatten des Waldrands (bis ~8 m bzw. 2 Bildpunkte), kühl getönt.
		float shadow = max(1.0 - smoothstep(0.0, 8.0, dist_m), 1.0 - smoothstep(0.5, 2.5, -s));
		bare = mix(bare, bare * toon_shadow_tint * 0.75, 0.6 * shadow * step(s, 0.0));
		col = mix(bare, forest, smoothstep(-0.7, 0.7, s));
		// Waldgrenze zur Savanne weich.
		float to_edge = (orad - r) / max(px, 1.0);
		col = mix(col, outside(p, th, 0.0, px), (1.0 - smoothstep(0.0, 3.0, to_edge)) * 0.5);
	}
	col = mix(col, col_river, rivers(p, px));
	// Wolkenschatten (gleiche Dichtefunktion wie die Wolkenschicht, zur Sonne versetzt).
	if (cloud_shadow > 0.001) {
		vec2 sp = p + sun_dir.xz / max(sun_dir.y, 0.2) * cloud_height;
		float d = cloud_field(sp, px);
		float sh = aastep(0.5, d, clamp(fwidth(d) * 0.8, 0.002, 0.2));
		col = mix(col, col * toon_shadow_tint * 0.85, sh * 0.4 * cloud_shadow);
	}
	// Atmosphären-Dunst am Erdrand: je flacher der Blick, desto blauer (Cartoon-Erdkugel).
	if (limb_haze > 0.001) {
		vec3 n = normalize(vec3(world_pos.x / earth_radius, 1.0, world_pos.z / earth_radius));
		vec3 v = normalize(CAMERA_POSITION_WORLD - world_pos);
		float graze = 1.0 - clamp(dot(n, v), 0.0, 1.0);
		col = mix(col, limb_color, pow(graze, 3.0) * 0.75 * limb_haze);
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
