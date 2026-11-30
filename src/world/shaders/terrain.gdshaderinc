// Höhenfeld der kompakten Welt (M5.5b Teil 3): dieselbe Formel wie Terrain.sample()
// (src/core/terrain.gd), damit Bäume, Figuren und Spieler nie über oder unter dem Boden
// stehen. Uniforms aus Terrain.shader_params(), die Detailkachel (FORMAT_RF, 256 × 256) setzt
// TerrainLook. Die Detailkachel wird mit texelFetch gelesen und von Hand bilinear
// interpoliert (exakt wie die CPU); sie hat die Periode des Render-Ursprungs (2.048 m) und wird
// deshalb mit lokalen Koordinaten gelesen. Alles andere rechnet in Weltkoordinaten
// (lokal + world_origin). Der Fluss ist der Abstand zu einer glatten Mäanderkurve (Konzept 0c.7).
#ifndef WORLD_ORIGIN_DEFINED
#define WORLD_ORIGIN_DEFINED
// Gleitender Render-Ursprung (M5.5): Weltkoordinate = lokale Koordinate + world_origin.
uniform vec2 world_origin = vec2(0.0);
#endif

uniform sampler2D terrain_detail : filter_nearest, repeat_enable;
// 0 = flacher Boden (Höhe 0), 1 = Gelände.
uniform float terrain_enabled = 0.0;
uniform float terrain_hill_coef[30];
uniform float terrain_hill_amp[5];
uniform float terrain_river_coef[11];
uniform float terrain_mesa_coef[4];
uniform float terrain_ring_coef[2];
uniform float terrain_ridge_coef[16];
uniform float terrain_hill_offset = 10.0;
uniform float terrain_water_level = -2.5;
// Flussbett, Seegrund, Aue (m).
uniform vec3 terrain_beds = vec3(-4.5, -6.5, 1.2);
uniform vec2 terrain_flat = vec2(120.0, 450.0);
// Werkssiedlung: Mitte x, z, halbe Kanten; Übergang (m).
uniform vec4 terrain_pad = vec4(40.0, 200.0, 80.0, 52.0);
uniform float terrain_pad_margin = 60.0;
// Breite min, Breite max, Uferbreite, Auenbreite.
uniform vec4 terrain_river_shape = vec4(22.0, 34.0, 26.0, 140.0);
// See: Lage entlang der Flussachse, Halbachsen entlang/quer.
uniform vec3 terrain_lake = vec3(-620.0, 170.0, 105.0);
// Tafelberg: Radius, Höhe, Wand, Hangfuß; Anteil Hangfuß, Rauschen.
uniform vec4 terrain_mesa_shape = vec4(170.0, 150.0, 0.1, 0.28);
uniform vec2 terrain_mesa_extra = vec2(0.18, 0.012);
// Bergkranz: Innenradius, Wellen (3er, 5er), Hochplateau; Stufen (Fuß, voll, Ende, aus).
uniform vec4 terrain_ring = vec4(1330.0, 0.07, 0.045, 140.0);
uniform vec4 terrain_ring_step = vec4(1.0, 1.75, 2.8, 3.8);
uniform float terrain_gorge = 8.0;
// Gebirgssockel, Gratshöhe (m).
uniform vec2 terrain_lifts = vec2(260.0, 1050.0);
// Bergnebelwald ab, Baumgrenze, Schneegrenze (m) – für die Farben im Boden-Shader.
uniform vec3 terrain_zones = vec3(400.0, 800.0, 820.0);

float terrain_detail_at(vec2 lp) {
	vec2 u = lp / 8.0;
	vec2 fl = floor(u);
	vec2 f = u - fl;
	ivec2 i0 = ivec2(fl) & ivec2(255);
	ivec2 i1 = (i0 + ivec2(1)) & ivec2(255);
	float a = mix(texelFetch(terrain_detail, i0, 0).r, texelFetch(terrain_detail, ivec2(i1.x, i0.y), 0).r, f.x);
	float b = mix(texelFetch(terrain_detail, ivec2(i0.x, i1.y), 0).r, texelFetch(terrain_detail, i1, 0).r, f.x);
	return mix(a, b, f.y);
}

float terrain_hills(vec2 w) {
	float h = 0.0;
	for (int i = 0; i < 5; i++) {
		int o = i * 6;
		float u = terrain_hill_coef[o] * w.x + terrain_hill_coef[o + 1] * w.y + terrain_hill_coef[o + 4];
		float v = terrain_hill_coef[o + 2] * w.x + terrain_hill_coef[o + 3] * w.y + terrain_hill_coef[o + 5];
		h += terrain_hill_amp[i] * sin(u) * sin(v);
	}
	return h;
}

// (Lage entlang der Achse, Abstand zur Flussmitte mit Vorzeichen, halbe Breite).
vec3 terrain_river_frame(vec2 w) {
	float u = terrain_river_coef[0] * w.x + terrain_river_coef[1] * w.y;
	float v = -terrain_river_coef[1] * w.x + terrain_river_coef[0] * w.y - terrain_river_coef[2];
	float a1 = terrain_river_coef[4] * u + terrain_river_coef[5];
	float a2 = terrain_river_coef[7] * u + terrain_river_coef[8];
	float vm = v - terrain_river_coef[3] * sin(a1) - terrain_river_coef[6] * sin(a2);
	float dv = terrain_river_coef[3] * terrain_river_coef[4] * cos(a1)
		+ terrain_river_coef[6] * terrain_river_coef[7] * cos(a2);
	float half_w = 0.5 * mix(terrain_river_shape.x, terrain_river_shape.y,
		0.5 + 0.5 * sin(terrain_river_coef[9] * u + terrain_river_coef[10]));
	return vec3(u, vm / sqrt(1.0 + dv * dv), half_w);
}

float terrain_ring_ratio(vec2 w, float r) {
	float th = atan(w.y, w.x);
	float k = 1.0 + terrain_ring.y * sin(3.0 * th + terrain_ring_coef[0])
		+ terrain_ring.z * sin(5.0 * th + terrain_ring_coef[1]);
	return r / (terrain_ring.x * k);
}

float terrain_mountain_mask(float ring) {
	if (ring <= terrain_ring_step.x) {
		return 0.0;
	}
	return smoothstep(terrain_ring_step.x, terrain_ring_step.y, ring)
		* (1.0 - smoothstep(terrain_ring_step.z, terrain_ring_step.w, ring));
}

float terrain_ridges(vec2 w) {
	float g = 0.0;
	for (int i = 0; i < 4; i++) {
		int o = i * 4;
		float v = 1.0 - abs(sin(terrain_ridge_coef[o] * w.x + terrain_ridge_coef[o + 1] * w.y + terrain_ridge_coef[o + 2]));
		g += terrain_ridge_coef[o + 3] * v * v;
	}
	return g;
}

float terrain_mesa(vec2 w, float d) {
	vec2 dd = w - vec2(terrain_mesa_coef[0], terrain_mesa_coef[1]);
	float dist = length(dd);
	if (dist > terrain_mesa_shape.x * 1.8) {
		return 0.0;
	}
	float th = atan(dd.y, dd.x);
	float wob = 1.0 + 0.12 * sin(3.0 * th + terrain_mesa_coef[2]) + 0.06 * sin(7.0 * th + terrain_mesa_coef[3]);
	float s = 1.0 - dist / (terrain_mesa_shape.x * wob) + terrain_mesa_extra.y * d;
	float main_m = smoothstep(0.0, terrain_mesa_shape.z, s);
	float talus = smoothstep(-terrain_mesa_shape.w, terrain_mesa_shape.z, s);
	return (1.0 - terrain_mesa_extra.x) * main_m + terrain_mesa_extra.x * talus;
}

float terrain_lake_mask(float u, float v) {
	vec2 e = vec2((u - terrain_lake.x) / terrain_lake.y, v / terrain_lake.z);
	return 1.0 - smoothstep(0.72, 1.0, length(e));
}

float terrain_flat_factor(vec2 w, float r) {
	float base = 1.0 - smoothstep(terrain_flat.x, terrain_flat.y, r);
	vec2 q = abs(w - terrain_pad.xy) - terrain_pad.zw;
	float box = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0);
	return max(base, 1.0 - smoothstep(0.0, terrain_pad_margin, box));
}

// Abstand (m) zum nächsten Flussufer (negativ im Fluss) an der lokalen Position.
// Wie Terrain.river_distance().
float terrain_river_edge_at(vec2 lp) {
	vec3 rv = terrain_river_frame(lp + world_origin);
	return abs(rv.y) - rv.z;
}

// Geländehöhe (m) an der lokalen Position lp (x, z). Wie Terrain.sample().x.
float terrain_height(vec2 lp) {
	if (terrain_enabled < 0.5) {
		return 0.0;
	}
	vec2 w = lp + world_origin;
	float r = length(w);
	float d = terrain_detail_at(lp);
	float land = terrain_hill_offset + terrain_hills(w) + d;
	float ring = terrain_ring_ratio(w, r);
	float mnt = terrain_mountain_mask(ring);
	land += smoothstep(terrain_ring_step.x, terrain_ring_step.y + 0.2, ring) * terrain_ring.w;
	if (mnt > 0.0) {
		land += mnt * (terrain_lifts.x + terrain_lifts.y * terrain_ridges(w));
	}
	float m = terrain_mesa(w, d);
	if (m > 0.0) {
		land += m * terrain_mesa_shape.y;
	}
	vec3 rv = terrain_river_frame(w);
	float dist = abs(rv.y);
	float bank = terrain_river_shape.z;
	float valley = 1.0 - smoothstep(rv.z + bank, rv.z + bank + terrain_river_shape.w, dist);
	land = mix(land, terrain_beds.z, valley * (1.0 - mnt));
	land *= 1.0 - terrain_flat_factor(w, r);
	float channel = 1.0 - smoothstep(rv.z, rv.z + bank * (1.0 + terrain_gorge * mnt), dist);
	float h = mix(land, terrain_beds.x, channel);
	float lake = terrain_lake_mask(rv.x, rv.y);
	if (lake > 0.0) {
		h = mix(h, terrain_beds.y, lake);
	}
	return h;
}
