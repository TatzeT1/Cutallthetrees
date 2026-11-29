// Atmosphäre aus dem Weltraum (M3): Hülle über dem Boden, leuchtet nur bei streifendem
// Blick (Saum über dem Erdrand). Additiv, unbeleuchtet, ohne Nebel.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
uniform vec3 glow_color : source_color = vec3(0.35, 0.6, 1.0);
uniform float intensity = 0.0;
uniform float shell_height = 70000.0;
uniform float earth_radius = 6371000.0;
varying vec3 world_pos;
varying vec3 world_normal;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dd = length(wp.xz);
	wp.y += shell_height - dd * dd / (2.0 * earth_radius);
	world_pos = wp;
	world_normal = normalize(vec3(wp.x / earth_radius, 1.0, wp.z / earth_radius));
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wp, 1.0)).xyz;
}
void fragment() {
	vec3 v = normalize(CAMERA_POSITION_WORLD - world_pos);
	float g = 1.0 - abs(dot(world_normal, v));
	ALBEDO = glow_color * intensity * pow(g, 7.0) * 0.85;
}
