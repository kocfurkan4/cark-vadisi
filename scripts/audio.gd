class_name Sfx
extends Node
## Gerçek ses kayıtları: müzik (Kevin MacLeod "Dreamer"), arayüz sesleri (Kenney, CC0),
## fabrika ortam sesi (OpenGameArt, CC0). Kodla ses üretilmez; dosya yoksa sessiz kalır.

const DIR := "res://assets/audio/"
const MUSIC := "dreamer.ogg"
const AMBIENT := "factory.ogg"
# oyun içi ad -> dosya (assets/audio/sfx/)
const SOUNDS := {
	"click": "click.ogg", "place": "place.ogg", "delete": "delete.ogg", "error": "error.ogg",
	"coin": "coin.ogg", "fanfare": "fanfare.ogg", "rotate": "rotate.ogg",
}

var music: AudioStreamPlayer
var ambient: AudioStreamPlayer
var players := []
var sounds := {}
var music_vol := 0.5
var sfx_vol := 0.8
var amb_vol := 0.25
var muted := false
var _next := 0


func _ready() -> void:
	for k in SOUNDS:
		var s = _load(DIR + "sfx/" + SOUNDS[k])
		if s:
			sounds[k] = s
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	music = AudioStreamPlayer.new()
	add_child(music)
	ambient = AudioStreamPlayer.new()
	add_child(ambient)
	call_deferred("_start")


func _load(path: String):
	if not ResourceLoader.exists(path):
		return null
	return load(path)


func _start() -> void:
	var m = _load(DIR + MUSIC)
	if m:
		if "loop" in m:
			m.loop = true
		music.stream = m
	var a = _load(DIR + AMBIENT)
	if a:
		if "loop" in a:
			a.loop = true
		ambient.stream = a
	_apply()


static func _db(v: float) -> float:
	return linear_to_db(maxf(v, 0.0001))


## Ses düzeylerini uygular; kısılan parça durur (pil için)
func _apply() -> void:
	for pair in [[music, music_vol], [ambient, amb_vol]]:
		var pl: AudioStreamPlayer = pair[0]
		var vol: float = 0.0 if muted else pair[1]
		pl.volume_db = _db(vol)
		if pl.stream == null:
			continue
		if vol > 0.001 and not pl.playing:
			pl.play()
		elif vol <= 0.001 and pl.playing:
			pl.stop()


func play(name: String) -> void:
	if muted or sfx_vol <= 0.001 or not sounds.has(name):
		return
	var p: AudioStreamPlayer = players[_next]
	_next = (_next + 1) % players.size()
	p.stream = sounds[name]
	p.volume_db = _db(sfx_vol)
	p.pitch_scale = randf_range(0.96, 1.04) if name in ["click", "place"] else 1.0
	p.play()


func set_levels(m: float, s: float, a: float, mute: bool) -> void:
	music_vol = m
	sfx_vol = s
	amb_vol = a
	muted = mute
	if music:
		_apply()


func set_music_vol(v: float) -> void:
	music_vol = v
	_apply()


func has_audio() -> bool:
	return not sounds.is_empty() or (music != null and music.stream != null)
