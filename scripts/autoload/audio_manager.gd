extends Node
## Autoload "AudioManager": música, ambiente de cada cuarto y efectos.
## Lee el catálogo de data/audio/sonidos.json (Paths.AUDIO_CATALOG_JSON); los números van ahí, no aquí.
## - Música (bus Music) con fundido cruzado entre menú, cuarto, DDoS y victoria (la victoria suena una vez
##   y regresa a la música anterior).
## - Ambiente del cuarto (bus SFX, en loop) y efectos con un grupo de reproductores para que se puedan encimar.
## - Si falta un archivo del catálogo el juego sigue sin ese sonido (lo anota una sola vez en el log de depuración).
## - Escucha las señales de SceneRouter y de Simulation (la simulación no conoce el audio) y conecta solo un clic
##   a todos los botones que entran al árbol. Un efecto más específico en el mismo frame (compra, confirmar…)
##   sustituye al clic genérico de ese botón.
## Los volúmenes del engranaje los aplica Settings a los buses Music y SFX.

const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"
const CLICK_ID: StringName = &"ui_click"
## Un botón con este metadato no suena al pulsarlo.
const META_NO_CLICK: StringName = &"sin_sonido"
## Volumen al que arranca o termina un fundido.
const SILENT_DB := -60.0

## Escenas donde suena la música del menú (fuera de una partida).
const MENU_SCENES: PackedStringArray = [Paths.MAIN, Paths.TITLE_MENU, Paths.NEW_GAME_SETUP, Paths.LOADING_SCREEN]

## id → {path, bus, volume_db, loop, pitch_variation}
var catalog: Dictionary[StringName, Dictionary] = {}
## id de mascota (gato, perro…) → id de sonido.
var pet_sounds: Dictionary[StringName, StringName] = {}
## id de cuarto → id del ambiente.
var room_ambients: Dictionary[StringName, StringName] = {}
## Papel de la música (menu, cuarto, ddos, victoria) → id de sonido.
var music_roles: Dictionary[StringName, StringName] = {}
var fade_seconds := 0.8
var traffic_interval := 2.5
var alarm_cooldown := 6.0

## Música que suena ahora (&"" = ninguna) y la que se retoma después de la victoria o del DDoS.
var current_music: StringName = &""
var base_music: StringName = &""
var current_ambient: StringName = &""
var ddos_active := false

var _streams: Dictionary[StringName, AudioStream] = {}
var _missing: Dictionary[StringName, bool] = {}
var _sfx_players: Array[AudioStreamPlayer] = []
var _next_sfx := 0
var _music_players: Array[AudioStreamPlayer] = []
var _active_music := 0
var _music_tween: Tween
var _ambient_player: AudioStreamPlayer
var _ambient_tween: Tween
var _in_dashboard := false
var _traffic_elapsed := 0.0
var _alarm_elapsed := 999.0
var _last_click_player: AudioStreamPlayer
var _last_click_frame := -1
## false en modo headless (pruebas): el driver de audio Dummy no libera las reproducciones al salir, así que
## ahí solo se lleva el estado lógico (qué suena) sin reproducir de verdad.
var _can_play := true
var _playing: Dictionary[AudioStreamPlayer, bool] = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_can_play = DisplayServer.get_name() != "headless"
	load_catalog(Paths.AUDIO_CATALOG_JSON)
	for i in 2:
		var music := _make_player(BUS_MUSIC)
		music.finished.connect(_on_music_finished.bind(music))
		_music_players.append(music)
	_ambient_player = _make_player(BUS_SFX)
	get_tree().node_added.connect(_on_node_added)
	SceneRouter.scene_changed.connect(_on_scene_changed)
	Simulation.bottleneck_changed.connect(_on_bottleneck_changed)
	Simulation.phase_changed.connect(_on_phase_changed)
	Simulation.stage_completed.connect(_on_stage_completed.unbind(1))


## Al cerrar el juego suelta tweens, reproductores y streams para no dejar recursos vivos.
func _exit_tree() -> void:
	for tween: Tween in [_music_tween, _ambient_tween]:
		if tween != null and tween.is_valid():
			tween.kill()
	_music_tween = null
	_ambient_tween = null
	for player: AudioStreamPlayer in _sfx_players + _music_players + [_ambient_player]:
		if player != null:
			_stop(player)
			player.stream = null
	_last_click_player = null
	_streams.clear()


func _process(delta: float) -> void:
	_alarm_elapsed += delta
	if not _in_dashboard or Simulation.phase != Simulation.Phase.RUNNING or get_tree().paused:
		_traffic_elapsed = 0.0
		return
	_traffic_elapsed += delta
	if _traffic_elapsed >= traffic_interval:
		_traffic_elapsed = 0.0
		play_sfx(&"traffic")


#region Catálogo

## Lee el catálogo. Devuelve false si el JSON no existe o está mal (el juego sigue sin sonido).
func load_catalog(path: String) -> bool:
	catalog.clear()
	pet_sounds.clear()
	room_ambients.clear()
	music_roles.clear()
	_streams.clear()
	_missing.clear()
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("No se pudo abrir el catálogo de audio %s" % path)
		return false
	var data: Variant = JSON.parse_string(file.get_as_text())
	if not data is Dictionary:
		push_error("El catálogo de audio %s no es un objeto JSON válido" % path)
		return false
	var root: Dictionary = data
	var sounds: Dictionary = root.get("sonidos", {})
	for key: String in sounds:
		var entry: Dictionary = sounds[key]
		catalog[StringName(key)] = {
			"path": Paths.AUDIO_DIR + str(entry.get("archivo", "")),
			"bus": StringName(str(entry.get("bus", "SFX"))),
			"volume_db": float(entry.get("volumen_db", 0.0)),
			"loop": bool(entry.get("loop", false)),
			"pitch_variation": float(entry.get("variar_tono", 0.0)),
		}
	pet_sounds = _string_map(root.get("mascotas", {}))
	room_ambients = _string_map(root.get("ambiente_por_cuarto", {}))
	music_roles = _string_map(root.get("musica", {}))
	fade_seconds = float(root.get("fundido_s", fade_seconds))
	traffic_interval = float(root.get("trafico_cada_s", traffic_interval))
	alarm_cooldown = float(root.get("alarma_espera_s", alarm_cooldown))
	_resize_sfx_pool(int(root.get("efectos_simultaneos", 8)))
	return true


func has_sound(id: StringName) -> bool:
	return catalog.has(id)


## Stream de un sonido, o null si no está en el catálogo o falta su archivo.
func get_stream(id: StringName) -> AudioStream:
	if _streams.has(id):
		return _streams[id]
	if not catalog.has(id) or _missing.has(id):
		return null
	var entry: Dictionary = catalog[id]
	var path: String = entry["path"]
	if not ResourceLoader.exists(path):
		_missing[id] = true
		if OS.is_debug_build():
			print("[AudioManager] Falta el archivo de %s (%s); se omite." % [id, path])
		return null
	var stream := load(path) as AudioStream
	if stream == null:
		_missing[id] = true
		return null
	_set_loop(stream, bool(entry["loop"]))
	_streams[id] = stream
	return stream


func get_music_id(role: StringName) -> StringName:
	return music_roles.get(role, &"")

#endregion


#region Efectos

## Reproduce un efecto. Devuelve false si no hay sonido (id desconocido o archivo faltante).
func play_sfx(id: StringName) -> bool:
	var stream := get_stream(id)
	if stream == null or _sfx_players.is_empty():
		return false
	var frame := Engine.get_process_frames()
	# Un sonido específico en el mismo frame que el clic genérico (p. ej. "comprar") lo sustituye.
	if id != CLICK_ID and _last_click_frame == frame and is_instance_valid(_last_click_player):
		_stop(_last_click_player)
	var player := _sfx_players[_next_sfx]
	_next_sfx = (_next_sfx + 1) % _sfx_players.size()
	var entry: Dictionary = catalog[id]
	var variation: float = entry["pitch_variation"]
	player.stream = stream
	player.bus = entry["bus"]
	player.volume_db = entry["volume_db"]
	player.pitch_scale = 1.0 + (randf_range(-variation, variation) if variation > 0.0 else 0.0)
	_start(player)
	if id == CLICK_ID:
		_last_click_player = player
		_last_click_frame = frame
	return true


## Sonido de una mascota al acariciarla (las que no tienen sonido, como la tortuga, no suenan).
func play_pet(pet_id: StringName) -> bool:
	return play_sfx(pet_sounds.get(pet_id, &""))

#endregion


#region Música

## Cambia la música con fundido cruzado. Pedir la que ya suena no hace nada.
func play_music(id: StringName) -> void:
	if id == current_music:
		return
	var stream := get_stream(id) if id != &"" else null
	var old := _music_players[_active_music]
	_active_music = 1 - _active_music
	var new := _music_players[_active_music]
	current_music = id if stream != null else &""
	if _music_tween != null and _music_tween.is_valid():
		_music_tween.kill()
	_music_tween = create_tween()
	if stream != null:
		var entry: Dictionary = catalog[id]
		new.stream = stream
		new.volume_db = SILENT_DB
		_start(new)
		_music_tween.tween_property(new, "volume_db", float(entry["volume_db"]), fade_seconds)
	else:
		_stop(new)
	if _is_playing(old):
		# En paralelo con la entrada de la nueva: fundido cruzado; al final se detiene la anterior.
		_music_tween.parallel().tween_property(old, "volume_db", SILENT_DB, fade_seconds)
		_music_tween.tween_callback(_stop.bind(old))
	elif stream == null:
		_music_tween.kill()


func stop_music() -> void:
	base_music = &""
	play_music(&"")


## Reproductores de música sonando (después de un fundido debe ser 1, o 0 sin música). Lo revisan las pruebas.
func get_playing_music_count() -> int:
	var count := 0
	for player: AudioStreamPlayer in _music_players:
		if _is_playing(player):
			count += 1
	return count


func _on_music_finished(player: AudioStreamPlayer) -> void:
	# La victoria no repite: al terminar vuelve la música de fondo.
	if player == _music_players[_active_music] and current_music == get_music_id(&"victoria"):
		current_music = &""
		play_music(base_music)

#endregion


#region Ambiente

## Ambiente del cuarto (garage, oficina, data_center). Un cuarto sin ambiente lo apaga.
func play_ambient(room_id: StringName) -> void:
	var id: StringName = room_ambients.get(room_id, &"")
	if id == current_ambient:
		return
	var stream := get_stream(id) if id != &"" else null
	current_ambient = id if stream != null else &""
	if _ambient_tween != null and _ambient_tween.is_valid():
		_ambient_tween.kill()
	if stream == null:
		_stop(_ambient_player)
		return
	var entry: Dictionary = catalog[id]
	_ambient_player.stream = stream
	_ambient_player.volume_db = SILENT_DB
	_start(_ambient_player)
	_ambient_tween = create_tween()
	_ambient_tween.tween_property(_ambient_player, "volume_db", float(entry["volume_db"]), fade_seconds)


func stop_ambient() -> void:
	current_ambient = &""
	if _ambient_tween != null and _ambient_tween.is_valid():
		_ambient_tween.kill()
	_stop(_ambient_player)

#endregion


#region Señales del juego

func _on_scene_changed(scene_path: String) -> void:
	_in_dashboard = scene_path == Paths.DASHBOARD
	if scene_path in MENU_SCENES:
		ddos_active = false
		stop_ambient()
		base_music = get_music_id(&"menu")
		play_music(base_music)
		return
	base_music = get_music_id(&"cuarto")
	if not ddos_active and current_music != get_music_id(&"victoria"):
		play_music(base_music)
	if _in_dashboard and current_ambient == &"":
		play_ambient(StringName(SceneRouter.get_current_room_path().get_file().get_basename()))


func _on_bottleneck_changed(resource: StringName, _node: StringName) -> void:
	if resource == &"ddos":
		if not ddos_active:
			ddos_active = true
			play_music(get_music_id(&"ddos"))
		if _alarm_elapsed >= alarm_cooldown:
			_alarm_elapsed = 0.0
			play_sfx(&"alarm_ddos")
	elif ddos_active:
		_end_ddos()


func _on_phase_changed(phase: Simulation.Phase) -> void:
	if ddos_active and phase != Simulation.Phase.RUNNING:
		_end_ddos()


func _on_stage_completed() -> void:
	ddos_active = false
	play_music(get_music_id(&"victoria"))


func _end_ddos() -> void:
	ddos_active = false
	if current_music == get_music_id(&"ddos"):
		play_music(base_music)


func _on_node_added(node: Node) -> void:
	var button := node as BaseButton
	if button == null or button.has_meta(META_NO_CLICK):
		return
	if not button.pressed.is_connected(_on_button_pressed):
		button.pressed.connect(_on_button_pressed)


func _on_button_pressed() -> void:
	play_sfx(CLICK_ID)

#endregion


func _start(player: AudioStreamPlayer) -> void:
	_playing[player] = true
	if _can_play:
		player.play()


func _stop(player: AudioStreamPlayer) -> void:
	_playing[player] = false
	if _can_play:
		player.stop()


func _is_playing(player: AudioStreamPlayer) -> bool:
	return player.playing if _can_play else bool(_playing.get(player, false))


func _make_player(bus: StringName) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.bus = bus
	add_child(player)
	return player


func _resize_sfx_pool(size: int) -> void:
	size = maxi(size, 1)
	while _sfx_players.size() < size:
		_sfx_players.append(_make_player(BUS_SFX))
	while _sfx_players.size() > size:
		_sfx_players.pop_back().queue_free()
	_next_sfx = 0


func _set_loop(stream: AudioStream, loop: bool) -> void:
	if stream is AudioStreamOggVorbis:
		(stream as AudioStreamOggVorbis).loop = loop
	elif stream is AudioStreamMP3:
		(stream as AudioStreamMP3).loop = loop
	elif stream is AudioStreamWAV:
		(stream as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD if loop else AudioStreamWAV.LOOP_DISABLED


func _string_map(source: Variant) -> Dictionary[StringName, StringName]:
	var result: Dictionary[StringName, StringName] = {}
	if source is Dictionary:
		var map: Dictionary = source
		for key: Variant in map:
			result[StringName(str(key))] = StringName(str(map[key]))
	return result
