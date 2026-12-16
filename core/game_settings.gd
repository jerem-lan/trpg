class_name GameSettings
extends RefCounted
## Réglages du joueur (plein écran, volumes), enregistrés dans user://settings.cfg.
## 100 % statique : aucun autoload à ajouter. Appelle ensure_loaded() au démarrage d'un menu.
##
## Trois bus audio : Master, Music, SFX. Music et SFX sont créés ici s'ils n'existent pas,
## donc les futurs sons n'ont qu'à choisir le bus "Music" ou "SFX" dans leur AudioStreamPlayer.

const SETTINGS_PATH: String = "user://settings.cfg"
const BUS_MASTER: StringName = &"Master"
const BUS_MUSIC: StringName = &"Music"
const BUS_SFX: StringName = &"SFX"

static var fullscreen: bool = false
static var master_volume: float = 0.8
static var music_volume: float = 0.8
static var sfx_volume: float = 0.8
static var _loaded: bool = false


## Charge le fichier (une seule fois) et applique les réglages.
static func ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var config: ConfigFile = ConfigFile.new()
	if config.load(SETTINGS_PATH) == OK:
		fullscreen = bool(config.get_value("display", "fullscreen", fullscreen))
		master_volume = clampf(float(config.get_value("audio", "master", master_volume)), 0.0, 1.0)
		music_volume = clampf(float(config.get_value("audio", "music", music_volume)), 0.0, 1.0)
		sfx_volume = clampf(float(config.get_value("audio", "sfx", sfx_volume)), 0.0, 1.0)
	apply()


static func save() -> void:
	var config: ConfigFile = ConfigFile.new()
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("audio", "master", master_volume)
	config.set_value("audio", "music", music_volume)
	config.set_value("audio", "sfx", sfx_volume)
	config.save(SETTINGS_PATH)


static func apply() -> void:
	DisplayServer.window_set_mode(
			DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	_ensure_bus(BUS_MUSIC)
	_ensure_bus(BUS_SFX)
	_apply_volume(BUS_MASTER, master_volume)
	_apply_volume(BUS_MUSIC, music_volume)
	_apply_volume(BUS_SFX, sfx_volume)


static func set_fullscreen(value: bool) -> void:
	fullscreen = value
	apply()


static func set_volume(bus: StringName, value: float) -> void:
	value = clampf(value, 0.0, 1.0)
	match bus:
		BUS_MASTER:
			master_volume = value
		BUS_MUSIC:
			music_volume = value
		BUS_SFX:
			sfx_volume = value
	apply()


static func get_volume(bus: StringName) -> float:
	match bus:
		BUS_MUSIC:
			return music_volume
		BUS_SFX:
			return sfx_volume
	return master_volume


static func _ensure_bus(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) != -1:
		return
	AudioServer.add_bus()
	var index: int = AudioServer.bus_count - 1
	AudioServer.set_bus_name(index, bus_name)
	AudioServer.set_bus_send(index, BUS_MASTER)


static func _apply_volume(bus_name: StringName, linear: float) -> void:
	var index: int = AudioServer.get_bus_index(bus_name)
	if index == -1:
		return
	AudioServer.set_bus_mute(index, linear <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(linear, 0.001)))
