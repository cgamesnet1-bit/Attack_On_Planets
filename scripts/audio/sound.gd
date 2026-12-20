extends Node
## Music and menu sounds. There are no sound files: everything is made by code when the game starts.
## The music is a slow, soft space track (four chords with gentle bells on top) that loops
## seamlessly. It is built on a background thread, so the game does not wait for it.
## Volumes go through three audio buses: Master, Music and Effects.

const RATE := 16000
const LOOP_S := 32.0
const CHORDS := [[45, 52, 60, 67, 71], [41, 48, 57, 64], [48, 55, 64, 71], [43, 50, 59, 64]]   # MIDI notes
const BELLS := [69, 72, 74, 76, 79, 81, 84]   # A minor pentatonic, up high

var music: AudioStreamPlayer
var clicker: AudioStreamPlayer
var thread: Thread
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
	thread = Thread.new()
	thread.start(make_music)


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
