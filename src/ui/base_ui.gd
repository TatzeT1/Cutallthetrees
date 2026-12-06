class_name BaseUi
extends Node
## Oberfläche der Basis-Stationen (Paket B9): hängt das Kartentisch-Fenster ([MapTableOverlay])
## und das Kasino-Fenster ([CasinoOverlay])
## an die Hauptszene und verdrahtet, was die Stationen der Basis ([BaseStations]) melden: E am
## Kartentisch öffnet die Karte, E am Werkzeugstand den Laden ([ShopOverlay], unverändert, nur an
## neuem Ort), Meldungen laufen in den Hinweis. Die Wahl des Reiseziels geht an den [SceneHost];
## der Reset („Neue Konzession“) öffnet den Konzessions-Dialog (B12, [ConcessionDialog]).

var map: MapTableOverlay = null
## Kasino-Fenster ([CasinoOverlay]): E an einem Tisch im Kasino-Raum.
var casino: CasinoOverlay = null

var _host: SceneHost = null
var _shop: ShopOverlay = null
var _flash: Callable = Callable()
var _open_reset: Callable = Callable()


## Baut die Oberfläche unter [param ui] (Control-Ebene der Hauptszene). [param can_open] erlaubt
## das Öffnen, [param block] sperrt die Welt, [param closed] gibt sie wieder frei, [param flash]
## zeigt eine kurze Meldung (Übersetzungs-Key), [param open_reset] öffnet den Konzessions-Dialog
## für eine Welt-ID (Callable(world_id: String)).
static func attach(
	parent: Node,
	ui: Node,
	host: SceneHost,
	shop: ShopOverlay,
	can_open: Callable,
	block: Callable,
	closed: Callable,
	flash: Callable,
	open_reset: Callable
) -> BaseUi:
	var b: BaseUi = BaseUi.new()
	b.name = "BaseUi"
	parent.add_child(b)
	b._host = host
	b._shop = shop
	b._flash = flash
	b._open_reset = open_reset
	b.map = MapTableOverlay.new()
	ui.add_child(b.map)
	b.map.can_open = can_open
	b.map.opened.connect(block)
	b.map.closed.connect(closed)
	b.map.destination_chosen.connect(host.select_world)
	b.map.reset_requested.connect(b._on_reset_requested)
	b.casino = CasinoOverlay.new()
	ui.add_child(b.casino)
	b.casino.can_open = can_open
	b.casino.opened.connect(block)
	b.casino.closed.connect(closed)
	host.base_entered.connect(b._on_base_entered)
	return b


## true, solange ein Fenster der Basis (Kartentisch, Kasino, Laden) offen ist.
func blocks_world() -> bool:
	return (
		(map != null and map.visible)
		or (casino != null and casino.visible)
		or (_shop != null and _shop.visible)
	)


func _on_base_entered(base: BaseWorld) -> void:
	map.destination = _host.selected_world
	if base.stations == null:
		return
	base.stations.map_requested.connect(map.open)
	base.stations.shop_requested.connect(_shop.open)
	base.stations.casino_requested.connect(casino.open)
	casino.dealer_acts.connect(base.stations.casino.react)
	base.stations.notice.connect(_notice)


func _notice(key: String) -> void:
	if _flash.is_valid():
		_flash.call(key)


func _on_reset_requested(world_id: String) -> void:
	map.close()
	if _open_reset.is_valid():
		_open_reset.call(world_id)
