extends Node
## Music and menu sounds. There are no sound files: everything is made by code when the game starts.
## The music is a slow, soft space track (four chords with gentle bells on top) that loops
## seamlessly. It is built on a background thread, so the game does not wait for it.
## Volumes go through three audio buses: Master, Music and Effects.

const RATE := 16000
const LOOP_S := 32.0
const CHORDS := [[45, 52, 60, 67, 71], [41, 48, 57, 64], [48, 55, 64, 71], [43, 50, 59, 64]]   # MIDI notes
const BELLS := [69, 72, 74, 76, 79, 81, 84]   # A minor pentatonic, up high

var bell: AudioStreamPlayer      # the achievement chime
var bell_wav: AudioStreamWAV
var music: AudioStreamPlayer
var clicker: AudioStreamPlayer
var horns: AudioStreamPlayer   # the ending of a match
var thread: Thread
var win_wav: AudioStreamWAV = null
var end_wav: AudioStreamWAV = null
var ready_music: AudioStreamWAV = null


func _ready() -> void:
	for bus in ["Music", "Effects"]:
		if AudioServer.get_bus_index(bus) < 0:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, bus)
			AudioServer.set_bus_send(i, "Master")
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	add_child(music)
	clicker = AudioStreamPlayer.new()
	clicker.bus = "Effects"
	clicker.stream = make_click()
	add_child(clicker)
	horns = AudioStreamPlayer.new()
	horns.bus = "Effects"
	add_child(horns)
	bell = AudioStreamPlayer.new()
	bell.bus = "Effects"
	add_child(bell)
	thread = Thread.new()
	thread.start(make_all)


func _process(_delta: float) -> void:
	if thread != null and not thread.is_alive():
		ready_music = thread.wait_to_finish()
		thread = null
		music.stream = ready_music
		music.volume_db = -40.0
		music.play()
	if music.playing and music.volume_db < 0.0:   # fade in
		music.volume_db = minf(0.0, music.volume_db + _delta * 12.0)


func _exit_tree() -> void:
	if thread != null:
		thread.wait_to_finish()


func set_volumes(master: float, mus: float, sfx: float) -> void:
	for pair in [["Master", master], ["Music", mus], ["Effects", sfx]]:
		var i := AudioServer.get_bus_index(pair[0])
		if i >= 0:
			var v: float = pair[1]
			AudioServer.set_bus_mute(i, v <= 0.001)
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.001)))


func click() -> void:
	if clicker != null:
		clicker.play()


## Played with the title at the end of a match: a bright tune with firework pops if you won, a calm one if not.
func fanfare(won: bool) -> void:
	var wav := win_wav if won else end_wav
	if horns != null and wav != null:
		horns.stream = wav
		horns.play()


## A short bright chime when you get an achievement.
func award() -> void:
	if bell != null and bell_wav != null:
		bell.stream = bell_wav
		bell.play()


func make_all() -> AudioStreamWAV:
	bell_wav = make_tune([[0.0, 0.08, [72]], [0.09, 0.08, [76]], [0.18, 0.5, [79, 84]]], 1.3, true)
	win_wav = make_tune([[0.0, 0.16, [67, 60]], [0.18, 0.16, [67, 60]], [0.36, 0.16, [67, 60]], [0.54, 0.5, [72, 64, 55]], [1.06, 0.3, [70, 62, 58]],
		[1.38, 0.3, [74, 65, 58]], [1.7, 2.4, [76, 72, 67, 60, 48]]], 5.0, true)
	end_wav = make_tune([[0.0, 0.9, [64, 57, 45]], [0.8, 0.9, [67, 60, 48]], [1.6, 2.6, [69, 64, 57, 41]]], 4.6, false)
	return make_music()


## Notes are [start, length, MIDI notes]. Brassy when bright, soft when not.
func make_tune(notes: Array, secs: float, bright: bool) -> AudioStreamWAV:
	var n := int(RATE * secs)
	var buf := PackedFloat32Array()
	buf.resize(n)
	for nt in notes:
		var from := int(float(nt[0]) * RATE)
		var hold: float = nt[1]
		for m in nt[2]:
			var w := TAU * midi(m) / RATE
			for i in range(from, mini(n, from + int((hold + 0.7) * RATE))):
				var x := float(i - from) / RATE
				var e := minf(1.0, x * (45.0 if bright else 8.0)) * (exp(-x * 0.7) if x < hold else exp(-hold * 0.7 - (x - hold) * 7.0))
				var ph := w * (i - from) + 0.12 * sin(TAU * 5.5 * x) * minf(1.0, x)
				buf[i] += 0.085 * e * (sin(ph) + (0.5 * sin(ph * 2.0) + 0.33 * sin(ph * 3.0) + 0.2 * sin(ph * 4.0) if bright else 0.2 * sin(ph * 2.0)))
	if bright:   # soft pops of the fireworks
		var r := RandomNumberGenerator.new()
		r.seed = 3
		for at in [0.45, 1.3, 1.75, 2.15, 2.6, 3.0, 3.4, 3.85]:
			var low := 0.0
			for k in int(0.5 * RATE):
				var i := int(at * RATE) + k
				if i >= n:
					break
				low = lerpf(low, r.randf_range(-1.0, 1.0), 0.16)
				buf[i] += low * 0.5 * exp(-float(k) / RATE * 9.0)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		var fade := minf(1.0, float(n - i) / (RATE * 0.4))
		data.encode_s16(i * 2, int(clampf(buf[i] * fade, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


func is_music_playing() -> bool:
	return music != null and music.playing


func midi(n: int) -> float:
	return 440.0 * pow(2.0, (n - 69) / 12.0)


## A smooth 0 -> 1 -> 0 hill for a chord that lasts 10.5 seconds (2.5 s fade in and out).
func chord_env(x: float) -> float:
	if x < 0.0 or x > 10.5:
		return 0.0
	if x < 2.5:
		return 0.5 - 0.5 * cos(PI * x / 2.5)
	if x > 8.0:
		return 0.5 - 0.5 * cos(PI * (10.5 - x) / 2.5)
	return 1.0


func make_music() -> AudioStreamWAV:
	var n := int(RATE * LOOP_S)
	var buf := PackedFloat32Array()
	buf.resize(n)
	# pads: each chord fades in, holds and fades out; times wrap around, so the loop has no seam
	for c in CHORDS.size():
		var notes: Array = CHORDS[c]
		var t0 := c * 8.0
		for note in notes:
			var f := midi(note)
			var amp := 0.055 if note < 50 else 0.04
			for i in n:
				var tt := float(i) / RATE
				var x := fposmod(tt - t0, LOOP_S)
				if x > 10.5:
					continue
				var e := chord_env(x)
				# two voices a little out of tune make it shimmer, plus a soft octave on top
				var ph := TAU * f * x
				buf[i] += amp * e * (sin(ph) + sin(ph * 1.003) * 0.8 + sin(ph * 2.0) * 0.18) * (0.85 + 0.15 * sin(tt * 0.9 + note))
	# bells: a few quiet notes that ring and fade
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var bt := 1.0
	while bt < LOOP_S:
		var f := midi(BELLS[r.randi() % BELLS.size()])
		var start := int(bt * RATE)
		var length := int(3.0 * RATE)
		for k in length:
			var x := float(k) / RATE
			var e := exp(-x * 1.6) * minf(1.0, x * 200.0)
			var i := (start + k) % n
			buf[i] += 0.035 * e * (sin(TAU * f * x) + 0.25 * sin(TAU * f * 2.01 * x))
		bt += r.randf_range(1.5, 3.5)
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in n:
		data.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = 0
	w.loop_end = n
	return w


## A short soft "blip" for buttons.
func make_click() -> AudioStreamWAV:
	var rate := 22050
	var n := int(rate * 0.06)
	var data := PackedByteArray()
	data.resize(n * 2)
	var ph := 0.0
	for i in n:
		var x := float(i) / rate
		var f := lerpf(1300.0, 700.0, x / 0.06)
		ph += TAU * f / rate
		var e := exp(-x * 70.0) * minf(1.0, x * 2000.0)
		data.encode_s16(i * 2, int(sin(ph) * e * 0.35 * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.data = data
	return w
