## Placeholder sound effects, made from sine waves and noise when the game starts, so there are
## no audio files. Each sound has a shortest gap between plays: late waves have hundreds of
## stings a second, and playing them all would be a roar.
extends Node

const RATE := 22050
const VOICES := 12

## notes: [[start seconds, from Hz, to Hz, seconds, volume], ...]; noise: [seconds, volume]
const SOUNDS := {
	"sting":   {"notes": [[0.0, 900, 500, 0.05, 0.16]], "gap": 0.09},
	"pop":     {"notes": [[0.0, 320, 620, 0.07, 0.25]], "gap": 0.07},
	"thump":   {"notes": [[0.0, 150, 45, 0.22, 0.6]], "noise": [0.12, 0.22], "gap": 0.12},
	"zap":     {"notes": [[0.0, 1500, 300, 0.07, 0.13]], "noise": [0.05, 0.12], "gap": 0.12},
	"leak":    {"notes": [[0.0, 330, 300, 0.16, 0.45], [0.16, 247, 200, 0.26, 0.45]], "gap": 0.5},
	"buzz":    {"notes": [[0.0, 130, 170, 0.28, 0.3], [0.0, 137, 180, 0.28, 0.3]], "gap": 0.4},
	"drain":   {"notes": [[0.0, 1100, 1500, 0.12, 0.14]], "gap": 0.3},
	"combo":   {"notes": [[0.0, 660, 880, 0.1, 0.16]], "gap": 0.25},
	"build":   {"notes": [[0.0, 262, 262, 0.09, 0.4], [0.08, 392, 392, 0.14, 0.4]], "gap": 0.0},
	"upgrade": {"notes": [[0.0, 392, 392, 0.08, 0.35], [0.07, 523, 523, 0.08, 0.35], [0.14, 659, 659, 0.16, 0.35]], "gap": 0.0},
	"sell":    {"notes": [[0.0, 392, 392, 0.09, 0.35], [0.08, 262, 262, 0.14, 0.35]], "gap": 0.0},
	"paint":   {"notes": [[0.0, 520, 580, 0.06, 0.3]], "gap": 0.03},
	"honey":   {"notes": [[0.0, 520, 540, 0.22, 0.32], [0.0, 1040, 1060, 0.1, 0.1]], "gap": 0.0},
	"infuse":  {"notes": [[0.0, 440, 880, 0.3, 0.3], [0.1, 660, 1320, 0.3, 0.2]], "gap": 0.0},
	"no":      {"notes": [[0.0, 180, 160, 0.12, 0.35]], "gap": 0.1},
	"wave":    {"notes": [[0.0, 196, 196, 0.2, 0.4], [0.18, 294, 294, 0.35, 0.4]], "gap": 0.0},
	"clear":   {"notes": [[0.0, 523, 523, 0.12, 0.35], [0.1, 659, 659, 0.12, 0.35], [0.2, 784, 784, 0.3, 0.35]], "gap": 0.0},
	"level":   {"notes": [[0.0, 784, 784, 0.1, 0.3], [0.09, 1047, 1047, 0.22, 0.3]], "gap": 0.2},
	"crown":   {"notes": [[0.0, 392, 392, 0.14, 0.35], [0.12, 523, 523, 0.14, 0.35], [0.24, 659, 659, 0.14, 0.35], [0.36, 784, 784, 0.6, 0.35], [0.36, 523, 523, 0.6, 0.25]], "gap": 0.0},
	"lost":    {"notes": [[0.0, 330, 330, 0.25, 0.4], [0.22, 262, 262, 0.25, 0.4], [0.44, 196, 185, 0.7, 0.4]], "gap": 0.0},
}

## The setting the player cycles through: name and volume in dB
const LEVELS := [["on", -6.0], ["quiet", -18.0], ["off", -80.0]]

var level := 0
var _streams := {}
var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _last := {}  ## sound -> when it last played, in seconds


func _ready() -> void:
	for id in SOUNDS:
		_streams[id] = make(SOUNDS[id])
	for k in VOICES:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)


func play(id: String, pitch := 1.0) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if level == LEVELS.size() - 1 or now - float(_last.get(id, -10.0)) < float(SOUNDS[id].gap):
		return
	_last[id] = now
	var p := _players[_next]
	_next = (_next + 1) % VOICES
	p.stream = _streams[id]
	p.volume_db = LEVELS[level][1]
	# Repeated battle sounds vary a little, so they don't sound like a machine
	p.pitch_scale = randf_range(0.92, 1.08) if float(SOUNDS[id].gap) > 0.0 else pitch
	p.play()


func level_name() -> String:
	return LEVELS[level][0]


static func make(sound: Dictionary) -> AudioStreamWAV:
	var samples := mix(sound)
	var bytes := PackedByteArray()
	bytes.resize(samples.size() * 2)
	for k in samples.size():
		bytes.encode_s16(k * 2, roundi(clampf(samples[k], -1.0, 1.0) * 32000.0))
	var out := AudioStreamWAV.new()
	out.format = AudioStreamWAV.FORMAT_16_BITS
	out.mix_rate = RATE
	out.data = bytes
	return out


## The sound as samples from -1 to 1. Every note fades in over 4 ms and out to silence, so
## nothing clicks.
static func mix(sound: Dictionary) -> PackedFloat32Array:
	var noise: Array = sound.get("noise", [0.0, 0.0])
	var seconds := float(noise[0])
	for n in sound.notes:
		seconds = maxf(seconds, float(n[0]) + float(n[3]))
	var out := PackedFloat32Array()
	out.resize(ceili(seconds * RATE) + 1)
	for n in sound.notes:
		var count := int(float(n[3]) * RATE)
		var phase := 0.0
		for k in count:
			var t := float(k) / count
			phase += TAU * lerpf(float(n[1]), float(n[2]), t) / RATE
			var fade := minf(1.0, k / (0.004 * RATE)) * (1.0 - t) * (1.0 - t)
			out[int(float(n[0]) * RATE) + k] += (sin(phase) + 0.25 * sin(phase * 2.0)) * 0.8 * fade * float(n[4])
	var r := RandomNumberGenerator.new()
	r.seed = 1
	var hiss := int(float(noise[0]) * RATE)
	for k in hiss:
		var t := float(k) / hiss
		out[k] += r.randf_range(-1.0, 1.0) * minf(1.0, k / (0.004 * RATE)) * (1.0 - t) * (1.0 - t) * float(noise[1])
	return out
