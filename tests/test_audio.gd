extends SceneTree
## Audio: catálogo de 23 sonidos, buses, archivos faltantes tolerados, cambio de música sin dos temas a la vez,
## DDoS y victoria, mascotas y ambientes, clic automático de los botones y volúmenes del engranaje.
## Corre con una partida alterna: godot --headless --path . -s res://tests/test_audio.gd -- --save-path=user://test_audio.cfg

const EXPECTED_IDS: Array[StringName] = [
	&"ui_click", &"ui_window", &"ui_confirm", &"byte_talk", &"buy", &"unlock",
	&"amb_garage", &"amb_oficina", &"amb_datacenter", &"traffic", &"place", &"upgrade", &"alarm_ddos",
	&"pet_cat", &"pet_dog", &"pet_chick", &"pet_pig", &"pet_duck", &"pet_penguin",
	&"music_menu", &"music_room", &"music_ddos", &"music_victory",
]
## Mascotas que no tienen sonido a propósito (plan de audio: la tortuga es muda y el conejo casi no suena).
const SILENT_PETS: Array[StringName] = [&"conejo", &"tortuga"]
const MISSING_CATALOG := "user://test_audio_catalogo_faltante.json"
const SETTINGS_PATH := "user://test_audio_settings.cfg"

var _failures: PackedStringArray = []
var _audio: Node
var _settings: Node


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var save := root.get_node("SaveSystem")
	if save.call("is_using_real_save"):
		printerr("test_audio: corre la prueba con una partida alterna, p. ej.: -- --save-path=user://test_audio.cfg")
		quit(1)
		return
	_audio = root.get_node("AudioManager")
	_settings = root.get_node("Settings")

	_test_catalog()
	_test_buses()
	_test_missing_files()
	await _test_music()
	_test_ddos_and_victory()
	_test_pets_and_rooms()
	await _test_buttons()
	_test_settings()

	_check(not save.get("real_save_accessed"), "no se tocó la partida real")
	if _failures.is_empty():
		print("test_audio: OK")
		quit(0)
	else:
		for failure in _failures:
			printerr("FALLO: ", failure)
		quit(1)


func _test_catalog() -> void:
	var catalog: Dictionary = _audio.get("catalog")
	_check(catalog.size() == EXPECTED_IDS.size(), "el catálogo trae %d sonidos (%d)" % [EXPECTED_IDS.size(), catalog.size()])
	for id: StringName in EXPECTED_IDS:
		_check(_audio.call("has_sound", id), "el catálogo tiene %s" % id)
		var stream: AudioStream = _audio.call("get_stream", id)
		_check(stream != null, "existe el archivo de %s" % id)
		if stream == null:
			continue
		var entry: Dictionary = catalog[id]
		var bus: StringName = entry["bus"]
		_check(bus == &"Music" if String(id).begins_with("music_") else bus == &"SFX", "%s va en el bus correcto (%s)" % [id, bus])
		var loops: bool = entry["loop"]
		var ogg := stream as AudioStreamOggVorbis
		_check(ogg != null and ogg.loop == loops, "%s: loop=%s en el stream" % [id, loops])
	for role: StringName in [&"menu", &"cuarto", &"ddos", &"victoria"]:
		_check(_audio.call("has_sound", _audio.call("get_music_id", role)), "hay música para %s" % role)
	_check(not bool(catalog[&"music_victory"]["loop"]), "la victoria no repite")


func _test_buses() -> void:
	_check(AudioServer.get_bus_index(&"Music") >= 0, "existe el bus Music")
	_check(AudioServer.get_bus_index(&"SFX") >= 0, "existe el bus SFX")


## Un archivo que todavía no existe no truena: el sonido simplemente no se reproduce.
func _test_missing_files() -> void:
	var file := FileAccess.open(MISSING_CATALOG, FileAccess.WRITE)
	file.store_string(JSON.stringify({"sonidos": {
		"fantasma": {"archivo": "sfx/no_existe.ogg", "bus": "SFX", "volumen_db": 0.0, "loop": false},
		"musica_fantasma": {"archivo": "music/no_existe.ogg", "bus": "Music", "volumen_db": 0.0, "loop": true},
	}, "musica": {"menu": "musica_fantasma"}, "ambiente_por_cuarto": {"garage": "fantasma"}}))
	file.close()
	_check(_audio.call("load_catalog", MISSING_CATALOG), "carga un catálogo con archivos faltantes")
	_check(not _audio.call("play_sfx", &"fantasma"), "un efecto sin archivo no suena")
	_check(not _audio.call("play_sfx", &"fantasma"), "pedirlo otra vez tampoco falla")
	_check(not _audio.call("play_sfx", &"no_esta_en_el_catalogo"), "un id desconocido no suena")
	_audio.call("play_music", &"musica_fantasma")
	_check(_audio.get("current_music") == &"", "música sin archivo: no queda ninguna sonando")
	_audio.call("play_ambient", &"garage")
	_check(_audio.get("current_ambient") == &"", "ambiente sin archivo: no queda ninguno")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(MISSING_CATALOG))
	_check(_audio.call("load_catalog", "res://data/audio/sonidos.json"), "vuelve a cargar el catálogo real")


func _test_music() -> void:
	var fade: float = _audio.get("fade_seconds")
	_audio.call("play_music", &"music_menu")
	_audio.call("play_music", &"music_room")
	_check(_audio.get("current_music") == &"music_room", "la música actual es la del cuarto")
	await create_timer(fade + 0.3).timeout
	_check(_audio.call("get_playing_music_count") == 1, "tras el fundido solo suena un tema (%d)" % _audio.call("get_playing_music_count"))
	_audio.call("play_music", &"music_room")
	_check(_audio.call("get_playing_music_count") == 1, "pedir la misma música no la reinicia ni la duplica")
	_audio.call("stop_music")
	await create_timer(fade + 0.3).timeout
	_check(_audio.call("get_playing_music_count") == 0 and _audio.get("current_music") == &"", "stop_music apaga la música")


func _test_ddos_and_victory() -> void:
	var simulation := root.get_node("Simulation")
	_audio.set("base_music", &"music_room")
	_audio.call("play_music", &"music_room")
	simulation.emit_signal("bottleneck_changed", &"ddos", &"web")
	_check(_audio.get("ddos_active") and _audio.get("current_music") == &"music_ddos", "un DDoS cambia a la música tensa")
	simulation.emit_signal("bottleneck_changed", &"cpu", &"web")
	_check(not _audio.get("ddos_active") and _audio.get("current_music") == &"music_room", "al terminar el DDoS vuelve la música del cuarto")
	simulation.emit_signal("stage_completed", WaveReport.new())
	_check(_audio.get("current_music") == &"music_victory", "completar la etapa toca la victoria")
	# Al terminar el jingle (no repite) vuelve la música de fondo.
	var players: Array = _audio.get("_music_players")
	_audio.call("_on_music_finished", players[_audio.get("_active_music")])
	_check(_audio.get("current_music") == &"music_room", "después de la victoria regresa la música del cuarto")
	_audio.call("stop_music")


func _test_pets_and_rooms() -> void:
	var pet_sounds: Dictionary = _audio.get("pet_sounds")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/pets/mascotas.json"))
	for pet: Variant in (data as Dictionary).get("mascotas", []):
		var pet_id := StringName(str((pet as Dictionary).get("id", "")))
		if pet_id in SILENT_PETS:
			_check(not pet_sounds.has(pet_id), "%s no tiene sonido (a propósito)" % pet_id)
		else:
			_check(pet_sounds.has(pet_id) and _audio.call("play_pet", pet_id), "%s suena al acariciarlo" % pet_id)
	_check(not _audio.call("play_pet", &"tortuga"), "la tortuga es muda")
	var ambients: Dictionary = _audio.get("room_ambients")
	for room_id: StringName in [&"garage", &"oficina", &"data_center"]:
		_check(ambients.has(room_id), "el cuarto %s tiene ambiente" % room_id)
		_audio.call("play_ambient", room_id)
		_check(_audio.get("current_ambient") == ambients.get(room_id), "suena el ambiente de %s" % room_id)
	_audio.call("stop_ambient")
	_check(_audio.get("current_ambient") == &"", "stop_ambient lo apaga")


func _test_buttons() -> void:
	var button := Button.new()
	root.add_child(button)
	var quiet := Button.new()
	quiet.set_meta(&"sin_sonido", true)
	root.add_child(quiet)
	await process_frame
	var on_pressed := Callable(_audio, "_on_button_pressed")
	_check(button.pressed.is_connected(on_pressed), "un botón nuevo suena solo al pulsarlo")
	_check(not quiet.pressed.is_connected(on_pressed), "un botón con sin_sonido no suena")
	button.queue_free()
	quiet.queue_free()
	await process_frame


## Volúmenes del engranaje: se aplican a los buses, se guardan en settings.cfg y respetan el mute.
func _test_settings() -> void:
	_settings.set("settings_path", SETTINGS_PATH)
	_settings.call("set_music_volume", 0.3)
	_settings.call("set_sfx_volume", 0.6)
	_settings.call("set_sfx_muted", true)
	var music_bus := AudioServer.get_bus_index(&"Music")
	var sfx_bus := AudioServer.get_bus_index(&"SFX")
	_check(is_equal_approx(AudioServer.get_bus_volume_db(music_bus), linear_to_db(0.3)), "el volumen de música llega al bus")
	_check(AudioServer.is_bus_mute(sfx_bus), "silenciar efectos apaga el bus SFX")
	_check(_settings.call("save_settings"), "se guardan los ajustes")
	_settings.call("set_music_volume", 0.9)
	_settings.call("set_sfx_muted", false)
	_settings.call("load_settings")
	_check(is_equal_approx(float(_settings.get("music_volume")), 0.3), "el volumen de música se restaura")
	_check(bool(_settings.get("sfx_muted")), "el silencio de efectos se restaura")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	_settings.set("settings_path", "user://settings.cfg")
	_settings.call("load_settings")


func _check(condition: bool, message: String) -> void:
	if not condition:
		_failures.append(message)
