class_name Sfx
extends Node
## Kodla üretilen sesler ve sakin bir müzik döngüsü (ses dosyası gerekmez).

const RATE := 22050

var music: AudioStreamPlayer
var players := []
var sounds := {}
var music_vol := 0.6
var sfx_vol := 0.8


func _ready() -> void:
	sounds["place"] = _make(0.09, func(t): return sin(TAU * lerpf(420.0, 260.0, t / 0.09) * t) * exp(-t * 40.0))
	sounds["delete"] = _make(0.14, func(t): return sin(TAU * lerpf(500.0, 160.0, t / 0.14) * t) * exp(-t * 18.0) * 0.8)
	sounds["click"] = _make(0.04, func(t): return sin(TAU * 1100.0 * t) * exp(-t * 90.0) * 0.6)
	sounds["coin"] = _make(0.25, func(t): return (sin(TAU * 1318.5 * t) if t < 0.07 else sin(TAU * 1760.0 * t)) * exp(-t * 14.0) * 0.6)
	sounds["fanfare"] = _make(0.9, _fanfare)
	for i in 6:
		var p := AudioStreamPlayer.new()
		add_child(p)
		players.append(p)
	music = AudioStreamPlayer.new()
	add_child(music)
	call_deferred("_start_music")


func _fanfare(t: float) -> float:
	var notes := [523.25, 659.25, 783.99, 1046.5]
	var i := mini(int(t / 0.13), 3)
	var lt := t - i * 0.13
	return (sin(TAU * notes[i] * t) + 0.4 * sin(TAU * notes[i] * 2.0 * t)) * exp(-lt * (6.0 if i == 3 else 12.0)) * 0.45


func _make(dur: float, f: Callable) -> AudioStreamWAV:
	var n := int(dur * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var v := clampf(f.call(float(i) / RATE), -1.0, 1.0)
		data.encode_s16(i * 2, int(v * 30000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


## Pentatonik, yumuşak bir arpej + bas: 9.6 sn döngü
func _start_music() -> void:
	var beat := 0.3
	var steps := 32
	var n := int(beat * steps * RATE)
	var data := PackedByteArray()
	data.resize(n * 2)
	var scale := [261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 587.33, 659.25]
	var pattern := [0, 2, 4, 5, 4, 2, 3, 1, 0, 2, 4, 6, 5, 4, 2, 3, 1, 3, 5, 7, 6, 5, 3, 2, 0, 4, 5, 4, 2, 1, 2, 0]
	var bass := [130.81, 130.81, 110.0, 110.0, 146.83, 146.83, 98.0, 98.0]
	for i in n:
		var t := float(i) / RATE
		var k := int(t / beat) % steps
		var lt := fmod(t, beat)
		var f: float = scale[pattern[k]]
		var v := sin(TAU * f * t) * exp(-lt * 7.0) * 0.22
		v += sin(TAU * f * 2.0 * t) * exp(-lt * 12.0) * 0.05
		var bf: float = bass[(k / 4) % 8]
		v += sin(TAU * bf * t) * 0.1 * (0.6 + 0.4 * sin(TAU * t / (beat * 4)))
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	music.stream = w
	set_music_vol(music_vol)
	music.play()


func play(name: String) -> void:
	if sfx_vol <= 0.01 or not sounds.has(name):
		return
	for p in players:
		if not p.playing:
			p.stream = sounds[name]
			p.volume_db = linear_to_db(sfx_vol)
			p.play()
			return


func set_music_vol(v: float) -> void:
	music_vol = v
	if music:
		music.volume_db = linear_to_db(maxf(v, 0.0001)) - 6.0
		music.stream_paused = v <= 0.01
