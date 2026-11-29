// Höhenfeld der freien Welt (M5.5 Teil 2): dieselbe Formel wie Terrain.height()
// (src/core/terrain.gd), damit Bäume, Figuren und Spieler nie über oder unter dem Boden
// stehen. Uniforms aus Terrain.shader_params(), die Detailkachel (FORMAT_RF, 256 × 256) setzt
// TerrainLook. Die Detailkachel wird mit texelFetch gelesen und von Hand bilinear
// interpoliert (exakt wie die CPU); sie hat die Periode des Render-Ursprungs (2.048 m) und wird
// deshalb mit lokalen Koordinaten gelesen. Hügel, Flüsse und Tafelberge rechnen in
// Weltkoordinaten (lokal + world_origin).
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
uniform float terrain_mesa_coef[9];
uniform float terrain_mesa_height_coef[3];
uniform float terrain_river_coef[22];
uniform float terrain_hill_offset = 20.0;
uniform float terrain_water_level = -2.5;
uniform float terrain_river_bed = -5.0;
uniform vec2 terrain_flat = vec2(120.0, 450.0);
uniform vec2 terrain_mesa_zone = vec2(600.0, 1500.0);
// Schwelle, Wandbreite, Hangfuß-Breite, Hangfuß-Anteil.
uniform vec4 terrain_mesa_shape = vec4(0.76, 0.035, 0.06, 0.15);
uniform float terrain_mesa_warp = 0.0016;
uniform vec2 terrain_mesa_heights = vec2(160.0, 420.0);
// Breite min, Breite max, Uferbreite.
uniform vec3 terrain_river_shape = vec3(30.0, 60.0, 45.0);
// Regionen (Nachtrag 6.1b): 3 Hochland- und 3 Gebirgswellen (kx, kz, Phase), Grate (kx, kz,
// Phase, Gewicht); Schwellen (Beginn, voll) und Abstände (Beginn, voll) je Region.
uniform float terrain_region_coef[18];
uniform float terrain_ridge_coef[16];
uniform vec4 terrain_highland = vec4(0.22, 0.42, 8000.0, 18000.0);
uniform vec4 terrain_mountain = vec4(0.45, 0.68, 50000.0, 110000.0);
// Hochland-Hub, Gebirgssockel, Gratshöhe (m).
uniform vec3 terrain_lifts = vec3(120.0, 700.0, 1800.0);
// Bergnebelwald ab, Baumgrenze, Schneegrenze (m) – für die Farben im Boden-Shader.
uniform vec3 terrain_zones = vec3(400.0, 1100.0, 1750.0);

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

float terrain_channel(vec2 w) {
	float ch = 0.0;
	for (int f = 0; f < 2; f++) {
		int c = f * 11;
		float dx = terrain_river_coef[c];
		float dz = terrain_river_coef[c + 1];
		float u = dx * w.x + dz * w.y;
		float v = -dz * w.x + dx * w.y;
		float a1 = terrain_river_coef[c + 4] * u + terrain_river_coef[c + 5];
		float a2 = terrain_river_coef[c + 7] * u + terrain_river_coef[c + 8];
		float vm = v - terrain_river_coef[c + 3] * sin(a1) - terrain_river_coef[c + 6] * sin(a2);
		float dv = terrain_river_coef[c + 3] * terrain_river_coef[c + 4] * cos(a1)
			+ terrain_river_coef[c + 6] * terrain_river_coef[c + 7] * cos(a2);
		float period = terrain_river_coef[c + 2];
		float dist = abs(mod(vm + period * 0.5, period) - period * 0.5) / sqrt(1.0 + dv * dv);
		float half_w = 0.5 * mix(terrain_river_shape.x, terrain_river_shape.y,
			0.5 + 0.5 * sin(terrain_river_coef[c + 9] * u + terrain_river_coef[c + 10]));
		ch = max(ch, 1.0 - smoothstep(half_w, half_w + terrain_river_shape.z, dist));
	}
	return ch;
}

float terrain_mesa_field(vec2 w) {
	float s = 0.0;
	for (int i = 0; i < 3; i++) {
		int o = i * 3;
		s += sin(terrain_mesa_coef[o] * w.x + terrain_mesa_coef[o + 1] * w.y + terrain_mesa_coef[o + 2]);
	}
	return s / 3.0;
}

float terrain_region_field(vec2 w, int first) {
	float s = 0.0;
	for (int i = first; i < first + 3; i++) {
		int o = i * 3;
		s += sin(terrain_region_coef[o] * w.x + terrain_region_coef[o + 1] * w.y + terrain_region_coef[o + 2]);
	}
	return s / 3.0;
}

float terrain_highland_mask(vec2 w, float r) {
	float near = smoothstep(terrain_highland.z, terrain_highland.w, r);
	if (near <= 0.0) {
		return 0.0;
	}
	return smoothstep(terrain_highland.x, terrain_highland.y, terrain_region_field(w, 0)) * near;
}

float terrain_mountain_mask(vec2 w, float r) {
	float near = smoothstep(terrain_mountain.z, terrain_mountain.w, r);
	if (near <= 0.0) {
		return 0.0;
	}
	return smoothstep(terrain_mountain.x, terrain_mountain.y, terrain_region_field(w, 3)) * near;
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

// Abstand (m) zum nächsten Flussufer (negativ im Fluss) an der lokalen Position; 1e9 in der
// Ebnung um den Start und in den Bergen (dort enden die Flussarme). Wie Terrain.river_distance().
float terrain_river_edge_at(vec2 lp) {
	vec2 w = lp + world_origin;
	float r = length(w);
	if (r <= terrain_flat.y || terrain_mountain_mask(w, r) > 0.02) {
		return 1e9;
	}
	float best = 1e9;
	for (int f = 0; f < 2; f++) {
		int c = f * 11;
		float dx = terrain_river_coef[c];
		float dz = terrain_river_coef[c + 1];
		float u = dx * w.x + dz * w.y;
		float v = -dz * w.x + dx * w.y;
		float a1 = terrain_river_coef[c + 4] * u + terrain_river_coef[c + 5];
		float a2 = terrain_river_coef[c + 7] * u + terrain_river_coef[c + 8];
		float vm = v - terrain_river_coef[c + 3] * sin(a1) - terrain_river_coef[c + 6] * sin(a2);
		float dv = terrain_river_coef[c + 3] * terrain_river_coef[c + 4] * cos(a1)
			+ terrain_river_coef[c + 6] * terrain_river_coef[c + 7] * cos(a2);
		float period = terrain_river_coef[c + 2];
		float dist = abs(mod(vm + period * 0.5, period) - period * 0.5) / sqrt(1.0 + dv * dv);
		float half_w = 0.5 * mix(terrain_river_shape.x, terrain_river_shape.y,
			0.5 + 0.5 * sin(terrain_river_coef[c + 9] * u + terrain_river_coef[c + 10]));
		best = min(best, dist - half_w);
	}
	return best;
}

// Anteil Flussbett (0 … 1) an der lokalen Position, in den Bergen 0 (dort enden die Flussarme).
float terrain_river_at(vec2 lp) {
	if (terrain_enabled < 0.5) {
		return 0.0;
	}
	vec2 w = lp + world_origin;
	float r = length(w);
	if (r <= terrain_flat.x) {
		return 0.0;
	}
	return terrain_channel(w) * (1.0 - terrain_mountain_mask(w, r));
}

// Geländehöhe (m) an der lokalen Position lp (x, z).
float terrain_height(vec2 lp) {
	if (terrain_enabled < 0.5) {
		return 0.0;
	}
	vec2 w = lp + world_origin;
	float r = length(w);
	if (r <= terrain_flat.x) {
		return 0.0;
	}
	float d = terrain_detail_at(lp);
	float base = terrain_hill_offset + terrain_hills(w) + d;
	float mnt = terrain_mountain_mask(w, r);
	float hl = terrain_highland_mask(w, r);
	float channel = terrain_channel(w) * (1.0 - mnt);
	base = mix(base, terrain_river_bed, channel);
	float lift = hl * terrain_lifts.x;
	if (mnt > 0.0) {
		lift += mnt * (terrain_lifts.y + terrain_lifts.z * terrain_ridges(w));
	}
	base += lift * (1.0 - channel);
	float zone = smoothstep(terrain_mesa_zone.x, terrain_mesa_zone.y, r) * hl * (1.0 - mnt);
	if (zone > 0.0) {
		float s = terrain_mesa_field(w) + terrain_mesa_warp * d;
		float th = terrain_mesa_shape.x;
		float lo = th - terrain_mesa_shape.z;
		if (s > lo) {
			float main_m = smoothstep(th, th + terrain_mesa_shape.y, s);
			float talus = smoothstep(lo, th + terrain_mesa_shape.y, s);
			float m = (1.0 - terrain_mesa_shape.w) * main_m + terrain_mesa_shape.w * talus;
			float hw = 0.5 + 0.5 * sin(terrain_mesa_height_coef[0] * w.x
				+ terrain_mesa_height_coef[1] * w.y + terrain_mesa_height_coef[2]);
			base += m * mix(terrain_mesa_heights.x, terrain_mesa_heights.y, hw) * zone * (1.0 - channel);
		}
	}
	return base * smoothstep(terrain_flat.x, terrain_flat.y, r);
}
