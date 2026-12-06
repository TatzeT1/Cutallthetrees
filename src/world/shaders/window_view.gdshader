// Fenster mit Aussicht (Basis-Räume): ein Panorama „im Unendlichen“. Das Bild hängt nicht an der
// Scheibe, sondern an der Blickrichtung (Yaw/Pitch ab der Außennormale des Fensters); bei Kopf-
// bewegungen wandert die Aussicht daher wie ein fernes Bild (Tiefe), ohne Geometrie dahinter.
// Drei Bilder (Morgen, Gewitter, Abend) werden nach den Gewichten überblendet.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque, shadows_disabled;

uniform sampler2D tex_morning : source_color, filter_linear, repeat_disable;
uniform sampler2D tex_storm : source_color, filter_linear, repeat_disable;
uniform sampler2D tex_evening : source_color, filter_linear, repeat_disable;
uniform vec3 weights = vec3(1.0, 0.0, 0.0);
uniform float brightness = 1.0;
// Blickrichtung nach draußen (Yaw, rad; atan(x, z) der Außennormale).
uniform float out_yaw = 0.0;
// Sichtfeld des Bildes (rad) und Höhenwinkel der Bildmitte.
uniform float hfov = 2.0;
uniform float vfov = 0.86;
uniform float pitch0 = -0.06;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 d = normalize(wpos - CAMERA_POSITION_WORLD);
	float yaw = atan(d.x, d.z) - out_yaw;
	yaw = mod(yaw + 3.14159265, 6.2831853) - 3.14159265;
	float pitch = asin(clamp(d.y, -1.0, 1.0));
	vec2 uv = vec2(0.5 + yaw / hfov, 0.5 - (pitch - pitch0) / vfov);
	uv = clamp(uv, vec2(0.002), vec2(0.998));
	vec3 c = texture(tex_morning, uv).rgb * weights.x
		+ texture(tex_storm, uv).rgb * weights.y
		+ texture(tex_evening, uv).rgb * weights.z;
	ALBEDO = c * brightness;
}
