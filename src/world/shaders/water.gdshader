// Seen und Flussarme (M5.5 Teil 2, Konzept 6.4): eine flache Scheibe auf dem Wasserspiegel,
// die der Kamera folgt (WaterSurface). Toon-Look: zwei Blautöne nach der Wassertiefe – die
// Tiefe rechnet der Shader aus der Höhenfunktion (terrain.gdshaderinc), keine Tiefentextur
// nötig (Compatibility-Renderer) –, weißer Schaumrand am Ufer, langsame Wellenlinien und im
// flachen Blickwinkel die Himmelsfarbe. Je trockener die Welt (WorldMood), desto brauner.
shader_type spatial;
render_mode specular_disabled;

#include "res://src/world/shaders/toon_light.gdshaderinc"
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

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (ribbon < 0.5) {
		wp.y = terrain_water_level;
	}
	v_level = wp.y;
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
	// Zwei Blautöne mit klarer Kante, dazwischen ein schmaler mittlerer Ton.
	vec3 c = mix(col_shallow, col_deep, smoothstep(1.1 - w, 1.1 + w, depth));
	c = mix(c, mix(col_shallow, col_deep, 0.5), (smoothstep(0.55 - w, 0.55 + w, depth) - smoothstep(1.1 - w, 1.1 + w, depth)) * 0.8);
	// Wellenlinien (lokale Koordinaten, langsam treibend), nur aus der Nähe.
	vec2 lp = world_pos.xz;
	float wv = 1.0 - smoothstep(60.0, 220.0, cam_d);
	if (wv > 0.001) {
		float n = w_noise(lp / 7.0 + vec2(TIME * 0.05, 0.0));
		float band = fract((lp.x * 0.6 + lp.y * 0.8) / 4.5 + n * 1.6 + TIME * 0.08);
		float line = smoothstep(0.0, 0.06, band) * (1.0 - smoothstep(0.1, 0.18, band));
		line *= smoothstep(0.45, 0.6, w_noise(lp / 11.0 - vec2(0.0, TIME * 0.03)));
		c = mix(c, col_foam, line * 0.45 * wv);
	}
	if (ribbon > 0.5) {
		// Fließende Schaumstreifen bachab, kräftiger in Stromschnellen und unter den Becken.
		float fl = UV.y - TIME * 0.55;
		float n2 = w_noise(vec2(UV.x * 5.0, fl * 1.4));
		float streak = smoothstep(0.55, 0.75, n2) * (1.0 - smoothstep(60.0, 260.0, cam_d));
		float n3 = w_noise(vec2(UV.x * 11.0 + 3.1, (UV.y - TIME * 0.8) * 3.0));
		streak = max(streak, smoothstep(0.62, 0.8, n3) * (1.0 - smoothstep(20.0, 90.0, cam_d)) * 0.8);
		c = mix(c, col_foam, clamp(streak * (0.55 + COLOR.r * 0.45) + COLOR.r * 0.35, 0.0, 0.92));
	}
	// Schaumrand am Ufer (mindestens ein paar Bildpunkte breit, sonst ausgeblendet).
	float foam = 1.0 - smoothstep(0.04, 0.11, depth);
	foam = max(foam, (1.0 - smoothstep(0.14, 0.2, depth)) * step(0.55, w_noise(lp / 2.5 + TIME * 0.1)));
	c = mix(c, col_foam, foam * 0.9 * (1.0 - smoothstep(0.3, 1.5, px)));
	// Himmel im flachen Blickwinkel.
	float graze = pow(1.0 - clamp(dot(normalize(VIEW), NORMAL), 0.0, 1.0), 4.0);
	c = mix(c, col_sky, graze * 0.55);
	c = mix(c, col_mud, mud * 0.55);
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
