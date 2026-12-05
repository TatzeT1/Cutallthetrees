shader_type canvas_item;
render_mode blend_premul_alpha;
// Teleporter-Warp (Basis-Umbau B14): Tunnel aus Ringen und Lichtstreifen. `cover` blendet den
// Tunnel ein (0..1), `reveal` baut beim Ankommen die Szene darunter auf (0 = nur Tunnel,
// 1 = nur Szene): Zellen lösen sich von der Mitte nach außen auf, an der Kante glüht ein Rand.

uniform float cover : hint_range(0.0, 1.0) = 0.0;
uniform float warp_t = 0.0;
uniform float reveal : hint_range(0.0, 1.0) = 0.0;
uniform vec3 color_bg : source_color = vec3(0.02, 0.05, 0.11);
uniform vec3 color_mid : source_color = vec3(0.1, 0.45, 0.9);
uniform vec3 color_hot : source_color = vec3(0.7, 0.95, 1.0);
uniform vec2 cells = vec2(32.0, 18.0);

float hash11(float n) {
	return fract(sin(n * 12.9898) * 43758.5453);
}

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	float aspect = 1.7777778;
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0);
	float r = length(p);
	float ang = atan(p.y, p.x);
	float depth = 0.35 / (r + 0.04);
	// Ringe, die auf den Betrachter zulaufen.
	float flow = depth - warp_t * 2.4;
	float rings = pow(abs(sin(flow * 3.0)), 14.0);
	// Lichtstreifen: Sektoren mit eigener Geschwindigkeit und Länge.
	float sectors = 48.0;
	float sec = floor((ang / TAU + 0.5) * sectors);
	float sh = hash11(sec + 1.0);
	float spd = 1.2 + sh * 2.2;
	float head = fract(depth * 0.35 - warp_t * spd * 0.35 + sh * 7.0);
	float across = abs(fract((ang / TAU + 0.5) * sectors) - 0.5);
	float streak = smoothstep(0.18, 0.0, across) * smoothstep(0.55, 1.0, head) * (0.4 + sh);
	float glow = exp(-r * 4.5);
	float twist = 0.5 + 0.5 * sin(ang * 3.0 + warp_t * 1.7 + depth);
	vec3 col = color_bg + color_mid * (0.25 * twist + 0.5 * rings) * smoothstep(0.0, 0.5, r + 0.1);
	col += color_hot * (streak * 0.9 + glow * 0.8 + rings * glow * 0.6);
	float vig = smoothstep(1.1, 0.3, r);
	col *= 0.75 + 0.25 * vig;
	// Materialisieren: Zellraster, von der Mitte nach außen aufgelöst.
	vec2 cell = floor(UV * cells);
	float thr = clamp(r * 1.15 + (hash21(cell) - 0.5) * 0.35, 0.0, 1.0);
	float edge = reveal * 1.5 - 0.25;
	float gone = step(thr, edge);
	float rim = smoothstep(0.1, 0.0, abs(thr - edge)) * step(0.001, reveal) * step(reveal, 0.999);
	col += color_hot * rim * 0.7;
	float a = cover * (1.0 - gone);
	a = max(a, rim * cover);
	COLOR = vec4(col * a, a);
}
