extends RefCounted
## Crowd sounds made of separate people: each voice is a glottal pulse train
## through four formant resonators gliding between vowels, each clapper a run
## of noise bursts with its own hand size; a crowd is many of them, everybody
## with their own pitch, size, start and length. (One sfxr noise source has
## none of that, so it reads as hiss.) Seeded: renders are reproducible.

const SAMPLE_RATE := 44100
## Samples between two updates of pitch, vowel and loudness.
const CONTROL_STEP := 32
## Formant frequencies (Hz) of an average adult; a voice's `size` scales them.
const VOWELS := {
	"ee": [300.0, 2200.0, 2900.0, 3500.0],
	"eh": [600.0, 1800.0, 2550.0, 3500.0],
	"ah": [780.0, 1250.0, 2550.0, 3500.0],
	"aw": [620.0, 920.0, 2500.0, 3400.0],
	"oh": [460.0, 800.0, 2450.0, 3400.0],
	"oo": [340.0, 760.0, 2300.0, 3300.0],
}
const BANDWIDTHS: Array[float] = [90.0, 110.0, 170.0, 260.0]
## Share of a glottal cycle the folds are open.
const OPEN_SHARE := 0.6
## A shout is brighter than speech: share of the previous sample taken off.
const SHOUT_EDGE := 0.85
## Air in a voice (range), against its pulses.
const BREATH := Vector2(0.05, 0.14)
## Echoes off the stage: [seconds, gain].
const ECHOES: Array[Vector2] = [Vector2(0.023, 0.22), Vector2(0.041, 0.17), Vector2(0.067, 0.12), Vector2(0.103, 0.08)]

var _rng := RandomNumberGenerator.new()


func _init(rng_seed: int) -> void:
	_rng.seed = rng_seed


## Mix `recipe` (see generate_crowd_sfx.gd) to mono samples.
func render(recipe: Dictionary) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(int(float(recipe.seconds) * SAMPLE_RATE))
	for group: Dictionary in recipe.get("voices", []):
		for i in int(group.count):
			_add_voice(out, group, i == 0 and group.get("leads", false))
	if recipe.has("claps"):
		var claps: Dictionary = recipe.claps
		for i in int(claps.count):
			_add_clapper(out, claps)
	return _finish(out)


func _between(r: Vector2) -> float:
	return _rng.randf_range(r.x, r.y)


## Piecewise linear value of `points` (evenly spaced) at `t` in 0..1.
static func _along(points: Array, t: float) -> float:
	var at := clampf(t, 0.0, 1.0) * (points.size() - 1)
	var i := mini(int(at), points.size() - 2)
	return lerpf(points[i], points[i + 1], at - i)


## One person shouting. `leads`: first in, and a little louder.
func _add_voice(out: PackedFloat32Array, g: Dictionary, leads: bool) -> void:
	var start := 0.0 if leads else _between(g.start)
	var seconds := _between(g.length)
	var base := _between(g.pitch)
	# Low voices come from big bodies: longer throats, lower formants.
	var size := remap(base, g.pitch.x, g.pitch.y, 0.88, 1.1) * _rng.randf_range(0.96, 1.04)
	var gain := 1.2 if leads else _rng.randf_range(0.35, 1.0)
	var bend := _rng.randf_range(0.85, 1.15)
	var breath := _between(g.get("breath", BREATH))
	var wobble_rate := _rng.randf_range(4.5, 6.5)
	var wobble_phase := _rng.randf() * TAU
	var glide: Array = g.vowels
	var tilt := _rng.randf_range(0.45, 1.0)  # one-pole: the far ones are duller

	var n := int(seconds * SAMPLE_RATE)
	var first := int(start * SAMPLE_RATE)
	var phase := _rng.randf()
	var step := 0.0
	var amp := 0.0
	var amp_to := 0.0
	var drift := 0.0
	var dull := 0.0
	var last := 0.0
	var edge: float = g.get("edge", SHOUT_EDGE)
	var a := [0.0, 0.0, 0.0, 0.0]
	var b := [0.0, 0.0, 0.0, 0.0]
	var c := [0.0, 0.0, 0.0, 0.0]
	var y1 := [0.0, 0.0, 0.0, 0.0]
	var y2 := [0.0, 0.0, 0.0, 0.0]
	for i in mini(n, out.size() - first):
		if i % CONTROL_STEP == 0:
			var t := float(i) / n
			drift = drift * 0.97 + _rng.randf_range(-0.004, 0.004)
			var semis: float = _along(g.contour, t) * bend
			var wobble := sin(wobble_phase + TAU * wobble_rate * i / SAMPLE_RATE) * 0.012
			step = base * pow(2.0, semis / 12.0) * (1.0 + wobble + drift) / SAMPLE_RATE
			amp_to = _along(g.loudness, t) * gain
			var at := clampf(t * float(g.get("vowel_speed", 1.0)), 0.0, 1.0) * (glide.size() - 1)
			var v := mini(int(at), glide.size() - 2)
			for k in 4:
				var f: float = lerpf(VOWELS[glide[v]][k], VOWELS[glide[v + 1]][k], at - v) * size
				var r := exp(-PI * BANDWIDTHS[k] / SAMPLE_RATE)
				c[k] = -r * r
				b[k] = 2.0 * r * cos(TAU * f / SAMPLE_RATE)
				a[k] = 1.0 - b[k] - c[k]
		amp += (amp_to - amp) / CONTROL_STEP
		phase += step
		if phase >= 1.0:
			phase -= 1.0
		var x := 0.0
		if phase < OPEN_SHARE:
			var o := phase / OPEN_SHARE
			x = 2.0 * o - 3.0 * o * o
			x += _rng.randf_range(-breath, breath)
		for k in 4:
			var y: float = a[k] * x + b[k] * y1[k] + c[k] * y2[k]
			y2[k] = y1[k]
			y1[k] = y
			x = y
		dull += (x - edge * last - dull) * tilt
		last = x
		out[first + i] += dull * amp


## One person clapping at their own pace; they start and stop when they like.
func _add_clapper(out: PackedFloat32Array, g: Dictionary) -> void:
	var at := _between(g.start)
	var stop := _between(g.stop)
	var gap := _between(g.gap)
	var tone := _between(g.tone)
	var gain := _rng.randf_range(0.3, 1.0)
	while at < stop:
		# The last claps get softer.
		var fade := clampf((stop - at) / 0.5, 0.35, 1.0)
		_add_clap(out, at, tone * _rng.randf_range(0.93, 1.07), gain * fade * _rng.randf_range(0.75, 1.0))
		at += gap * _rng.randf_range(0.9, 1.1)


## A sharp noise burst rung through the hollow of the hands.
func _add_clap(out: PackedFloat32Array, at: float, tone: float, gain: float) -> void:
	var first := int(at * SAMPLE_RATE)
	var decay := exp(-1.0 / (_rng.randf_range(0.004, 0.009) * SAMPLE_RATE))
	var r := exp(-PI * tone * 0.45 / SAMPLE_RATE)
	var b := 2.0 * r * cos(TAU * tone / SAMPLE_RATE)
	var c := -r * r
	var env := 1.0
	var y1 := 0.0
	var y2 := 0.0
	for i in mini(int(0.06 * SAMPLE_RATE), out.size() - first):
		var x := _rng.randf_range(-1.0, 1.0) * env
		env *= decay
		var y := (1.0 - r) * x + b * y1 + c * y2
		out[first + i] += (y - y2) * gain
		y2 = y1
		y1 = y


## Echoes, no rumble, and a short fade at the very end.
func _finish(dry: PackedFloat32Array) -> PackedFloat32Array:
	var out := dry.duplicate()
	for e in ECHOES:
		var d := int(e.x * SAMPLE_RATE)
		for i in range(d, dry.size()):
			out[i] += dry[i - d] * e.y
	var low := 0.0
	var fade := int(0.08 * SAMPLE_RATE)
	for i in out.size():
		low += (out[i] - low) * 0.015
		out[i] = (out[i] - low) * minf(float(out.size() - 1 - i) / fade, 1.0)
	return out
