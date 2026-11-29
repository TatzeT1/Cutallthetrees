// Cartoon-Wolken (M5 Schritt 1): eine Dichtefunktion für die Wolkenschicht
// (clouds.gdshader) und den Wolkenschatten auf dem Boden (forest_ground.gdshader), damit
// beide genau übereinanderliegen. Die Wolken meiden das Rodungsland (über gerodeter Fläche
// verdunstet weniger; dient vor allem der Lesbarkeit der Rodung aus der Höhe).
uniform float cloud_cover = 0.0;
uniform float cloud_scale = 26000.0;
uniform vec2 cloud_wind = vec2(9.0, 4.0);
// Rodungsradius (m), um den herum die Wolken ausdünnen.
uniform float cloud_clear_radius = 0.0;
#ifndef WORLD_ORIGIN_DEFINED
#define WORLD_ORIGIN_DEFINED
// Gleitender Render-Ursprung (M5.5): Weltkoordinate = lokale Koordinate + world_origin.
uniform vec2 world_origin = vec2(0.0);
#endif

float cl_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float cl_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = cl_hash(i);
	float b = cl_hash(i + vec2(1.0, 0.0));
	float c = cl_hash(i + vec2(0.0, 1.0));
	float d = cl_hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

// Wolkendichte 0..1 am Bodenpunkt p (m); px = Meter je Bildpunkt (feine Oktaven blenden aus).
// > 0,5 = Wolke. Runde, „puffige“ Formen: wenige Oktaven, die gröbste dominiert.
float cloud_field(vec2 p, float px) {
	vec2 q = (p + cloud_wind * TIME) / cloud_scale;
	float n = cl_noise(q) * 0.56;
	n += cl_noise(q * 2.03 + 5.2) * 0.26;
	float f3 = 1.0 - smoothstep(0.1, 0.4, px / (cloud_scale / 4.1));
	n += mix(0.5, cl_noise(q * 4.1 - 2.7), f3) * 0.12;
	float f4 = 1.0 - smoothstep(0.1, 0.4, px / (cloud_scale / 8.3));
	n += mix(0.5, cl_noise(q * 8.3 + 9.1), f4) * 0.06;
	// Wolkenfelder (sechsfache Zellgröße): mal dicht, mal klar – aus dem Orbit Wolkenbänder
	// statt gleichmäßiger Tupfen.
	float systems = cl_noise(q / 6.0 + 17.3) * 0.7 + cl_noise(q / 2.5 - 4.1) * 0.3;
	n += (systems - 0.5) * 0.55;
	// Bedeckung: höhere cover-Werte senken die Schwelle.
	float d = n - (0.78 - cloud_cover * 0.36) + 0.5;
	// Über dem Rodungsland und in der Mitte dünner.
	if (cloud_clear_radius > 0.0) {
		float r = length(p) / cloud_clear_radius;
		d -= (1.0 - smoothstep(0.8, 1.6, r)) * 0.22;
	}
	return d;
}
