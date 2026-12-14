extends Node
## Pre-rendered WAV samples work in both native Godot and single-thread Web exports.

const NAMES = [
	"select",
	"fire",
	"ice",
	"lightning",
	"water",
	"air",
	"earth",
	"build",
	"upgrade",
	"sell",
	"kill",
	"leak",
	"wave",
	"clear",
	"won",
	"lost"
]
var players: Array[AudioStreamPlayer] = []
var samples: Dictionary = {}
var last_played: Dictionary = {}
var music = AudioStreamPlayer.new()
var enabled = true
var music_enabled = true
var cursor = 0


func _exit_tree() -> void:
	for player in players:
		player.stop()
	music.stop()


func _ready() -> void:
	for name in NAMES:
		samples[name] = load("res://assets/audio/" + name + ".wav")
	for _i in range(12):
		var player = AudioStreamPlayer.new()
		player.volume_db = -12
		add_child(player)
		players.append(player)
	music.stream = load("res://assets/audio/forest.wav")
	music.stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	music.stream.loop_end = int(music.stream.get_length() * music.stream.mix_rate)
	music.volume_db = -24
	add_child(music)


func set_preferences(sound: bool, music_on: bool) -> void:
	enabled = sound
	music_enabled = music_on
	if not enabled:
		for player in players:
			player.stop()
	music.volume_db = -24 if music_enabled else -80


func start_music() -> void:
	if not music.playing:
		music.play()


func play(name: String) -> void:
	if not enabled or not samples.has(name) or players.is_empty():
		return
	var now = Time.get_ticks_msec()
	var throttle = 90 if name in ["fire", "ice", "lightning", "water", "air", "earth", "kill"] else 30
	if now - int(last_played.get(name, -1000)) < throttle:
		return
	last_played[name] = now
	var player: AudioStreamPlayer = players[cursor]
	cursor = (cursor + 1) % players.size()
	player.stream = samples[name]
	player.play()
