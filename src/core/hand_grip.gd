class_name HandGrip
extends RefCounted
## Griff der Ego-Hand an einem Werkzeug (Playtest-Runde 2, Paket Q, H4) als reine Rechnung,
## keine Nodes. [ToolHand] legt die Werte auf das Modell `assets/models/tools/hands/hand_right.glb`
## (Feierabend-Set, Arbeitshandschuh mit Unterarm im Jackenärmel).
##
## Konventionen der Hand (siehe `tools/blender/hand_drinks.py`): Ein Empty `grip` folgt der
## Haltepose; in Blender zeigt grip +Z entlang des Gegenstands nach „oben“ und grip +Y vom
## Handteller weg. Nach dem glTF-Import (Y oben) ist das in Godot grip +Y (Gegenstand oben)
## bzw. grip −Z (vom Handteller weg).
## Die Werkzeuge der Leiter haben ihren Ursprung am Griffpunkt und das Arbeitsende auf −Z
## (Blender +Y). Ein Griff ([Def]) sagt, mit welcher Haltepose der Hand ein Werkzeug gehalten
## wird, wie weit die Finger zusätzlich um den dünneren Stiel schließen, wie die Hand um den
## Stiel gedreht und entlang des Stiels verschoben ist und ob das Werkzeug vergrößert wird
## (der Zahnstocher bleibt so als Werkzeug lesbar).
##
## Dazu die Prüfung, ob ein Punkt in Kamerakoordinaten im Bild liegt ([method view_margin]):
## Die Ausholposen werden so begrenzt, dass die Klinge im Bild bleibt.

## Haltungen: „fist“ = Faust um einen Stiel (Grundlage hold_bottle), „pinch“ = zwischen Daumen
## und Zeigefinger (Grundlage hold_cigarette, Daumen an den Zeigefinger geführt).
const POSES: Dictionary[String, String] = {
	"fist": "hold_bottle",
	"pinch": "hold_cigarette",
}
## Finger der Hand (Bone-Namen ohne Gliednummer).
const FINGERS: PackedStringArray = ["index", "middle", "ring", "pinky"]
## Grenzen der Einstellwerte (Validator der asset_map).
const MAX_CURL_DEG: float = 60.0
const MAX_SLIDE: float = 0.3
const MIN_SCALE: float = 0.5
const MAX_SCALE: float = 4.0


## Griff an einem Werkzeug.
class Def:
	extends RefCounted
	## Haltung ([constant POSES]).
	var pose: String = "fist"
	## Zusätzliches Einrollen der Finger je Glied (Grad, Krümmung um die Bone-Z-Achse).
	var curl: float = 0.0
	## Zusätzliches Einrollen des Daumens je Glied (Grad).
	var thumb: float = 0.0
	## Drehung der Hand um den Stiel (Grad, um die Werkzeug-Längsachse).
	var roll: float = 0.0
	## Verschiebung des Griffpunkts entlang des Stiels (m, + = zum Arbeitsende).
	var slide: float = 0.0
	## Vergrößerung des Werkzeugs (die Hand bleibt gleich groß).
	var scale: float = 1.0


## Haltepose der Hand (Name der Action im Modell) zur Haltung [param pose].
static func base_action(pose: String) -> String:
	return POSES.get(pose, POSES["fist"])


## true für eine bekannte Haltung.
static func is_pose(pose: String) -> bool:
	return POSES.has(pose)


## Griff aus einem asset_map-Objekt ([param d]); Fehler landen als Texte in [param errors].
static func parse(d: Dictionary, where: String, errors: PackedStringArray) -> Def:
	var g: Def = Def.new()
	for k: Variant in d.keys():
		if not ["pose", "curl", "thumb", "roll", "slide", "scale"].has(str(k)):
			errors.append("%s: unbekanntes Feld '%s'" % [where, str(k)])
	g.pose = str(d.get("pose", "fist"))
	g.curl = _num(d, "curl", 0.0, where, errors)
	g.thumb = _num(d, "thumb", 0.0, where, errors)
	g.roll = _num(d, "roll", 0.0, where, errors)
	g.slide = _num(d, "slide", 0.0, where, errors)
	g.scale = _num(d, "scale", 1.0, where, errors)
	if not is_pose(g.pose):
		errors.append("%s.pose: unbekannt: '%s'" % [where, g.pose])
	if absf(g.curl) > MAX_CURL_DEG or absf(g.thumb) > MAX_CURL_DEG:
		errors.append("%s: curl/thumb höchstens %d Grad" % [where, int(MAX_CURL_DEG)])
	if absf(g.slide) > MAX_SLIDE:
		errors.append("%s.slide: höchstens %.1f m" % [where, MAX_SLIDE])
	if g.scale < MIN_SCALE or g.scale > MAX_SCALE:
		errors.append("%s.scale: %.1f bis %.1f" % [where, MIN_SCALE, MAX_SCALE])
	return g


## Lage des Hand-Empties `grip` im Werkzeug-Raum (Ursprung = Griffpunkt, Arbeitsende −Z):
## Gegenstand-oben zum Arbeitsende, um [member Def.roll] um den Stiel gedreht, um [member Def.slide]
## entlang des Stiels verschoben. Die Vergrößerung des Werkzeugs rechnet [method hand_in_tool]
## heraus.
static func grip_in_tool(g: Def) -> Transform3D:
	# grip +Y (Gegenstand oben) → Werkzeug −Z, grip −Z (vom Handteller weg) → Werkzeug +Y.
	var b: Basis = (
		Basis(Vector3.BACK, deg_to_rad(g.roll))
		* Basis(Vector3(-1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, -1.0, 0.0))
	)
	return Transform3D(b, Vector3(0.0, 0.0, -g.slide))


## Lage der Hand (Modellwurzel) im unvergrößerten Werkzeug-Raum, wenn das Empty `grip` in der
## Hand bei [param grip_in_hand] liegt (aus der Haltepose): das Empty sitzt danach genau auf
## [method grip_in_tool]. Ist das Werkzeug um [param tool_scale] vergrößert (Modell-Maßstab mal
## [member Def.scale]), wandert der Griffpunkt mit, die Hand selbst bleibt in Originalgröße.
static func hand_in_tool(g: Def, grip_in_hand: Transform3D, tool_scale: float = 1.0) -> Transform3D:
	var gt: Transform3D = grip_in_tool(g)
	gt.origin *= tool_scale
	return gt * grip_in_hand.affine_inverse()


## Drehung eines Fingerglieds um [param deg] Grad weiter eingerollt (um die Bone-Z-Achse, wie
## die Halteposen des Modells).
static func curl(q: Quaternion, deg: float) -> Quaternion:
	return (q * Quaternion(Vector3.BACK, deg_to_rad(deg))).normalized()


## Abstand (Anteil der halben Bildbreite bzw. -höhe) eines Punkts [param p] in
## Kamerakoordinaten (−Z = vorn) vom nächsten Bildrand bei vertikalem Sichtfeld [param fov_deg]
## und Seitenverhältnis [param aspect]: > 0 im Bild, < 0 außerhalb, −1 hinter der Kamera.
static func view_margin(p: Vector3, fov_deg: float, aspect: float) -> float:
	if p.z >= -0.001:
		return -1.0
	var ty: float = tan(deg_to_rad(fov_deg) * 0.5)
	var nx: float = absf(p.x / (-p.z * ty * aspect))
	var ny: float = absf(p.y / (-p.z * ty))
	return 1.0 - maxf(nx, ny)


## Lage des Werkzeugs bei einer Pose: [param rest] (Ruhelage relativ zur Kamera), gedreht um
## [param rot] (Euler, Kamera-Achsen) um den Drehpunkt [param pivot] (im Werkzeug-Raum, z. B. der
## Griffpunkt der Hand) und um [param offset] (Kamerakoordinaten) verschoben.
static func posed(rest: Transform3D, pivot: Vector3, rot: Vector3, offset: Vector3) -> Transform3D:
	var p: Vector3 = rest * pivot
	var b: Basis = Basis.from_euler(rot)
	return Transform3D(b, p - b * p + offset) * rest


## Anteil (0..1) der Pose ([param rot], [param offset]), bei dem alle Punkte [param tips] des
## Werkzeugs (Werkzeug-Raum, z. B. die Ecken der Klinge, [method head_points]) noch mindestens
## view.z im Bild liegen ([method view_margin]); 1, wenn die ganze Pose passt oder schon die
## Ruhelage nicht passt. So wird eine weite Ausholbewegung begrenzt, statt die Klinge aus dem
## Bild zu schwingen.
static func fit_factor(
	rest: Transform3D,
	pivot: Vector3,
	rot: Vector3,
	offset: Vector3,
	tips: PackedVector3Array,
	view: Vector3,
) -> float:
	# view = (Sichtfeld in Grad, Seitenverhältnis, Mindestabstand vom Rand).
	if tips.is_empty() or _tip_margin(rest, pivot, rot, offset, tips, view) >= view.z:
		return 1.0
	if _tip_margin(rest, pivot, Vector3.ZERO, Vector3.ZERO, tips, view) < view.z:
		return 1.0
	var lo: float = 0.0
	var hi: float = 1.0
	for i: int in 10:
		var mid: float = (lo + hi) * 0.5
		if _tip_margin(rest, pivot, rot * mid, offset * mid, tips, view) >= view.z:
			lo = mid
		else:
			hi = mid
	return lo


## Drehung im Handgelenk: Lage des Werkzeugs, wenn es aus der Ruhelage [param rest] um die
## Achse [param axis] (Kamerakoordinaten, z. B. Richtung des Unterarms) durch den Punkt
## [param wrist] um [param angle] rad gedreht und um [param offset] verschoben wird. Punkte auf
## der Achse (Handgelenk, Ellbogen) bleiben bis auf die Verschiebung stehen.
static func twisted(
	rest: Transform3D, wrist: Vector3, axis: Vector3, angle: float, offset: Vector3
) -> Transform3D:
	if axis.length_squared() < 1e-8:
		return Transform3D(rest.basis, rest.origin + offset)
	var b: Basis = Basis(axis.normalized(), angle)
	return Transform3D(b, wrist - b * wrist + offset) * rest


## Wie [method fit_factor] für die Drehung im Handgelenk ([method twisted]): Anteil von Winkel
## und Verschiebung, bei dem alle Punkte [param tips] noch view.z im Bild liegen.
static func fit_twist(
	rest: Transform3D,
	wrist: Vector3,
	axis: Vector3,
	angle: float,
	offset: Vector3,
	tips: PackedVector3Array,
	view: Vector3,
) -> float:
	var at: Callable = func(k: float) -> float:
		return min_margin(twisted(rest, wrist, axis, angle * k, offset * k), tips, view.x, view.y)
	if tips.is_empty() or (at.call(1.0) as float) >= view.z or (at.call(0.0) as float) < view.z:
		return 1.0
	var lo: float = 0.0
	var hi: float = 1.0
	for i: int in 10:
		var mid: float = (lo + hi) * 0.5
		if (at.call(mid) as float) >= view.z:
			lo = mid
		else:
			hi = mid
	return lo


## Kleinster Randabstand ([method view_margin]) der Punkte [param tips] (Werkzeug-Raum) bei der
## Lage [param xf] des Werkzeugs relativ zur Kamera.
static func min_margin(
	xf: Transform3D, tips: PackedVector3Array, fov_deg: float, aspect: float
) -> float:
	var m: float = 1.0
	for t: Vector3 in tips:
		m = minf(m, view_margin(xf * t, fov_deg, aspect))
	return m


## Kopf bzw. Klinge eines Werkzeugs: aus den Ecken [param corners] der Modell-Hüllkörper alle,
## die mindestens den Anteil [param frac] der größten Entfernung vom Griffpunkt [param pivot]
## haben (bei Äxten die Ecken des Kopfs, beim Zahnstocher die Spitze).
static func head_points(
	corners: PackedVector3Array, pivot: Vector3, frac: float
) -> PackedVector3Array:
	var far: float = 0.0
	for c: Vector3 in corners:
		far = maxf(far, c.distance_to(pivot))
	var out: PackedVector3Array = []
	for c: Vector3 in corners:
		if c.distance_to(pivot) >= far * frac - 1e-6:
			out.append(c)
	return out


## Unterarm beim Schwung (Handgelenk statt starrer Arm): Das Werkzeug samt Hand dreht sich um
## den Griff ([method posed]); der Unterarm soll dabei nicht wie ein starrer Hebel mitschwingen.
## [param forearm] und [param hand] sind die Ruhe-Posen der Bones (Unterarm = Wurzel-Bone,
## Hand = Kind am Handgelenk), [param skel_cam] die Lage des Skeletts relativ zur Kamera in Ruhe,
## [param swing] die Bewegung des Werkzeugs in Kamerakoordinaten (geschwungen · Ruhe⁻¹). Der
## Unterarm folgt der Drehung nur zum Anteil [param follow] und wird um das Handgelenk
## nachgeführt, das Handgelenk bleibt am Werkzeug, die Hand knickt um den Rest ab. Ergebnis:
## [neue Unterarm-Pose, neue Hand-Pose] (das Handgelenk bleibt an der Spitze des Unterarms).
static func arm_follow(
	forearm: Transform3D,
	hand: Transform3D,
	skel_cam: Transform3D,
	swing: Transform3D,
	follow: float
) -> Array[Transform3D]:
	var wrist_cam: Vector3 = skel_cam * (forearm * hand.origin)
	var q: Quaternion = Quaternion.IDENTITY.slerp(swing.basis.get_rotation_quaternion(), follow)
	var b: Basis = Basis(q)
	var w: Transform3D = Transform3D(b, swing * wrist_cam - b * wrist_cam)
	var skel_new: Transform3D = swing * skel_cam
	var f_new: Transform3D = skel_new.affine_inverse() * w * skel_cam * forearm
	var h_new: Transform3D = f_new.affine_inverse() * forearm * hand
	return [f_new, h_new]


static func _tip_margin(
	rest: Transform3D,
	pivot: Vector3,
	rot: Vector3,
	offset: Vector3,
	tips: PackedVector3Array,
	view: Vector3,
) -> float:
	return min_margin(posed(rest, pivot, rot, offset), tips, view.x, view.y)


static func _num(
	d: Dictionary, key: String, def: float, where: String, errors: PackedStringArray
) -> float:
	var v: Variant = d.get(key, def)
	if v is int:
		return float(v as int)
	if not (v is float):
		errors.append("%s.%s: keine Zahl" % [where, key])
		return def
	return v as float
