class_name MapBake
extends RefCounted
## Einmal gerenderte Kartenbilder für die große Karte und die Minimap (M6 Teil 4): Aus Höhenraster,
## Masken, Wasser und Biomen des Geländes ([TerrainMap]) entsteht ein RGBA8-Bild im Comic-Stil
## (Biomfarben, Schummerung aus Nordwesten, Höhenlinien, Wasser, Wege). Gerechnet wird in Bändern
## aus Pixelzeilen, damit mehrere Threads gleichzeitig arbeiten können; jedes Band liest nur das
## fertig geladene Gelände und schreibt in ein eigenes Byte-Feld (threadsicher, deterministisch).
## Die Karte steht mit Norden oben: Zeile 0 = kleinstes z, Spalte 0 = kleinstes x.

## Höhenlinien alle so viele Meter.
const CONTOUR_M: float = 20.0
## Stärke der Schummerung und Übertreibung der Höhe (Gefälle × Faktor).
const SHADE_GAIN: float = 1.6
## Biom-Farben (Index = Biom-ID aus `biome.png`, siehe [TerrainMap]).
const BIOME_COLORS: Array[Color] = [
	Color(0.36, 0.62, 0.30),
	Color(0.26, 0.56, 0.42),
	Color(0.46, 0.64, 0.32),
	Color(0.26, 0.50, 0.34),
	Color(0.64, 0.60, 0.56),
	Color(0.95, 0.96, 0.98),
	Color(0.94, 0.85, 0.62),
	Color(0.87, 0.64, 0.42),
	Color(0.89, 0.78, 0.52),
	Color(0.30, 0.66, 0.82),
]
const COLOR_DEEP: Color = Color(0.17, 0.48, 0.70)
const COLOR_PATH: Color = Color(0.90, 0.80, 0.58)
const COLOR_FALLBACK: Color = Color(0.36, 0.62, 0.30)


## Ganzes Bild synchron (Tests, Screenshots, kleine Größen): [param n] × [param n] Pixel über
## das Quadrat der Kantenlänge 2 · [param half_m] um ([param cx], [param cz]).
static func image(map: TerrainMap, cx: float, cz: float, half_m: float, n: int) -> Image:
	var bytes: PackedByteArray = bake_rows(map, cx, cz, half_m, n, 0, n)
	return Image.create_from_data(n, n, false, Image.FORMAT_RGBA8, bytes)


## Pixelzeilen [param y0] bis [param y1] (ausschließlich) des Bildes als RGBA8-Bytes.
static func bake_rows(
	map: TerrainMap, cx: float, cz: float, half_m: float, n: int, y0: int, y1: int
) -> PackedByteArray:
	var out: PackedByteArray = PackedByteArray()
	out.resize(maxi(y1 - y0, 0) * n * 4)
	if map == null or map.n < 2:
		return out
	var step: float = half_m * 2.0 / float(n)
	var hn: int = map.n
	var hs: PackedFloat32Array = map.heights
	var inv_t: float = 1.0 / map.texel
	var mh: float = map.half
	var mn: int = map.mask_n
	var has_masks: bool = (
		mn > 1 and map.masks.size() >= mn * mn * 4 and map.water.size() >= mn * mn * 4
	)
	var mt: float = 2.0 * mh / float(maxi(mn - 1, 1))
	var inv_m: float = 1.0 / mt
	var bn: int = map.biome_n
	var has_biome: bool = bn > 1 and map.biome.size() >= bn * bn
	var inv_b: float = float(maxi(bn - 1, 1)) / (2.0 * mh)
	var bio: PackedByteArray = map.biome
	var mk: PackedByteArray = map.masks
	var wa: PackedByteArray = map.water
	var wl: float = map.water_level
	var lim: float = float(hn - 1)
	var bmax: float = float(maxi(bn - 1, 1)) - 0.001
	var mmax: float = float(maxi(mn - 1, 1)) - 0.001
	var lut: PackedColorArray = PackedColorArray()
	var wlut: PackedFloat32Array = PackedFloat32Array()
	for v: int in 256:
		var biome_id: int = mini(roundi(float(v) / 25.0), BIOME_COLORS.size() - 1)
		lut.append(BIOME_COLORS[biome_id])
		wlut.append(1.0 if biome_id == TerrainMap.BIOME_WATER else 0.0)
	# Nachbarabstand der Schummerung: ein Pixel, mindestens ein Höhen-Texel.
	var d: float = maxf(step, map.texel)
	var idx: int = 0
	for y: int in range(y0, y1):
		var wz: float = cz - half_m + (float(y) + 0.5) * step
		var jz: int = clampi(roundi((wz + mh) * inv_t), 0, hn - 1)
		var jn: int = clampi(roundi((wz - d + mh) * inv_t), 0, hn - 1)
		var js: int = clampi(roundi((wz + d + mh) * inv_t), 0, hn - 1)
		for x: int in n:
			var wx: float = cx - half_m + (float(x) + 0.5) * step
			var ix: float = clampf((wx + mh) * inv_t, 0.0, lim)
			var i0: int = roundi(ix)
			var iw: int = clampi(roundi((wx - d + mh) * inv_t), 0, hn - 1)
			var ie: int = clampi(roundi((wx + d + mh) * inv_t), 0, hn - 1)
			var h: float = hs[jz * hn + i0]
			var col: Color = COLOR_FALLBACK
			var wet: float = 0.0
			var path: bool = false
			if has_biome:
				# Biom-Farben bilinear (8-m-Raster), damit die Ränder weich statt treppig sind.
				var fx: float = clampf((wx + mh) * inv_b, 0.0, bmax)
				var fz: float = clampf((wz + mh) * inv_b, 0.0, bmax)
				var bx: int = int(fx)
				var bz: int = int(fz)
				var tx: float = fx - float(bx)
				var tz: float = fz - float(bz)
				var o0: int = bz * bn + bx
				var b00: int = bio[o0]
				var b10: int = bio[o0 + 1]
				var b01: int = bio[o0 + bn]
				var b11: int = bio[o0 + bn + 1]
				col = lut[b00].lerp(lut[b10], tx).lerp(lut[b01].lerp(lut[b11], tx), tz)
				var ww: float = lerpf(
					lerpf(wlut[b00], wlut[b10], tx), lerpf(wlut[b01], wlut[b11], tx), tz
				)
				if ww > 0.5:
					wet = 0.6
			if has_masks:
				var mi: int = clampi(roundi((wx + mh) * inv_m), 0, mn - 1)
				var mj: int = clampi(roundi((wz + mh) * inv_m), 0, mn - 1)
				var o: int = (mj * mn + mi) * 4
				if mk[o] > 150:
					col = col.lerp(BIOME_COLORS[TerrainMap.BIOME_ROCK], 0.7)
				if mk[o + 3] > 150:
					col = col.lerp(BIOME_COLORS[TerrainMap.BIOME_SANDBAR], 0.7)
				path = mk[o + 2] > 170
				# Wassertiefe bilinear (4-m-Raster).
				var gx: float = clampf((wx + mh) * inv_m, 0.0, mmax)
				var gz: float = clampf((wz + mh) * inv_m, 0.0, mmax)
				var qx: int = int(gx)
				var qz: int = int(gz)
				var ux: float = gx - float(qx)
				var uz: float = gz - float(qz)
				var q0: int = (qz * mn + qx) * 4
				var depth: float = (
					lerpf(
						lerpf(float(wa[q0]), float(wa[q0 + 4]), ux),
						lerpf(float(wa[q0 + mn * 4]), float(wa[q0 + mn * 4 + 4]), ux),
						uz
					)
					/ 255.0
				)
				if depth > 0.04:
					wet = maxf(wet, 0.55 + depth * 0.8)
			if h < wl:
				wet = maxf(wet, 0.6)
			if wet > 0.0:
				col = BIOME_COLORS[TerrainMap.BIOME_WATER].lerp(
					COLOR_DEEP, clampf(wet - 0.6, 0.0, 1.0)
				)
			elif path:
				col = col.lerp(COLOR_PATH, 0.85)
			# Schummerung: Licht aus Nordwesten, Wasser bleibt flach.
			var shade: float = 0.0
			if wet <= 0.0:
				var dz: float = (
					(hs[jn * hn + i0] - hs[js * hn + i0]) + (hs[jz * hn + iw] - hs[jz * hn + ie])
				)
				shade = clampf(dz / (4.0 * d) * SHADE_GAIN, -0.45, 0.45)
				# Höhenlinie: die Höhenstufe ändert sich zum östlichen oder südlichen Nachbarn.
				var band: int = floori(h / CONTOUR_M)
				if (
					floori(hs[jz * hn + ie] / CONTOUR_M) != band
					or floori(hs[js * hn + i0] / CONTOUR_M) != band
				):
					shade -= 0.12
			var k: float = 1.0 + shade
			out[idx] = clampi(roundi(col.r * k * 255.0), 0, 255)
			out[idx + 1] = clampi(roundi(col.g * k * 255.0), 0, 255)
			out[idx + 2] = clampi(roundi(col.b * k * 255.0), 0, 255)
			out[idx + 3] = 255
			idx += 4
	return out
