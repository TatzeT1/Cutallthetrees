// Gemeinsamer Körper der Wasser-Shader (Grafik-Runde 2026-12-05, Stylized-AAA): Seen, Flussarme
// und Wasserbänder. water.gdshader (Niedrig/Mittel, deckend, ohne Tiefen- und Bildschirmtextur)
// und water_high.gdshader (Hoch: Vertex-Wellen, Tiefentextur, Refraktion) binden diese Datei ein;
// nur Hoch definiert WATER_HIGH. Die Form bleibt Cartoon (klare Töne, weicher Schaum), dazu
// - Wellen: Summe weniger gerichteter Wellen mit scharfen Kämmen (Hoch: auch als Vertex-Hub),
//   Normalen aus der Steigung, dazu feine Kräuselung (ab Mittel),
// - Fresnel: Himmelsfarbe aus den globalen Parametern gfx_sky_horizon / gfx_sky_top, Wolken-
//   flecken ab Mittel; Sonnenglitzern in light() (harter Kern plus weicher Hof),
// - Tiefenfarbe aus der Höhenfunktion (Rückfall, überall) – Hoch zusätzlich aus der Szenentiefe
//   (Kontaktschaum an Steinen und Stümpfen, Refraktion des Grundes),
// - weicher, wandernder Uferschaum,
// - Weltstimmung (mud = WorldMood.ground_state): trüber, brauner, weniger Glanz, ruhigeres Wasser.
// Fließrichtung beim Flussband (ribbon): UV.y wächst bachab.

#include "res://src/world/shaders/terrain.gdshaderinc"

uniform vec3 col_shallow : source_color = vec3(0.25, 0.82, 0.86);
uniform vec3 col_deep : source_color = vec3(0.1, 0.48, 0.86);
uniform vec3 col_foam : source_color = vec3(0.93, 0.99, 1.0);
uniform vec3 col_mud : source_color = vec3(0.6, 0.5, 0.28);
uniform vec3 col_sky : source_color = vec3(0.55, 0.9, 1.0);
// 0 = klar, 1 = Schlamm (WorldMood.ground_state).
uniform float mud = 0.0;
uniform float earth_radius = 6371000.0;
// Wasserband des Nebenflusses (Paket W2, JungleWater): Spiegel aus der Netzhöhe statt der
// flachen Scheibe; UV.y wächst bachab (2,5 m = 1), COLOR.r = Schaum (Stromschnellen, Becken).
uniform float ribbon = 0.0;
// Toon-Licht (Palette, wie toon_light.gdshaderinc).
uniform vec3 toon_shadow_tint = vec3(0.62, 0.6, 0.92);
uniform float toon_shadow_level = 0.45;
uniform float toon_lit = 0.55;
uniform float toon_softness = 0.08;
uniform float toon_rim = 0.18;

// Grafik-Stufe (0 Niedrig, 1 Mittel, 2 Hoch) und Himmelsfarben (linear), von WorldLook gesetzt.
global uniform float gfx_quality;
global uniform vec3 gfx_sky_horizon;
global uniform vec3 gfx_sky_top;

#ifdef WATER_HIGH
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
#endif

varying vec3 world_pos;
varying float v_level;

float w_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float w_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(w_hash(i), w_hash(i + vec2(1.0, 0.0)), u.x),
		mix(w_hash(i + vec2(0.0, 1.0)), w_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Wert und Ableitung (x, y) des Wertrauschens.
vec3 w_noised(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	float a = w_hash(i);
	float b = w_hash(i + vec2(1.0, 0.0));
	float c = w_hash(i + vec2(0.0, 1.0));
	float d = w_hash(i + vec2(1.0, 1.0));
	return vec3(a + (b - a) * u.x + (c - a) * u.y + (a - b - c + d) * u.x * u.y,
		du * (vec2(b - a, c - a) + (a - b - c + d) * u.yx));
}

// Eine Welle mit scharfem Kamm (exp(sin)): Höhe in h, Steigung in g.
void w_add(inout float h, inout vec2 g, vec2 p, float t, vec2 d, float len, float amp, float spd) {
	float k = 6.2831853 / len;
	float ph = dot(d, p) * k + t * spd;
	float e = exp(sin(ph) - 1.0);
	h += amp * (e - 0.47);
	g += d * (amp * k * e * cos(ph));
}

// Wellensumme an der Weltposition p (xz) zur Zeit t: Höhe (m) und Steigung.
float w_waves(vec2 p, float t, out vec2 g) {
	float h = 0.0;
	g = vec2(0.0);
	w_add(h, g, p, t, vec2(0.8, 0.6), 27.0, 0.17, 1.05);
	w_add(h, g, p, t, vec2(-0.5, 0.866), 15.0, 0.085, 1.3);
	w_add(h, g, p, t, vec2(0.2, -0.98), 8.6, 0.045, 1.6);
	w_add(h, g, p, t, vec2(-0.95, -0.31), 4.9, 0.022, 1.9);
	return h;
}

// Himmelsfarbe in Richtung r (Welt); Wolkenflecken ab Mittel.
vec3 w_sky(vec3 r, float t, float clouds) {
	float y = clamp(r.y, 0.0, 1.0);
	vec3 c = mix(gfx_sky_horizon, gfx_sky_top, pow(y, 0.45));
	if (clouds > 0.5) {
		vec2 cp = r.xz / (r.y + 0.14) * 1.2 + vec2(t * 0.012, 0.0);
		float n = w_noise(cp * 1.4) * 0.62 + w_noise(cp * 3.3 + 7.1) * 0.38;
		float cl = smoothstep(0.52, 0.74, n) * smoothstep(0.03, 0.3, r.y);
		c = mix(c, gfx_sky_horizon * 1.45 + vec3(0.04), cl * 0.55);
	}
	return c;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (ribbon < 0.5) {
		wp.y = terrain_water_level;
	}
	v_level = wp.y;
#ifdef WATER_HIGH
	if (ribbon < 0.5) {
		// Echte Wellen: der Hub verschwindet mit der Entfernung (Aliasing) und im Schlamm.
		float dd0 = length(wp.xz - CAMERA_POSITION_WORLD.xz);
		vec2 g0;
		float hh = w_waves(wp.xz + world_origin, TIME, g0);
		wp.y += hh * (1.0 - smoothstep(120.0, 600.0, dd0)) * (1.0 - mud * 0.45);
	}
#endif
	float dd = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	wp.y -= dd * dd / (2.0 * earth_radius);
	world_pos = wp;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}

void fragment() {
	float depth = v_level - terrain_height(world_pos.xz);
	if (depth < 0.0) {
		discard;
	}
	float cam_d = length(VERTEX);
	float px = max(cam_d * length(fwidth(VERTEX / cam_d)) / max(abs(dot(VERTEX / cam_d, NORMAL)), 0.05), 1e-3);
	float w = clamp(px * 0.6, 0.02, 2.0);
	float q = gfx_quality;
	vec2 lp = world_pos.xz;
	vec2 wpos = lp + world_origin;
	float calm = 1.0 - mud * 0.45;

	// --- Normale: Wellen, Kräuselung, Fließrichtung ---
	vec3 n0 = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	vec2 g;
	float wfade = 1.0 / (1.0 + cam_d / 90.0);
	vec2 gt = vec2(0.0);
	if (ribbon < 0.5) {
		// Niedrig: keine Wellensumme (spart Rechenzeit), nur der alte Pfad mit Wellenlinien.
		if (q > 0.5) {
			w_waves(wpos, TIME, g);
			gt = g * 3.2 * wfade;
		}
	} else {
		// Fließend: Kräuselung entlang UV.y (bachab), Wellen bremsen.
		gt = vec2(0.0);
	}
	if (q > 0.5) {
		vec2 rp;
		vec2 rs;
		if (ribbon < 0.5) {
			rp = wpos;
			rs = vec2(TIME * 0.35, TIME * 0.22);
		} else {
			rp = vec2(UV.x * 3.0, UV.y * 2.5);
			rs = vec2(0.0, -TIME * 1.6);
		}
		vec3 d1 = w_noised(rp / 2.6 + rs * 0.5);
		vec3 d2 = w_noised(rp / 1.15 - rs.yx * 0.7 + 4.3);
		gt += (d1.yz * 0.16 + d2.yz * 0.1) * (1.0 / (1.0 + cam_d / 45.0)) * (ribbon > 0.5 ? 1.8 : 1.0);
	}
	gt *= calm;
	vec3 nw = normalize(n0 + vec3(-gt.x, 0.0, -gt.y));
	NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);

	// --- Tiefe (Rückfall: Höhenfunktion), Hoch: Szenentiefe ---
	float t_abs = 1.0 - exp(-depth * 0.4);
	vec3 body = mix(col_shallow, col_deep, smoothstep(0.0, 1.0, t_abs));
	// Cartoon-Stufe: ein schmaler Ring heller im Flachen.
	body = mix(body, mix(col_shallow, col_deep, 0.35), (smoothstep(0.5 - w, 0.5 + w, depth) - smoothstep(1.1 - w, 1.1 + w, depth)) * 0.35);
	body = mix(body, col_mud, mud * 0.8);
	float contact = 0.0;
	vec3 under = vec3(0.0);
	float opacity = 1.0;
#ifdef WATER_HIGH
	{
		vec2 uv = SCREEN_UV;
		float dz = textureLod(depth_tex, uv, 0.0).r;
		vec4 vp = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, dz, 1.0);
		float scene_z = -vp.z / vp.w;
		float frag_z = -VERTEX.z;
		contact = (1.0 - smoothstep(0.0, 0.22, scene_z - frag_z)) * step(0.0, scene_z - frag_z);
		contact *= (1.0 - smoothstep(0.3, 1.5, px));
		if (ribbon < 0.5) {
			vec2 off = nw.xz * 0.04 * clamp(depth, 0.0, 1.2) / (1.0 + cam_d * 0.015);
			vec2 uv2 = clamp(uv + off, vec2(0.002), vec2(0.998));
			float dz2 = textureLod(depth_tex, uv2, 0.0).r;
			vec4 vp2 = INV_PROJECTION_MATRIX * vec4(uv2 * 2.0 - 1.0, dz2, 1.0);
			if (-vp2.z / vp2.w < frag_z - 0.05) {
				uv2 = uv;
			}
			under = textureLod(screen_tex, uv2, 0.0).rgb;
			under = mix(under, under * mix(vec3(1.0), col_shallow * 1.4, 0.5), 0.6);
			opacity = clamp(1.0 - exp(-depth * 1.5), 0.28, 1.0);
			opacity = mix(opacity, 1.0, clamp(mud * 0.9 + smoothstep(40.0, 300.0, cam_d), 0.0, 1.0));
		}
	}
#endif

	// --- Wellenlinien (Toon-Grafik), nur aus der Nähe ---
	float wv = 1.0 - smoothstep(60.0, 220.0, cam_d);
	if (wv > 0.001 && ribbon < 0.5) {
		float n = w_noise(lp / 7.0 + vec2(TIME * 0.05, 0.0));
		float band = fract((lp.x * 0.6 + lp.y * 0.8) / 4.5 + n * 1.6 + TIME * 0.08);
		float line = smoothstep(0.0, 0.06, band) * (1.0 - smoothstep(0.1, 0.18, band));
		line *= smoothstep(0.45, 0.6, w_noise(lp / 11.0 - vec2(0.0, TIME * 0.03)));
		body = mix(body, col_foam, line * 0.3 * wv * (1.0 - mud * 0.6));
	}
	float foam = 0.0;
	if (ribbon > 0.5) {
		// Fließende Schaumstreifen bachab, kräftiger in Stromschnellen und unter den Becken.
		float fl = UV.y - TIME * 0.55;
		float n2 = w_noise(vec2(UV.x * 5.0, fl * 1.4));
		float streak = smoothstep(0.55, 0.75, n2) * (1.0 - smoothstep(60.0, 260.0, cam_d));
		float n3 = w_noise(vec2(UV.x * 11.0 + 3.1, (UV.y - TIME * 0.8) * 3.0));
		streak = max(streak, smoothstep(0.62, 0.8, n3) * (1.0 - smoothstep(20.0, 90.0, cam_d)) * 0.8);
		foam = clamp(streak * (0.55 + COLOR.r * 0.45) + COLOR.r * 0.35, 0.0, 0.92);
	}
	// --- Uferschaum: weich, läuft ans Ufer und zurück ---
	float nf = w_noise(lp * 0.7 + vec2(TIME * 0.12, -TIME * 0.08));
	float wash = 0.5 + 0.5 * sin(TIME * 0.85 + nf * 6.0 + wpos.x * 0.04);
	float edge = depth - wash * 0.2;
	float sh = (1.0 - smoothstep(0.02, 0.16 + 0.14 * nf, edge)) * (0.55 + 0.45 * smoothstep(0.3, 0.7, w_noise(lp * 1.9 - TIME * 0.05)));
	float thin = 1.0 - smoothstep(0.0, 0.07, depth);
	float shore = max(sh * 0.8, thin);
	shore *= 1.0 - smoothstep(0.3, 1.5, px);
	foam = max(foam, max(shore, contact * 0.8));
	foam *= 1.0 - mud * 0.25;

	// --- Fresnel und Himmelsspiegelung ---
	vec3 vdir = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	float ndv = clamp(dot(nw, vdir), 0.0, 1.0);
	float fres = mix(0.05, 0.55, pow(1.0 - ndv, 4.0)) * (1.0 - mud * 0.65);
	vec3 refl = w_sky(reflect(-vdir, nw), TIME, q > 0.5 ? 1.0 : 0.0);

	vec3 albedo = body * opacity;
	vec3 emit = under * (1.0 - opacity) * (1.0 - fres) + refl * fres * 0.5 + body * opacity * (1.0 - fres) * mix(0.95, 0.3, mud);
	albedo = mix(albedo * (1.0 - fres), mix(col_foam, col_mud, mud * 0.5), foam);
	emit *= 1.0 - foam;
	ALBEDO = albedo;
	EMISSION = emit;
	// Rauheit steuert das Sonnenglitzern (light()): Schaum und Schlamm glänzen nicht.
	ROUGHNESS = clamp(0.12 + foam * 0.8 + mud * 0.7, 0.0, 1.0);
	SPECULAR = 0.0;
#ifdef WATER_HIGH
	ALPHA = 1.0;
#endif
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * clamp(ndl * 0.6 + 0.4, 0.0, 1.0);
	} else {
		float lit = smoothstep(-0.05, -0.05 + toon_softness, ndl) * ATTENUATION;
		vec3 shade = toon_shadow_tint * toon_shadow_level * toon_lit;
		vec3 band = mix(shade, vec3(toon_lit), lit);
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * band;
		// Sonnenglitzern: harter Kern plus weicher Hof, nur im Licht.
		vec3 hv = normalize(LIGHT + VIEW);
		float nh = max(dot(NORMAL, hv), 0.0);
		float core = smoothstep(0.9965, 0.9985, nh);
		float halo = pow(nh, 110.0) * 0.5;
		SPECULAR_LIGHT += LIGHT_COLOR * (core * 1.6 + halo) * (1.0 - ROUGHNESS) * ATTENUATION * step(0.0, ndl);
	}
}
