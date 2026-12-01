class_name RoomBase
extends Node2D
## Cuarto isométrico base. Las capas son PNG recortados de un lienzo 2x; cada uno se coloca en su
## offset (Customization.apply_layer) dentro de Layers (escala 0.5). Cada cuarto hereda esta escena,
## asigna sus texturas y lee de data/rooms/<room_id>.json (RoomData) su lienzo, los sprites que
## reutiliza del garage con su desplazamiento y, si admite decoración, su proyección.
## Los racks y la mesa con el avatar van en YSort, ordenados con la decoración de piso. Hay un rack
## por hueco rack_N del JSON (2 en la oficina, 9 en el data center); si la escena tiene un nodo
## RackBay, los racks van ahí (el bay del data center se dibuja sobre el vidrio).
## Clic en la PC → zoom al monitor → dashboard.

## Zoom máximo del cuarto completo; los cuartos grandes se alejan para caber en pantalla.
const CAMERA_MAX_ZOOM_ROOM := 1.5
## Fracción de la pantalla que puede ocupar el cuarto.
const CAMERA_FIT_MARGIN := 0.98
const CAMERA_ZOOM_MONITOR := Vector2(12.0, 12.0)
const CAMERA_ZOOM_SECONDS := 0.8
const CAMERA_PAN_SECONDS := 0.35
const DASHBOARD_FADE_SECONDS := 0.15
## Mitad del recuadro que el tutorial dibuja alrededor de la PC, en píxeles del mundo (se multiplica por el zoom).
const PC_HIGHLIGHT_HALF_SIZE := Vector2(70.0, 60.0)
## Alto aproximado de la barra de decoración: la cámara sube la mitad para que no tape el piso.
const DECOR_TOOLBAR_HEIGHT := 200.0
## Hueco de la mesa con el avatar en ysort_m.
const DESK_SLOT := &"mesa"

## Carpeta del arte del cuarto: assets/art/rooms/<room_id>/ y data/rooms/<room_id>.json
@export var room_id: StringName = &"garage"
@export var rack_ok_texture: Texture2D
@export var rack_saturated_texture: Texture2D

@onready var _camera: Camera2D = %Camera
@onready var _layers: Node2D = %Layers
@onready var _ysort: Node2D = %YSort
@onready var _workstation: Node2D = %Workstation
@onready var _racks: Array[Sprite2D] = [%Rack as Sprite2D, %Rack2 as Sprite2D]
@onready var _boxes: Sprite2D = %Boxes
@onready var _avatar: Avatar = %Avatar
@onready var _pc_area: Area2D = %PcArea
@onready var _monitor_focus: Marker2D = %MonitorFocus
@onready var _decor_placer: DecorPlacer = %DecorPlacer
@onready var _hud: Hud = %Hud
@onready var _customize_panel: CustomizePanel = %CustomizePanel
@onready var _shop_panel: ShopPanel = %ShopPanel
@onready var _settings_button: SettingsButton = %SettingsButton
@onready var _tutorial: TutorialOverlay = %TutorialOverlay

var room_data: RoomData
## Capa personalizable → sprite que la dibuja.
var _layer_sprites: Dictionary[StringName, Sprite2D] = {}
## Hueco de cada rack en reutilizados_del_garage / ysort_m, en el mismo orden que _racks.
var _rack_slots: Array[StringName] = []
var _rack_saturated: Array[bool] = []
var _room_zoom := Vector2.ONE * CAMERA_MAX_ZOOM_ROOM
var _pc_enabled := true
var _camera_tween: Tween
## Destello rojo de la pantalla del monitor mientras hay saturación.
var _pc_glow: PcAlertGlow
## Fondo exterior (ciudad de día o de noche) detrás del cuarto.
var _backdrop: RoomBackdrop
## Mascotas que caminan por el cuarto (las compradas en la Tienda).
var _pet_keeper: PetKeeper


func _ready() -> void:
	# Los Area2D solo reciben clics/toques si el viewport hace picking.
	get_viewport().physics_object_picking = true
	room_data = RoomData.load_room(room_id)
	_room_zoom = _compute_room_zoom()
	_layer_sprites = {
		Customization.get_floor_layer(room_id): %Floor as Sprite2D,
		&"pared_izq": %WallLeft as Sprite2D,
		&"pared_der": %WallRight as Sprite2D,
		&"puerta": %Door as Sprite2D,
		&"mesa": %Desk as Sprite2D,
	}
	_backdrop = RoomBackdrop.new()
	add_child(_backdrop)
	_apply_backdrop(GameState.get_color(&"fondo"))
	_build_racks()
	_place_ysort_holders()
	_pet_keeper = PetKeeper.new()
	_pet_keeper.name = "PetKeeper"
	add_child(_pet_keeper)
	_pet_keeper.setup(room_id, room_data, _ysort)
	_pet_keeper.pet_petted.connect(_on_pet_petted)
	AudioManager.play_ambient(room_id)
	_shop_panel.pet_buy_requested.connect(_on_pet_buy_requested)
	_shop_panel.pet_sell_requested.connect(_on_pet_sell_requested)

	for layer: StringName in _layer_sprites:
		_apply_color(layer, GameState.get_color(layer))
	Customization.apply_layer(_boxes, _boxes.texture)
	_avatar.set_avatar(GameState.get_avatar())
	_avatar.position = room_data.get_reuse_offset(GameState.avatar_id) - _workstation.position
	_avatar.set_display_name(GameState.avatar_name)
	_refresh_racks(true)
	_avatar.set_stressed(Simulation.is_saturated)
	_pc_glow = PcAlertGlow.new()
	(%Desk as Sprite2D).add_child(_pc_glow)
	_pc_glow.set_active(Simulation.is_saturated)
	_decor_placer.setup(self)
	_tutorial.register_highlight(&"pc", _get_pc_highlight_rect)
	# El aviso "vuelve a la PC" del HUD sale del paso: Briseida ya lo está diciendo.
	_tutorial.box_visibility_changed.connect(_hud.set_alert_suppressed)

	GameState.color_changed.connect(_apply_color)
	Simulation.saturation_changed.connect(_on_saturation_changed)
	Simulation.tick.connect(_on_simulation_tick)
	Simulation.phase_changed.connect(_on_phase_changed)
	_pc_area.input_event.connect(_on_pc_area_input_event)
	_pc_area.mouse_entered.connect(_on_pc_area_mouse_entered)
	_pc_area.mouse_exited.connect(_on_pc_area_mouse_exited)
	_hud.customize_requested.connect(_on_customize_requested)
	_hud.shop_requested.connect(open_shop)
	_customize_panel.opened.connect(_on_side_panel_opened)
	_customize_panel.closed.connect(_on_side_panel_closed.unbind(1))
	_shop_panel.opened.connect(_on_side_panel_opened)
	_shop_panel.closed.connect(_on_side_panel_closed)
	_decor_placer.busy_changed.connect(_on_decor_busy_changed)

	if SceneRouter.returning_from_dashboard:
		SceneRouter.returning_from_dashboard = false
		_zoom_out_from_monitor()
	else:
		_camera.position = _get_overview_position()
		_camera.zoom = _room_zoom


func _exit_tree() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func get_layers() -> Node2D:
	return _layers


func get_pc_glow() -> PcAlertGlow:
	return _pc_glow


func get_rack_sprites() -> Array[Sprite2D]:
	return _racks


func get_rack_slots() -> Array[StringName]:
	return _rack_slots


## Abre la tienda de decoración (si la etapa y la fase lo permiten).
func open_shop() -> void:
	if _pc_enabled and DecorShop.is_open():
		_decor_placer.open_shop()


## Los dos racks de la escena base sirven a los primeros huecos; los demás se crean aquí.
func _build_racks() -> void:
	_rack_slots = room_data.get_rack_slots()
	var ysort := _racks[0].get_parent().get_parent()
	for i in range(_racks.size(), _rack_slots.size()):
		var holder := Node2D.new()
		holder.name = "Rack%dHolder" % (i + 1)
		var sprite := Sprite2D.new()
		sprite.name = "Rack%d" % (i + 1)
		sprite.centered = false
		holder.add_child(sprite)
		ysort.add_child(holder)
		_racks.append(sprite)
	var bay := get_node_or_null("%RackBay") as Node2D
	if bay != null:
		for sprite: Sprite2D in _racks:
			sprite.get_parent().reparent(bay, false)
	_rack_saturated.resize(_racks.size())
	_rack_saturated.fill(false)


## La mesa con el avatar y los racks se ordenan con la decoración por el centro de su huella.
## Sus sprites siguen en su offset del lienzo: se compensa la posición del nodo que los contiene.
func _place_ysort_holders() -> void:
	_workstation.position = room_data.get_ysort_position(DESK_SLOT)
	for i in _racks.size():
		var holder := _racks[i].get_parent() as Node2D
		var slot := _rack_slots[i] if i < _rack_slots.size() else &""
		holder.position = room_data.get_ysort_position(slot)
		holder.visible = i == 0 or room_data.reuses(slot)


func get_pet_keeper() -> PetKeeper:
	return _pet_keeper


## Caricia: un toque sobre una mascota la pone contenta. No funciona con la decoración, la tienda o el
## panel de personalizar abiertos (ahí un toque es para colocar o elegir objetos).
func _unhandled_input(event: InputEvent) -> void:
	if not _pc_enabled or _decor_placer.is_busy() or _pet_keeper == null:
		return
	if event is InputEventMouseButton:
		var click := event as InputEventMouseButton
		if click.pressed and click.button_index == MOUSE_BUTTON_LEFT and _pet_keeper.try_pet(click.position):
			get_viewport().set_input_as_handled()


func _on_pet_buy_requested(pet_id: StringName) -> void:
	var pet := PetData.find(pet_id)
	if pet != null and PetShop.buy(pet):
		AudioManager.play_sfx(&"buy")
		# Como la decoración: se guarda al comprar, para no perder la compra si la app se cierra a la fuerza.
		SaveSystem.save_game()


func _on_pet_petted(pet_id: StringName) -> void:
	AudioManager.play_pet(pet_id)


func _on_pet_sell_requested(pet_id: StringName) -> void:
	var pet := PetData.find(pet_id)
	if pet != null and PetShop.sell(pet):
		SaveSystem.save_game()


func _apply_backdrop(option_id: StringName) -> void:
	_backdrop.apply(Customization.find_option(&"fondo", option_id))


func _apply_color(layer: StringName, option_id: StringName) -> void:
	if layer == &"fondo":
		_apply_backdrop(option_id)
		return
	var sprite: Sprite2D = _layer_sprites.get(layer)
	if sprite == null:
		return
	# Colores pastel y texturas: no tienen PNG propio, se dibujan con shader sobre el render de su base.
	var option := Customization.find_option(layer, option_id)
	if option != null and option.is_procedural():
		Customization.apply_procedural(sprite, room_id, layer, option)
		return
	sprite.material = null
	# La puerta y la mesa de la oficina son los sprites del garage, desplazados.
	var texture_room := &"garage" if room_data.reuses(layer) else room_id
	var texture := Customization.load_layer_texture(texture_room, layer, option_id)
	Customization.apply_layer(sprite, texture, room_data.get_reuse_offset(layer) - _holder_position(sprite))


func _holder_position(sprite: Sprite2D) -> Vector2:
	var parent := sprite.get_parent() as Node2D
	return Vector2.ZERO if parent == _layers else parent.position


## Cada rack muestra si su servidor web está saturado (rack_id → servidor en el JSON del cuarto).
func _refresh_racks(force: bool = false) -> void:
	for i in _racks.size():
		var slot := _rack_slots[i] if i < _rack_slots.size() else &""
		var saturated := Simulation.is_server_saturated(room_data.get_rack_server(slot))
		if not force and saturated == _rack_saturated[i]:
			continue
		_rack_saturated[i] = saturated
		var texture := rack_saturated_texture if saturated else rack_ok_texture
		Customization.apply_layer(_racks[i], texture, room_data.get_reuse_offset(slot) - _holder_position(_racks[i]))


func _on_simulation_tick(_snapshot: SimSnapshot) -> void:
	_refresh_racks()


func _on_saturation_changed(saturated: bool) -> void:
	_refresh_racks()
	_avatar.set_stressed(saturated)
	_pc_glow.set_active(saturated)


func _on_phase_changed(_phase: Simulation.Phase) -> void:
	_refresh_racks()


## Zoom con el que el lienzo completo del cuarto cabe en la pantalla (sin pasar del máximo).
func _compute_room_zoom() -> Vector2:
	var room_size := room_data.canvas_size * _layers.scale
	var screen := get_viewport_rect().size
	if room_size.x <= 0.0 or room_size.y <= 0.0:
		return Vector2.ONE * CAMERA_MAX_ZOOM_ROOM
	var fit := minf(screen.x / room_size.x, screen.y / room_size.y) * CAMERA_FIT_MARGIN
	return Vector2.ONE * minf(CAMERA_MAX_ZOOM_ROOM, fit)


## Centro del cuarto en coordenadas del mundo: el centro de su lienzo 2x, que empieza en el origen
## de Layers. No usa el tamaño de las texturas porque están recortadas.
func _get_overview_position() -> Vector2:
	return _layers.to_global(room_data.canvas_size * 0.5)


func _on_pc_area_input_event(_viewport: Node, event: InputEvent, _shape_index: int) -> void:
	var click := event as InputEventMouseButton
	if _pc_enabled and click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT:
		_enter_monitor()


func _on_pc_area_mouse_entered() -> void:
	if _pc_enabled:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)


func _on_pc_area_mouse_exited() -> void:
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)


## Rectángulo en pantalla de la PC (el tutorial la resalta con "TAP").
func _get_pc_highlight_rect() -> Rect2:
	var center := get_viewport().get_canvas_transform() * _monitor_focus.global_position
	var half := PC_HIGHLIGHT_HALF_SIZE * _camera.zoom
	return Rect2(center - half, half * 2.0)


func _enter_monitor() -> void:
	_set_pc_enabled(false)
	# El tutorial (paso "toca la computadora") avanza y se esconde mientras la cámara hace zoom.
	Tutorial.notify_action(&"tap_pc")
	_tutorial.set_suspended(true)
	_hud.hide()
	var tween := _tween_camera(_monitor_focus.global_position, CAMERA_ZOOM_MONITOR, CAMERA_ZOOM_SECONDS, Tween.EASE_IN)
	tween.finished.connect(SceneRouter.goto.bind(Paths.DASHBOARD, DASHBOARD_FADE_SECONDS))


func _zoom_out_from_monitor() -> void:
	_set_pc_enabled(false)
	_hud.hide()
	_camera.position = _monitor_focus.global_position
	_camera.zoom = CAMERA_ZOOM_MONITOR
	var tween := _tween_camera(_get_overview_position(), _room_zoom, CAMERA_ZOOM_SECONDS, Tween.EASE_OUT)
	tween.finished.connect(_on_zoom_out_finished)


func _on_zoom_out_finished() -> void:
	_hud.show()
	_set_pc_enabled(true)
	# Botón "Tienda" del post-mortem.
	if SceneRouter.open_shop_on_return:
		SceneRouter.open_shop_on_return = false
		open_shop()


func _on_customize_requested() -> void:
	_customize_panel.open(room_id)


## El pincel y la tienda ocupan el lado derecho: bloquean la PC, ocultan el engranaje y recorren
## la cámara para que el cuarto no quede detrás del panel.
func _on_side_panel_opened() -> void:
	_set_pc_enabled(false)
	_settings_button.set_gear_visible(false)
	var offset := Vector2(CustomizePanel.PANEL_WIDTH * 0.5 / _room_zoom.x, 0.0)
	_tween_camera(_get_overview_position() + offset, _room_zoom, CAMERA_PAN_SECONDS, Tween.EASE_IN_OUT)


func _on_side_panel_closed() -> void:
	_tween_camera(_get_overview_position(), _room_zoom, CAMERA_PAN_SECONDS, Tween.EASE_IN_OUT)
	_settings_button.set_gear_visible(true)
	if not _decor_placer.is_busy():
		_set_pc_enabled(true)


## Mientras se coloca o se selecciona decoración, la PC y los botones del HUD no responden y la
## cámara sube para que la barra de abajo no tape el piso.
func _on_decor_busy_changed(busy: bool) -> void:
	_hud.set_alert_suppressed(busy)
	var offset := Vector2(0.0, DECOR_TOOLBAR_HEIGHT * 0.5 / _room_zoom.y) if busy else Vector2.ZERO
	_tween_camera(_get_overview_position() + offset, _room_zoom, CAMERA_PAN_SECONDS, Tween.EASE_IN_OUT)
	if not _shop_panel.visible:
		_set_pc_enabled(not busy)


func _set_pc_enabled(enabled: bool) -> void:
	_pc_enabled = enabled
	_hud.set_buttons_enabled(enabled)
	_decor_placer.set_selection_enabled(enabled)
	if not enabled:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _tween_camera(target_position: Vector2, target_zoom: Vector2, seconds: float, ease_type: Tween.EaseType) -> Tween:
	if _camera_tween != null:
		_camera_tween.kill()
	_camera_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(ease_type)
	_camera_tween.tween_property(_camera, "position", target_position, seconds)
	_camera_tween.tween_property(_camera, "zoom", target_zoom, seconds)
	return _camera_tween
