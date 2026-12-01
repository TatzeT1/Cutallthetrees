// Wolkenschicht (M5 Schritt 1): gekrümmte Hülle in cloud_height über dem Boden, nur aus der
// Höhe sichtbar (ForestRenderer blendet sie mit intensity ein). Cartoon-Look: klare Kanten,
// zwei Töne (Sonnenseite weiß, Schattenseite kühl), dünner dunklerer Rand.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;

#include "res://src/world/shaders/clouds.gdshaderinc"

uniform float intensity = 0.0;
uniform float cloud_height = 2600.0;
uniform float earth_radius = 6371000.0;
uniform vec3 cloud_light : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.72, 0.77, 0.95);
uniform vec3 limb_color : source_color = vec3(0.55, 0.8, 1.0);
// Sonnenrichtung (zur Sonne hin, Welt), waagerechter Anteil verschiebt die Schattenseite.
uniform vec3 sun_dir = vec3(0.35, 0.7, 0.6);

varying vec3 world_pos;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// Erdkrümmung um die Kamera (die Welt ist frei begehbar, M5.5).
	float dd = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	wp.y += cloud_height - dd * dd / (2.0 * earth_radius);
	world_pos = wp;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz + world_origin;
	float cam_d = length(VERTEX);
	float px_ang = length(fwidth(VERTEX / cam_d));
	float px = max(cam_d * px_ang / max(abs(dot(VERTEX / cam_d, NORMAL)), 0.05), 1.0);
	float d = cloud_field(p, px);
	// Kante etwa 1,5 Bildpunkte breit (klar, aber ohne Treppen).
	float edge_w = clamp(fwidth(d) * 0.8, 0.002, 0.2);
	float a = smoothstep(0.5 - edge_w, 0.5 + edge_w, d);
	if (a < 0.003) {
		discard;
	}
	// Schattenseite: Dichte versetzt zur Sonne vergleichen (dichter zur Sonne = Schatten).
	vec2 off = normalize(sun_dir.xz + vec2(1e-4)) * cloud_scale * 0.06;
	float toward = cloud_field(p + off, px);
	float lit = 1.0 - smoothstep(0.02, 0.1, toward - d);
	// Paket W3 (statt flacher weißer Flächen): dicker Kern hell, dünner Rand kühl und
	// durchscheinend – so wirken die Wolken aus der Höhe wie Ballen, nicht wie Schneefelder.
	float core = smoothstep(0.5, 0.74, d);
	vec3 col = mix(cloud_shade, cloud_light, lit * (0.4 + 0.6 * core));
	float rim = 1.0 - smoothstep(0.5 + edge_w, 0.5 + edge_w * 4.0 + 0.02, d);
	col = mix(col, cloud_shade * 0.92, rim * 0.5);
	// Am Erdrand (streifender Blick) im Atmosphären-Dunst.
	vec3 v = normalize(CAMERA_POSITION_WORLD - world_pos);
	vec2 rel = world_pos.xz - CAMERA_POSITION_WORLD.xz;
	vec3 n = normalize(vec3(rel.x / earth_radius, 1.0, rel.y / earth_radius));
	float graze = pow(1.0 - clamp(abs(dot(n, v)), 0.0, 1.0), 4.0);
	col = mix(col, limb_color, graze * 0.6);
	ALBEDO = col;
	ALPHA = a * intensity * mix(0.95, 0.5, graze) * mix(0.62, 1.0, core);
}
