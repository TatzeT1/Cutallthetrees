// Toon-/Cel-Shading (M5 Schritt 1): Sonnenlicht in zwei weichen Stufen (Licht/Schatten),
// der Schatten ist kühl violett getönt statt grau ([Palette.SHADOW_TINT]); dazu ein schmaler
// Lichtsaum an sonnigen Kanten. Das Umgebungslicht (Himmel) kommt wie gewohnt dazu.
// Einbinden mit #include "res://src/world/shaders/toon_light.gdshaderinc" in spatial-Shader
// ohne eigene light()-Funktion. Uniforms setzt ForestRenderer bzw. AssetMeshes aus Palette.
// Linearer Faktor (kein sRGB-Farbwert): Farbton des Sonnenlichts im Schatten.
uniform vec3 toon_shadow_tint = vec3(0.62, 0.6, 0.92);
// Anteil des Sonnenlichts, der im Schatten bleibt (über den Farbton gelegt).
uniform float toon_shadow_level = 0.45;
// Helligkeit der Lichtseite (Lambert gäbe auf dem Boden bei 45° Sonne ~0,7).
uniform float toon_lit = 0.55;
// Breite des Übergangs Licht/Schatten (in N·L).
uniform float toon_softness = 0.08;
// Stärke des Lichtsaums (0 = aus).
uniform float toon_rim = 0.18;

#ifdef TOON_TRANSLUCENT
// Durchlicht (Laub, Gras; Stylized-AAA): der einbindende Shader deklariert `varying float v_trans`
// (Anteil, 0 = aus) vor dem Include. Sonne hinter dem Blatt und Blick gegen die Sonne lassen es
// warm grüngelb aufleuchten.
uniform vec3 trans_tint = vec3(1.25, 1.3, 0.55);
#endif

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Lampen in Innenräumen (Playtest-Runde 2, Paket W): weiches Lambert mit Abfall, ohne
	// Schattenstufe (die gälte sonst bis zur Reichweitengrenze und zeichnete eine harte Kugel).
	if (!LIGHT_IS_DIRECTIONAL) {
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * ATTENUATION * clamp(ndl * 0.6 + 0.4, 0.0, 1.0);
	} else {
		// Leicht „umwickelt“: die Lichtgrenze liegt etwas hinter der Kante (weiche Cartoon-Formen).
		float lit = smoothstep(-0.05, -0.05 + toon_softness, ndl) * ATTENUATION;
		vec3 shade = toon_shadow_tint * toon_shadow_level * toon_lit;
		vec3 band = mix(shade, vec3(toon_lit), lit);
		float rim = pow(clamp(1.0 - dot(NORMAL, VIEW), 0.0, 1.0), 4.0) * lit * toon_rim;
		DIFFUSE_LIGHT += LIGHT_COLOR / PI * (band + vec3(rim));
#ifdef TOON_TRANSLUCENT
		if (v_trans > 0.001) {
			float back = pow(clamp(dot(-VIEW, LIGHT), 0.0, 1.0), 3.0);
			float t = max(-ndl, 0.0);
			DIFFUSE_LIGHT += LIGHT_COLOR / PI * ALBEDO * trans_tint * v_trans * ATTENUATION * (t * 0.5 + back * (0.35 + t));
		}
#endif
	}
}
