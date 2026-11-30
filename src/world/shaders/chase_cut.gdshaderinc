// Sichtschneise der Verfolgerkamera (Playtest-Runde 2, Paket A): Bäume zwischen Kamera und
// eigenem Fahrzeug werden in einem Kegel um die Sichtlinie ausgespart (weich gedithert), damit
// das Fahrzeug im Wald sichtbar bleibt. Die globalen Werte setzt PlayerRig jedes Bild
// (Weltkoordinaten): chase_eye.xyz = Kamera, chase_eye.w = Radius am Fahrzeug (0 = aus),
// chase_target.xyz = Fahrzeugmitte. Deklariert in project.godot [shader_globals].
global uniform vec4 chase_eye;
global uniform vec4 chase_target;

bool chase_cut(vec3 view_vertex, mat4 inv_view, vec2 fragcoord) {
	if (chase_eye.w <= 0.0) {
		return false;
	}
	vec3 wp = (inv_view * vec4(view_vertex, 1.0)).xyz;
	vec3 a = chase_eye.xyz;
	vec3 ab = chase_target.xyz - a;
	float t = dot(wp - a, ab) / max(dot(ab, ab), 1e-4);
	if (t <= 0.0 || t >= 1.0) {
		return false;
	}
	float r = chase_eye.w * mix(0.4, 1.0, t);
	float d = length(wp - (a + ab * t));
	float edge = clamp((r - d) / (0.3 * r), 0.0, 1.0);
	float ign = fract(52.9829189 * fract(dot(fragcoord, vec2(0.06711056, 0.00583715))));
	return edge > ign;
}
