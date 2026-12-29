extends "res://tools/crowd/crowd_synth.gd"
## A choir in a big hall: the crowd's voices singing held notes together,
## small bells over them, and a long reverb (generate_choir_sfx.gd).
## recipe.bells: [[start (s), pitch (Hz), gain, ring (s)]...].

## Feedback delays (s) of the hall's reverb and its two diffusers.
const HALL: Array[float] = [0.0437, 0.0411, 0.0371, 0.0297, 0.0503, 0.0557]
const DIFFUSERS: Array[float] = [0.005, 0.0017]
## Seconds the hall takes to fall by 60 dB, how much of it is mixed in, and how
## dull its echoes get (one-pole).
const HALL_SECONDS := 3.2
const HALL_MIX := 0.42
const HALL_DULL := 0.35
## Partials of a small bell: [ratio, gain, share of its ring].
const BELL_PARTIALS: Array[Vector3] = [Vector3(1.0, 1.0, 1.0), Vector3(2.0, 0.5, 0.6), Vector3(3.01, 0.22, 0.35),
		Vector3(4.2, 0.1, 0.2)]
const FADE_SECONDS := 0.9


func render(recipe: Dictionary) -> PackedFloat32Array:
	_bells = recipe.get("bells", [])
	return super(recipe)


var _bells: Array = []


func _finish(dry: PackedFloat32Array) -> PackedFloat32Array:
	# Bells against the voices' own peak, whatever the size of the choir.
	var peak := 0.0001
	for x in dry:
		peak = maxf(peak, absf(x))
	for b: Array in _bells:
		_add_bell(dry, b[0], b[1], float(b[2]) * peak, b[3])
	var wet := PackedFloat32Array()
	wet.resize(dry.size())
	for d in HALL:
		var n := int(d * SAMPLE_RATE)
		var line := PackedFloat32Array()
		line.resize(n)
		var back := pow(10.0, -3.0 * d / HALL_SECONDS)
		var dull := 0.0
		for i in dry.size():
			var at := i % n
			var y := line[at]
			dull += (y - dull) * (1.0 - HALL_DULL)
			line[at] = dry[i] + dull * back
			wet[i] += y / HALL.size()
	for d in DIFFUSERS:
		var n := int(d * SAMPLE_RATE)
		var line := PackedFloat32Array()
		line.resize(n)
		for i in wet.size():
			var at := i % n
			var y := line[at] - 0.7 * wet[i]
			line[at] = wet[i] + 0.7 * y
			wet[i] = y
	var low := 0.0
	var fade := int(FADE_SECONDS * SAMPLE_RATE)
	for i in dry.size():
		var x := dry[i] * (1.0 - HALL_MIX) + wet[i] * HALL_MIX * 2.0
		low += (x - low) * 0.012
		dry[i] = (x - low) * minf(float(dry.size() - 1 - i) / fade, 1.0)
	return dry


func _add_bell(out: PackedFloat32Array, start: float, pitch: float, gain: float, ring: float) -> void:
	var first := int(start * SAMPLE_RATE)
	for p in BELL_PARTIALS:
		var step := TAU * pitch * p.x / SAMPLE_RATE
		var decay := pow(0.001, 1.0 / (ring * p.z * SAMPLE_RATE))
		var env := gain * p.y
		for i in mini(int(ring * p.z * SAMPLE_RATE), out.size() - first):
			out[first + i] += sin(step * i) * env * minf(i / 60.0, 1.0)
			env *= decay
