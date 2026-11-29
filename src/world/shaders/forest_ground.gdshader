// Boden der Ego-Welt (M3 Teil B): Waldboden, Rodungsfläche und Kronendach-Impostor über
// alle Größenordnungen, stilisierter Amazonas-Umriss mit Flüssen, Savanne, Anden, Atlantik.
// Das Rodungsmuster ist dieselbe Formel wie ClearingPattern.gain() (src/core/
// clearing_pattern.gd); alle Parameter setzt ForestRenderer aus shader_params().
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;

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
// Welt-Feedback (WorldMood, M3 Teil C): Bodenfarbe der Rodung an der Front und auf altem
// Rodungsland (sRGB), Zustand 0 = satt grün, 0,5 = beige, 1 = grau.
uniform vec3 ground_fresh : source_color = vec3(0.42, 0.66, 0.24);
uniform vec3 ground_old : source_color = vec3(0.6, 0.68, 0.33);
uniform float ground_state = 0.0;

const vec3 FLOOR = vec3(0.23, 0.33, 0.15);
const vec3 SOIL = vec3(0.78, 0.58, 0.35);
const vec3 SOIL_RED = vec3(0.74, 0.43, 0.27);
const vec3 PASTURE = vec3(0.66, 0.76, 0.33);
const vec3 SOY = vec3(0.89, 0.8, 0.43);
const vec3 STUMP = vec3(0.45, 0.3, 0.18);
const vec3 LEAF_DEEP = vec3(0.1, 0.43, 0.2);
const vec3 LEAF_MID = vec3(0.21, 0.6, 0.23);
const vec3 LEAF_LIGHT = vec3(0.45, 0.74, 0.22);
const vec3 LEAF_TEAL = vec3(0.14, 0.58, 0.38);
const vec3 SAVANNA = vec3(0.77, 0.74, 0.4);
const vec3 SAVANNA_DRY = vec3(0.84, 0.72, 0.42);
const vec3 ROCK = vec3(0.58, 0.5, 0.43);
const vec3 SNOW = vec3(0.95, 0.96, 0.98);
const vec3 OCEAN = vec3(0.13, 0.42, 0.75);
const vec3 OCEAN_SHALLOW = vec3(0.25, 0.62, 0.82);
const vec3 RIVER = vec3(0.27, 0.58, 0.84);
const vec3 ROAD = vec3(0.82, 0.7, 0.5);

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

// x: Abstand zum nächsten Zellpunkt (0..~1), y: Zufallswert der Zelle.
vec2 voronoi(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float best = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash22(i + g);
			vec2 d = g + 0.15 + o * 0.7 - f;
			float dd = dot(d, d);
			if (dd < best) {
				best = dd;
				id = hash12(i + g + 17.0);
			}
		}
	}
	return vec2(sqrt(best), id);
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

// Erdstraßen auf gerodetem Land (ab ~250 m Rodungsradius, also ab Stufe 3): Hauptstraßen entlang der Speichen, Seitenstraßen der
// Fischgräte. Breite 7 bzw. 5 m; kleiner als ein Bildpunkt bleiben sie als feine Linie
// sichtbar (schwächer), damit das Muster aus jeder Höhe lesbar ist.
float roads(float r, float th, float px, float q) {
	float m = 0.0;
	for (int k = 0; k < 5; k++) {
		float d = mod(th - spoke_angles[k] + PI, TAU) - PI;
		if (abs(d) >= PI * 0.5) {
			continue;
		}
		float lateral = abs(r * sin(d));
		float a = r * cos(d);
		float w = max(7.0, px * 1.2);
		float fade = mix(0.45, 1.0, clamp(7.0 / (px * 1.2), 0.0, 1.0));
		m = max(m, (1.0 - smoothstep(w * 0.5 - px * 0.5, w * 0.5 + px * 0.5, lateral)) * fade);
		if (a > 1.0) {
			float j = round((log(a) - branch_phases[k]) / branch_step);
			float sj = exp(j * branch_step + branch_phases[k]);
			// Seitenstraßen nur im äußeren Teil der Rodung (innen ist alles Fläche); hinter der
			// Front bleiben sie als Pisten sichtbar, damit die Fischgräte lesbar ist.
			if (lateral < sj * branch_length && q > 0.3) {
				float wb = max(5.0, px * 1.0);
				float fb = mix(0.45, 0.85, clamp(5.0 / px, 0.0, 1.0)) * smoothstep(0.3, 0.6, q);
				m = max(m, (1.0 - smoothstep(wb * 0.5 - px * 0.5, wb * 0.5 + px * 0.5, abs(a - sj))) * fb);
			}
		}
	}
	return m;
}

// Sichtbarkeit eines Musters mit Zellgröße s bei px Metern je Bildpunkt.
float lod_vis(float px, float s) {
	return 1.0 - smoothstep(0.08, 0.35, px / s);
}

vec3 leaf_color(float id) {
	if (id < 0.3) {
		return LEAF_MID;
	} else if (id < 0.55) {
		return LEAF_LIGHT;
	} else if (id < 0.8) {
		return LEAF_DEEP;
	}
	return LEAF_TEAL;
}

// Kronendach von oben: Kronen-Kuppeln in sieben Größenordnungen (5 m bis 600 km), jede
// blendet aus, sobald sie kleiner als wenige Bildpunkte wird.
vec3 canopy(vec2 p, float px) {
	float big = vnoise(p / 90000.0) * 0.6 + vnoise(p / 23000.0) * 0.4;
	vec3 c = mix(LEAF_MID, LEAF_DEEP, smoothstep(0.35, 0.75, big) * 0.6);
	c = mix(c, LEAF_LIGHT, smoothstep(0.55, 0.9, vnoise(p / 7000.0 + 3.1)) * 0.35);
	float scale = 600000.0;
	for (int k = 0; k < 7; k++) {
		float vis = lod_vis(px, scale);
		if (vis > 0.001) {
			vec2 v = voronoi(p / scale + float(k) * 7.31);
			float dome = 1.0 - v.x * v.x;
			vec3 tint = mix(vec3(1.0), leaf_color(v.y) / LEAF_MID, k >= 5 ? 0.85 : 0.35);
			vec3 shaded = c * tint * (0.72 + 0.45 * dome);
			c = mix(c, shaded, vis * (k >= 5 ? 1.0 : 0.55));
		}
		scale /= 5.4;
	}
	return c;
}

// Waldboden unter den Einzelbäumen.
vec3 forest_floor(vec2 p, float px) {
	float n = vnoise(p / 2.3) * 0.6 + vnoise(p / 9.0) * 0.4;
	return FLOOR * (0.8 + 0.35 * n);
}

// Gerodeter Boden: Farbe nach dem Bodenzustand (frisch an der Front, älter innen), Erdflecken
// und Stümpfe auf dem Baumraster, weit hinter der Front Folgenutzung (Weide, Soja, rote
// Erde) als Felderteppich, der mit dem Zustand ebenfalls vergraut.
vec3 cleared_ground(vec2 p, float px, float q, float depth_m) {
	float nv = lod_vis(px, 3.1);
	float n = mix(0.5, vnoise(p / 3.1), nv) * 0.5 + mix(0.5, vnoise(p / 17.0), lod_vis(px, 17.0)) * 0.5;
	float big = mix(0.5, vnoise(p / 160.0 + 5.0), lod_vis(px, 160.0));
	// Alter: innen (q klein) bzw. weit hinter der Front älter als an der Front.
	float age = max(smoothstep(0.0, 0.65, 1.0 - q), smoothstep(40.0, 900.0, depth_m) * 0.7);
	age = clamp(age + (big - 0.5) * 0.5, 0.0, 1.0);
	vec3 base = mix(ground_fresh, ground_old, age);
	// Erdflecken (Fahrspuren, aufgewühlter Boden): im grünen Zustand braun, später rot
	// bzw. aschgrau; je trockener, desto größer.
	float dirt_amt = mix(0.15, 0.6, ground_state);
	float dirt = smoothstep(0.62 - dirt_amt * 0.3, 0.8 - dirt_amt * 0.3, mix(0.5, vnoise(p / 7.0 + 2.3), lod_vis(px, 7.0)) * 0.6 + big * 0.4);
	vec3 dirt_col = mix(SOIL, SOIL_RED, smoothstep(0.2, 0.55, ground_state) * (1.0 - smoothstep(0.75, 1.0, ground_state)));
	dirt_col = mix(dirt_col, ground_old * 0.85, smoothstep(0.7, 1.0, ground_state));
	vec3 soil = mix(base, dirt_col, dirt * mix(0.45, 0.7, ground_state));
	soil *= 0.86 + 0.24 * n;
	// Großflächige Flecken (Brandstellen, Fahrspuren, unterschiedlich alte Schläge) in
	// Kilometer-Größe: aus Flugzeug und Ballon ist die Front sonst eine glatte Fläche.
	float patch_a = mix(0.5, vnoise(p / 1800.0 + 3.7), lod_vis(px, 1800.0));
	float patch_b = mix(0.5, vnoise(p / 9000.0 - 1.3), lod_vis(px, 9000.0));
	float patches = patch_a * 0.55 + patch_b * 0.45;
	soil = mix(soil, dirt_col * 0.9, smoothstep(0.56, 0.8, patches) * 0.4);
	soil *= 0.9 + 0.2 * patches;
	// Stümpfe auf dem Baumraster (3,8 m), solange sie größer als ein Bildpunkt sind.
	float sv = lod_vis(px, 3.78);
	if (sv > 0.001) {
		vec2 cell = floor(p / 3.78);
		vec2 o = hash22(cell) * 0.6 + 0.2;
		float d = length(fract(p / 3.78) - o) * 3.78;
		float has = step(0.25, hash12(cell + 9.0));
		soil = mix(soil, STUMP, (1.0 - smoothstep(0.32, 0.45, d)) * has * sv);
	}
	soil = mix(soil, soil * 0.93, (1.0 - sv) * 0.6);
	// Felder in gedrehten Blöcken von 3 km, Parzellen ~250 m; kleiner als ein paar
	// Bildpunkte: Mittelwert (sonst flimmert es aus der Höhe).
	vec2 pp = p + vec2(1731.0, -977.0);
	vec2 block = floor(pp / 3000.0);
	float ang = hash12(block) * 1.2;
	mat2 rot = mat2(vec2(cos(ang), sin(ang)), vec2(-sin(ang), cos(ang)));
	vec2 fp = rot * pp / vec2(260.0, 170.0);
	float fid = hash12(floor(fp) + block * 13.0);
	vec3 field = fid < 0.3 ? PASTURE : (fid < 0.5 ? SOY : (fid < 0.75 ? SOIL : SOIL_RED));
	vec2 fe = abs(fract(fp) - 0.5);
	field *= 1.0 - smoothstep(0.42, 0.5, max(fe.x, fe.y)) * 0.18 * lod_vis(px, 120.0);
	// Regionen mit mehr Weide, Soja oder roter Erde, damit große Flächen nicht einfarbig sind.
	float reg = vnoise(p / 45000.0 + 11.0);
	float reg2 = vnoise(p / 12000.0 - 4.0);
	vec3 field_avg = mix(mix(SOIL_RED, PASTURE, smoothstep(0.3, 0.7, reg)), SOY, smoothstep(0.55, 0.85, reg2) * 0.6);
	field_avg = mix(field_avg, PASTURE * 0.3 + SOY * 0.2 + SOIL * 0.25 + SOIL_RED * 0.25, 0.15);
	// Großparzellen (Betriebe à 3 km, Regionen à 17 km) mit eigener Hauptnutzung: aus
	// Ballon, Kapsel und Station bleibt das Rodungsland ein Flickenteppich statt einer Fläche.
	// Betriebe als Voronoi-Zellen (nicht als gedrehtes Raster: gedrehte Raster je Block
	// zerschneiden sich an den Blockgrenzen zu Dreiecken).
	float bid = voronoi(pp / 3000.0 + 41.0).y;
	vec3 farm = bid < 0.3 ? PASTURE : (bid < 0.5 ? SOY : (bid < 0.72 ? SOIL : (bid < 0.88 ? SOIL_RED : PASTURE * 0.85)));
	vec2 rp = (pp + vec2(5300.0, 2100.0)) / 17000.0;
	float rid = hash12(floor(rp) + 77.0);
	vec3 region = rid < 0.35 ? PASTURE : (rid < 0.6 ? SOY : (rid < 0.85 ? SOIL_RED : SOIL));
	field_avg = mix(field_avg, region, 0.35 * lod_vis(px, 17000.0 * 3.0));
	field_avg = mix(field_avg, farm, 0.5 * lod_vis(px, 3000.0 * 2.0));
	field = mix(field_avg, field, lod_vis(px, 170.0));
	// Ausgelaugte Felder: mit dem Bodenzustand Richtung Grau.
	float fl = dot(field, vec3(0.3, 0.59, 0.11));
	field = mix(field, mix(vec3(fl) * 1.08, ground_old, 0.3), smoothstep(0.5, 1.0, ground_state) * 0.4);
	// Großflächige Helligkeitsunterschiede (Regionen alter und neuer Flächen), damit das
	// Rodungsland aus dem Weltraum nicht einfarbig wirkt.
	field *= 0.84 + 0.3 * vnoise(p / 26000.0 + 7.0);
	// Folgenutzung erst weit hinter der Front (ab ~1,5–5 km), vorne frischer Kahlschlag.
	float later = (1.0 - smoothstep(0.35, 0.75, q)) * smoothstep(1500.0, 5000.0, depth_m);
	return mix(soil, field, later * 0.75);
}

// Außerhalb des Regenwalds: Atlantik (Nordosten), Anden (Westen), sonst Savanne.
vec3 outside(vec2 p, float th, float dout, float px) {
	float ra = amazon_radius;
	float n = vnoise(p / 40000.0);
	vec3 sav = mix(SAVANNA, SAVANNA_DRY, vnoise(p / 120000.0 + 2.0));
	sav *= 0.9 + 0.15 * vnoise(p / 9000.0);
	float west = smoothstep(2.35, 2.75, abs(th));
	if (west > 0.0) {
		float ridge = 1.0 - abs(vnoise(p / 26000.0) * 2.0 - 1.0);
		float band = smoothstep(0.02 * ra, 0.08 * ra, dout) * (1.0 - smoothstep(0.22 * ra, 0.35 * ra, dout));
		vec3 rock = mix(ROCK * 0.8, ROCK * 1.15, ridge);
		rock = mix(rock, SNOW, smoothstep(0.78, 0.9, ridge) * band);
		sav = mix(sav, rock, band * west);
	}
	float east = smoothstep(-1.95, -1.6, th) * (1.0 - smoothstep(0.05, 0.4, th));
	float coast = 0.04 * ra * (0.6 + 0.8 * n);
	float sea = smoothstep(coast - 0.006 * ra, coast + 0.006 * ra, dout) * east;
	vec3 ocean = mix(OCEAN_SHALLOW, OCEAN, smoothstep(coast, coast + 0.12 * ra, dout));
	return mix(sav, ocean, sea);
}

float river_mask(float dist, float width, float px) {
	float w = max(width, px * 1.2);
	float fade = width / w;
	return (1.0 - smoothstep(w * 0.5 - px, w * 0.5 + px, dist)) * mix(0.55, 1.0, fade);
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
		forest *= mix(0.62, 1.0, smoothstep(2.0, 25.0, px));
		// Schatten des Waldrands (bis ~8 m bzw. 2 Bildpunkte).
		float dist_m = max(clear_radius - eff, 0.0) * g;
		vec3 bare = cleared_ground(p, px, q, dist_m);
		bare = mix(bare, ROAD, roads(r, th, px, q) * (1.0 - smoothstep(0.85, 1.0, q)) * 0.75
			* smoothstep(250.0, 600.0, clear_radius));
		float shadow = max(1.0 - smoothstep(0.0, 8.0, dist_m), 1.0 - smoothstep(0.5, 2.5, -s));
		bare *= 1.0 - 0.35 * shadow * step(s, 0.0);
		col = mix(bare, forest, smoothstep(-0.7, 0.7, s));
		// Waldgrenze zur Savanne weich.
		float to_edge = (orad - r) / max(px, 1.0);
		col = mix(col, outside(p, th, 0.0, px), (1.0 - smoothstep(0.0, 3.0, to_edge)) * 0.5);
	}
	col = mix(col, RIVER, rivers(p, px));
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
