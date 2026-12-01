class_name ScreenshotShop
extends RefCounted
## Screenshot-Zustand für das Shop-Fenster (M5.10), ausgelagert aus `tools/screenshot.gd`
## (Dateigrenze). Argument `--shop=<reiter>[:<id>[:<gier>]]`: Tab-Menü öffnen, Händler-Fenster
## zeigen, Reiter `tool|gear|vehicle|consumable` wählen, optional einen Artikel (sonst der erste)
## und die Drehung der Vorschau in Grad. Die Eigendrehung steht während der Aufnahme. Kapital
## und Fortschritt kommen aus `--capital`, `--bought`, `--tool`.


## Öffnet das Fenster in [param inst] (Hauptszene) nach [param spec]; false bei einem Fehler.
static func setup(inst: Node, spec: String) -> bool:
	var view: SkillTreeView = inst.find_child("SkillTree", true, false) as SkillTreeView
	if view == null:
		push_error("SCREENSHOT: --shop=%s: Tab-Menü fehlt" % spec)
		return false
	view.set_open(true)
	view.set_merchant_open(true)
	var win: ShopWindow = view.merchant()
	win.set_category(spec.get_slice(":", 0))
	var id: String = spec.get_slice(":", 1) if spec.contains(":") else ""
	if id != "":
		win.select(id)
	var preview: ShopPreview = win.preview()
	preview.auto_spin = false
	if spec.count(":") >= 2:
		preview.yaw = deg_to_rad(spec.get_slice(":", 2).to_float())
		preview.rotate_by(0.0)
	print("SCREENSHOT: Shop %s, gewählt %s" % [win.category, win.selected])
	return true
