// Wind der Bäume und Farbvariation je Baum (M3 Teil C, Stylized-AAA 2026-12-05). Wird über
// AssetMeshes.WIND_CODE in Laub-, Rinden- und Baked-Shader eingebunden (Beschreibung dort).
// Grafik-Stufe (0 Niedrig, 1 Mittel, 2 Hoch; project.godot [shader_globals]). Niedrig: Wind wie
// vor der Stylized-AAA-Runde; Mittel: Böen laufen als Wellenfront durch den Wald; Hoch: dazu
// stärkeres Blattzittern und Farbvariation je Baum.
global uniform float gfx_quality;
uniform float sway = 0.0;
uniform float sway_height = 12.0;
// Zufallswert 0..1 je Baum aus der Weltposition (Farbvariation, Phase).
float tree_hash(vec3 origin) {
	return fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
}
// Farbfaktor je Baum (leichte Abweichung von Ton und Helligkeit); 1 = aus (Niedrig).
vec3 tree_variation(vec3 origin) {
	if (gfx_quality < 0.5) {
		return vec3(1.0);
	}
	float h1 = tree_hash(origin);
	float h2 = tree_hash(origin + vec3(31.7, 0.0, 11.3));
	return mix(vec3(1.1, 1.0, 0.8), vec3(0.9, 1.04, 1.08), h1) * (0.9 + 0.2 * h2);
}
vec3 wind_offset(vec3 v, mat4 model) {
	if (sway < 0.0) {
		float top = 0.83 * sway_height;
		float k = clamp((top - v.y) / top, 0.0, 1.0) * -sway;
		float hp = dot(model[3].xz, vec2(0.21, 0.17));
		return vec3(sin(TIME * 0.45 + hp), 0.004 * sin(TIME * 1.1 + hp), 0.4 * cos(TIME * 0.31 + hp)) * k;
	}
	if (sway <= 0.0) {
		return vec3(0.0);
	}
	vec3 origin = model[3].xyz;
	float h = clamp(v.y / sway_height, 0.0, 1.6);
	float k = h * h;
	float ph = dot(origin.xz, vec2(0.13, 0.087));
	float t = TIME;
	float gx = sin(t * 1.25 + ph) + 0.35 * sin(t * 2.9 + ph * 1.7);
	vec2 gust = vec2(gx, 0.55 * cos(t * 1.05 + ph * 0.8));
	float flutter = sin(t * 7.0 + dot(v, vec3(2.1, 1.3, 1.7))) * 0.08;
	if (gfx_quality > 0.5) {
		// Böen: eine Wellenfront (ca. 180 m lang, wandert mit dem Wind, wie im Gras), die alle
		// Bäume nacheinander erfasst; je Baum bleibt der Phasenversatz erhalten.
		vec2 wd = vec2(0.87, 0.5);
		float wave = dot(origin.xz, wd) * 0.035 - t * 0.9;
		float front = smoothstep(-0.2, 0.9, sin(wave) * 0.6 + sin(wave * 2.3 + 1.7) * 0.4);
		gust = gust * (0.7 + 0.6 * front) + wd * front * 0.9;
		flutter *= (0.5 + front) * (gfx_quality > 1.5 ? 1.0 : 0.6);
	}
	return vec3(gust.x + flutter, 0.0, gust.y + flutter) * sway * k;
}
