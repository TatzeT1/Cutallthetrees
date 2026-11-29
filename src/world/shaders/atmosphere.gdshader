// Atmosphäre aus dem Weltraum (M3, Cartoon-Look M5): Hülle über dem Boden, leuchtet bei
// streifendem Blick als breiter Saum über dem Erdrand – innen hell-türkis, außen tiefblau.
// Additiv, unbeleuchtet, ohne Nebel. Farben aus Palette (ATMO_INNER/ATMO_OUTER).
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform vec3 glow_color : source_color = vec3(0.18, 0.46, 1.0);
uniform vec3 glow_inner : source_color = vec3(0.55, 0.9, 1.0);
uniform float intensity = 0.0;
uniform float shell_height = 70000.0;
uniform float earth_radius = 6371000.0;
varying vec3 world_pos;
varying vec3 world_normal;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec2 rel = wp.xz - CAMERA_POSITION_WORLD.xz;
	float dd = length(rel);
	wp.y += shell_height - dd * dd / (2.0 * earth_radius);
	world_pos = wp;
	world_normal = normalize(vec3(rel.x / earth_radius, 1.0, rel.y / earth_radius));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - world_pos);
	float g = 1.0 - abs(dot(world_normal, v));
	float outer = pow(g, 3.5);
	float inner = pow(g, 12.0);
	vec3 col = glow_color * outer * 0.75 + glow_inner * inner * 0.9;
	ALBEDO = col * intensity;
}
