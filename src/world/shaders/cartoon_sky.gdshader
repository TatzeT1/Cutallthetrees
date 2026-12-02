// Cartoon-Himmel (M5 Schritt 1): Farbverlauf oben -> Horizont in weichen Bändern, runde
// Sonne mit Hof, flache Schönwetterwolken über dem Horizont; im Weltraum (space = 1) fast
// schwarz mit Sternen. Farben setzt WorldLook je Stufe aus Palette (kein TIME, damit das
// Umgebungslicht nur bei Änderungen neu berechnet wird).
shader_type sky;

uniform vec3 sky_top : source_color = vec3(0.29, 0.64, 0.95);
uniform vec3 sky_horizon : source_color = vec3(0.78, 0.95, 0.93);
uniform vec3 ground_horizon : source_color = vec3(0.78, 0.95, 0.93);
uniform vec3 ground_bottom : source_color = vec3(0.3, 0.42, 0.3);
uniform float sky_curve = 0.35;
// Farbfaktor über dem Horizont (Forward+-Abgleich, WorldLook.SKY_GRADE); am Horizont 1.
uniform vec3 sky_grade = vec3(1.0);
// 0 = Taghimmel, 1 = Weltraum.
uniform float space = 0.0;
// Deckkraft der Himmelswolken (Tag) 0..1.
uniform float cloud_amount = 1.0;
uniform vec3 cloud_light : source_color = vec3(1.0);
uniform vec3 cloud_shade : source_color = vec3(0.72, 0.77, 0.95);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.8);
// Kimmtiefe (rad, Paket W3): Aus der Höhe liegt der Horizont der Erdkugel so weit unter der
// Waagerechten. Verlauf, Wolken und Sterne beziehen sich auf diesen Horizont; im Weltraum wird
// der helle Saum darüber schmal (Atmosphäre), darüber ist es dunkel.
uniform float horizon_dip = 0.0;

float sk_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float sk_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(sk_hash(i), sk_hash(i + vec2(1.0, 0.0)), u.x),
		mix(sk_hash(i + vec2(0.0, 1.0)), sk_hash(i + vec2(1.0, 1.0)), u.x),
		u.y
	);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	// Höhe über dem (abgesenkten) Horizont.
	float y = sin(asin(clamp(d.y, -1.0, 1.0)) + horizon_dip);
	vec3 col;
	if (y >= 0.0) {
		// Im Weltraum nur ein schmaler Saum über dem Erdrand.
		float band = mix(1.0, 0.07, smoothstep(0.2, 0.9, space));
		float t = pow(clamp(y / band, 0.0, 1.0), sky_curve);
		// Drei weiche Bänder statt eines glatten Verlaufs (Cartoon).
		float tb = t * 0.6 + 0.4 * (smoothstep(0.1, 0.16, t) * 0.33 + smoothstep(0.32, 0.4, t) * 0.33 + smoothstep(0.6, 0.7, t) * 0.34);
		col = mix(sky_horizon, sky_top, tb);
		col *= mix(vec3(1.0), sky_grade, smoothstep(0.0, 0.25, y) * (1.0 - space));
		// Wolken auf einer gedachten Ebene über dem Betrachter, nahe am Horizont flacher.
		if (cloud_amount > 0.001 && y > 0.015) {
			vec2 uv = d.xz / (y + 0.08) * 1.6;
			float n = sk_noise(uv) * 0.6 + sk_noise(uv * 2.1 + 3.7) * 0.28 + sk_noise(uv * 4.3 - 1.2) * 0.12;
			float a = smoothstep(0.6, 0.64, n) * smoothstep(0.015, 0.12, y) * (1.0 - smoothstep(0.55, 0.9, y));
			// Zwei Töne: heller Kern, kühler Rand (Cartoon).
			vec3 cc = mix(cloud_shade, cloud_light, smoothstep(0.66, 0.7, n));
			col = mix(col, cc, a * cloud_amount * (1.0 - space));
		}
	} else {
		float t = pow(clamp(-y * 3.0, 0.0, 1.0), 0.8);
		col = mix(ground_horizon, ground_bottom, t);
	}
	// Sonne: runde Scheibe mit weichem Hof (nur am Taghimmel kräftig).
	if (LIGHT0_ENABLED) {
		float sd = dot(d, LIGHT0_DIRECTION);
		float disc = smoothstep(0.9993, 0.9996, sd);
		float halo = pow(max(sd, 0.0), 180.0) * 0.35 + pow(max(sd, 0.0), 24.0) * 0.12 * (1.0 - space);
		col = mix(col, sun_color * 1.6, disc);
		col += sun_color * halo;
	}
	// Sterne im Weltraum: feste Punkte auf einem Richtungsraster.
	if (space > 0.01 && y > -0.05) {
		vec2 g = vec2(atan(d.z, d.x) * 180.0, asin(clamp(y, -1.0, 1.0)) * 180.0);
		vec2 cell = floor(g);
		float h = sk_hash(cell);
		vec2 o = vec2(sk_hash(cell + 7.1), sk_hash(cell + 3.3)) * 0.6 + 0.2;
		float star = step(0.985, h) * (1.0 - smoothstep(0.05, 0.16, length(fract(g) - o)));
		col += vec3(0.9, 0.95, 1.0) * star * space * (0.5 + 0.5 * sk_hash(cell + 1.9));
	}
	COLOR = col;
}
