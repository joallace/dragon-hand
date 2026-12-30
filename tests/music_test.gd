extends Node
## Headless test for the music player: StrudelSynth (native/strudel/src/synth.c),
## StrudelEngine (Strudel code -> events -> synth) and the Music autoload.
##   godot --headless res://tests/music_test.tscn
## Skips (PASS) when the extension library isn't built for this platform.
## It checks signals (pitch, level, silence, determinism), not how it sounds:
## listen with tools/music_render.tscn.

const RATE := 44100
## Event record layout (native/strudel/src/synth.h).
enum F { START, DURATION, SOURCE, FREQ, GAIN, ATTACK, DECAY, SUSTAIN, RELEASE, CUTOFF, RESONANCE,
	HCUTOFF, HRESONANCE, LPENV, LPATTACK, LPDECAY, LPSUSTAIN, LPRELEASE, PAN, DELAY, DELAYTIME,
	DELAYFEEDBACK, ROOM, ROOMSIZE, FMI, FMH, VIB, VIBMOD, SHAPE, CRUSH, NOISE,
	UNISON, DETUNE, SPREAD, PW, PWRATE, PWSWEEP,
	PENV, PATTACK, PDECAY, PSUSTAIN, PRELEASE, PANCHOR, PCURVE,
	FMENV, FMATTACK, FMDECAY, FMSUSTAIN, FMRELEASE,
	ORBIT, DUCKORBIT, DUCKATTACK, DUCKDEPTH,
	TREMRATE, TREMDEPTH, TREMSHAPE, TREMSKEW, TREMPHASE, RESERVED, COUNT }
enum Src { SINE, SAWTOOTH, SQUARE, TRIANGLE, WHITE, PINK, BROWN, SUPERSAW, PULSE,
	BD = 16, SD, HH, OH, CP, RIM, LT, MT, HT, CR, RD, SBD, CHOIR_AH = 32, CHOIR_OH }
const MAX_VOICES := 128
## Master limiter ceiling (synth.c LIMIT_CEILING, -1 dBFS) plus rounding.
const LIMIT_CEILING := 0.9
const SILENCE := 1e-4
const DEMO := "res://data/music/demo.strudel"
const SIGNAL_TIMEOUT_MSEC := 5000
## 120 cycles per minute, one kick per cycle; the `_$:` line is muted.
const KICK_SONG := """setcpm(120)
const kick = s("bd")
$: kick
_$: s("hh*16")
"""
const AUDIO_SETTLE_FRAMES := 10
const STOP_SETTLE_FRAMES := 30

var _failures := 0
var _events: Array = []  # [ok, message] from the engine / autoload under test
var _released: Array = []  # [start, source, frequency] of every event the engine handed the synth


func _ready() -> void:
	if not StrudelEngine.available():
		print("PASS music_test skipped: strudel extension not built")
		get_tree().quit(0)
		return
	_test_synth_tone()
	_test_synth_sources()
	_test_synth_shaping()
	_test_synth_extras()
	_test_synth_samples()
	_test_synth_robustness()
	_test_runtime_limits()
	await _test_engine()
	await _test_autoload()
	print("music_test: %s" % ("FAIL" if _failures > 0 else "PASS"))
	get_tree().quit(1 if _failures > 0 else 0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
	print("%s %s" % ["PASS" if ok else "FAIL", what])


func _synth() -> RefCounted:
	var synth: RefCounted = ClassDB.instantiate(&"StrudelSynth")
	synth.setup(RATE)
	return synth


## One event record; `fields` overrides the defaults (F index -> value).
func _event(start: float, source: int, fields: Dictionary = {}) -> PackedFloat64Array:
	var r := PackedFloat64Array()
	r.resize(F.COUNT)
	r[F.START] = start
	r[F.DURATION] = 0.5
	r[F.SOURCE] = source
	r[F.FREQ] = 440.0
	r[F.GAIN] = 0.5
	r[F.ATTACK] = 0.01
	r[F.DECAY] = 0.01
	r[F.SUSTAIN] = 1.0
	r[F.RELEASE] = 0.01
	r[F.RESONANCE] = 1.0
	r[F.HRESONANCE] = 1.0
	r[F.PAN] = 0.5
	r[F.DELAYTIME] = -1.0
	r[F.DELAYFEEDBACK] = -1.0
	r[F.ROOMSIZE] = -1.0
	r[F.FMH] = 1.0
	for key in fields:
		r[key] = fields[key]
	return r


func _seconds(s: float) -> int:
	return int(s * RATE)


func _peak(frames: PackedVector2Array, from: int = 0, to: int = -1) -> float:
	var peak := 0.0
	for i in range(from, frames.size() if to < 0 else to):
		peak = maxf(peak, maxf(absf(frames[i].x), absf(frames[i].y)))
	return peak


func _rms(frames: PackedVector2Array, from: int = 0, to: int = -1) -> float:
	var end := frames.size() if to < 0 else to
	var sum := 0.0
	for i in range(from, end):
		sum += frames[i].x * frames[i].x + frames[i].y * frames[i].y
	return sqrt(sum / maxf((end - from) * 2.0, 1.0))


## Frequency from upward zero crossings of the left channel.
func _frequency(frames: PackedVector2Array, from: int, to: int) -> float:
	var crossings := 0
	for i in range(from + 1, to):
		if frames[i - 1].x < 0.0 and frames[i].x >= 0.0:
			crossings += 1
	return crossings * float(RATE) / (to - from)


## RMS of the sample-to-sample difference: a rough measure of treble.
func _brightness(frames: PackedVector2Array) -> float:
	var sum := 0.0
	for i in range(1, frames.size()):
		var d := frames[i].x - frames[i - 1].x
		sum += d * d
	return sqrt(sum / frames.size())


func _render_one(record: PackedFloat64Array, seconds: float = 1.0) -> PackedVector2Array:
	var synth := _synth()
	synth.schedule(record)
	return synth.render(_seconds(seconds))


func _test_synth_tone() -> void:
	var synth := _synth()
	_check(synth.get_event_fields() == F.COUNT, "event layout has %d fields" % F.COUNT)
	synth.schedule(_event(0.0, Src.SINE))
	_check(synth.get_pending_events() == 1, "event queued")
	var out: PackedVector2Array = synth.render(_seconds(1.0))
	_check(is_equal_approx(synth.get_time(), 1.0), "clock advanced 1 s")
	var freq := _frequency(out, _seconds(0.1), _seconds(0.4))
	_check(absf(freq - 440.0) < 5.0, "sine at 440 Hz (measured %.1f)" % freq)
	# gain 0.5, centre pan = cos(45 deg) per channel.
	var expected := 0.5 * sqrt(0.5)
	var peak := _peak(out, _seconds(0.1), _seconds(0.4))
	_check(absf(peak - expected) < 0.01, "sustain level %.3f (expected %.3f)" % [peak, expected])
	_check(_peak(out, 0, _seconds(0.002)) < expected * 0.5, "attack ramps in")
	_check(_peak(out, _seconds(0.52)) < SILENCE, "silent after the release")
	_check(synth.get_active_voices() == 0, "voice freed")

	for wave: int in [Src.SAWTOOTH, Src.SQUARE, Src.TRIANGLE]:
		var w := _render_one(_event(0.0, wave, {F.FREQ: 220.0}))
		var measured := _frequency(w, _seconds(0.1), _seconds(0.4))
		_check(absf(measured - 220.0) < 4.0, "waveform %d at 220 Hz (measured %.1f)" % [wave, measured])

	var late := _synth()
	late.render(_seconds(0.5))
	late.schedule(_event(0.1, Src.SINE))
	_check(_peak(late.render(_seconds(0.1))) > 0.1, "an event in the past starts right away")


func _test_synth_sources() -> void:
	for source: int in [Src.WHITE, Src.PINK, Src.BROWN, Src.BD, Src.SD, Src.HH, Src.OH, Src.CP,
			Src.RIM, Src.LT, Src.MT, Src.HT, Src.CR, Src.RD]:
		var out := _render_one(_event(0.0, source, {F.GAIN: 0.8, F.FREQ: 0.0}), 3.0)
		var peak := _peak(out)
		_check(peak > 0.02 and peak <= 1.0, "source %d sounds (peak %.3f)" % [source, peak])
		if source >= Src.BD:
			_check(_peak(out, _seconds(2.5)) < SILENCE, "drum %d dies out" % source)
	var kick := _render_one(_event(0.0, Src.BD, {F.GAIN: 0.8}), 1.0)
	var tail := _frequency(kick, _seconds(0.15), _seconds(0.35))
	_check(tail > 35.0 and tail < 70.0, "kick settles near 48 Hz (measured %.1f)" % tail)
	_check(_peak(_render_one(_event(0.0, 99))) < SILENCE, "unknown source is silent")


func _test_synth_shaping() -> void:
	var open := _render_one(_event(0.0, Src.SAWTOOTH, {F.FREQ: 220.0}))
	var closed := _render_one(_event(0.0, Src.SAWTOOTH, {F.FREQ: 220.0, F.CUTOFF: 300.0}))
	_check(_brightness(closed) < _brightness(open) * 0.3, "low-pass removes treble")
	var swept := _render_one(_event(0.0, Src.SAWTOOTH, {F.FREQ: 220.0, F.CUTOFF: 300.0, F.LPENV: 4.0,
			F.LPATTACK: 0.005, F.LPDECAY: 0.1, F.LPSUSTAIN: 1.0, F.LPRELEASE: 0.1}))
	_check(_brightness(swept) > _brightness(closed) * 2.0, "filter envelope opens the low-pass")
	var thin := _render_one(_event(0.0, Src.SINE, {F.FREQ: 110.0, F.HCUTOFF: 2000.0}))
	_check(_rms(thin) < _rms(_render_one(_event(0.0, Src.SINE, {F.FREQ: 110.0}))) * 0.1, "high-pass removes bass")

	var left := _render_one(_event(0.0, Src.SINE, {F.PAN: 0.0}))
	var right_peak := 0.0
	for f in left:
		right_peak = maxf(right_peak, absf(f.y))
	_check(right_peak < SILENCE and _peak(left) > 0.4, "pan 0 is left only")

	var dry := _render_one(_event(0.0, Src.SINE, {F.DURATION: 0.1}))
	var echo := _render_one(_event(0.0, Src.SINE, {F.DURATION: 0.1, F.DELAY: 1.0, F.DELAYTIME: 0.25,
			F.DELAYFEEDBACK: 0.0}))
	_check(_peak(dry, _seconds(0.26), _seconds(0.34)) < SILENCE, "no echo without a delay send")
	_check(_peak(echo, _seconds(0.26), _seconds(0.34)) > 0.2, "delay repeats the note 0.25 s later")
	_check(_peak(echo, _seconds(0.52), _seconds(0.6)) < SILENCE, "no second repeat at feedback 0")
	var wet := _render_one(_event(0.0, Src.SINE, {F.DURATION: 0.1, F.ROOM: 1.0, F.ROOMSIZE: 0.8}), 2.0)
	var tail := _rms(wet, _seconds(0.3), _seconds(0.6))
	_check(tail > 0.001 and tail < 0.2, "reverb tail after the note (rms %.4f)" % tail)

	var vib := _render_one(_event(0.0, Src.SINE, {F.VIB: 6.0, F.VIBMOD: 1.0}))
	var fm := _render_one(_event(0.0, Src.SINE, {F.FMI: 3.0, F.FMH: 2.0}))
	var shaped := _render_one(_event(0.0, Src.SINE, {F.SHAPE: 0.8}))
	var crushed := _render_one(_event(0.0, Src.SINE, {F.CRUSH: 3.0}))
	var plain := _render_one(_event(0.0, Src.SINE))
	_check(vib != plain and _peak(vib) > 0.3, "vibrato changes the tone")
	_check(_brightness(fm) > _brightness(plain) * 1.5, "FM adds harmonics")
	_check(_rms(shaped) > _rms(plain) * 1.2, "waveshaper drives the signal")
	_check(_brightness(crushed) > _brightness(plain) * 1.2, "bit crush adds steps")


## Controls added for the music pipeline (supersaw, pulse, pitch / FM
## envelopes, sbd, ducking, tremolo, voice stealing, master limiter).
func _test_synth_extras() -> void:
	var saw := _render_one(_event(0.0, Src.SUPERSAW, {F.FREQ: 220.0, F.UNISON: 5.0, F.DETUNE: 0.18,
			F.SPREAD: 0.6}))
	# Lanes start at random phases, so count crossings on the fundamental only.
	var fundamental := _render_one(_event(0.0, Src.SUPERSAW, {F.FREQ: 220.0, F.UNISON: 5.0, F.DETUNE: 0.18,
			F.CUTOFF: 300.0, F.RESONANCE: 0.7}))
	var measured := _frequency(fundamental, _seconds(0.1), _seconds(0.4))
	_check(absf(measured - 220.0) < 8.0, "supersaw centred on 220 Hz (measured %.1f)" % measured)
	var side := 0.0
	for i in range(_seconds(0.1), _seconds(0.4)):
		side = maxf(side, absf(saw[i].x - saw[i].y))
	_check(side > 0.05, "supersaw spread differs left / right (%.3f)" % side)
	var mono := _render_one(_event(0.0, Src.SUPERSAW, {F.FREQ: 220.0, F.UNISON: 5.0, F.DETUNE: 0.18}))
	var mono_side := 0.0
	for f in mono:
		mono_side = maxf(mono_side, absf(f.x - f.y))
	_check(mono_side < SILENCE, "supersaw without spread is centred")
	var one := _render_one(_event(0.0, Src.SAWTOOTH, {F.FREQ: 220.0}))
	_check(_rms(saw) > _rms(one) * 0.5 and _rms(saw) < _rms(one) * 2.0,
			"supersaw about as loud as one saw (%.3f vs %.3f)" % [_rms(saw), _rms(one)])

	var wide := _render_one(_event(0.0, Src.PULSE, {F.FREQ: 220.0, F.PW: 0.5}))
	var narrow := _render_one(_event(0.0, Src.PULSE, {F.FREQ: 220.0, F.PW: 0.1}))
	measured = _frequency(wide, _seconds(0.1), _seconds(0.4))
	_check(absf(measured - 220.0) < 4.0, "pulse at 220 Hz (measured %.1f)" % measured)
	_check(_brightness(narrow) > _brightness(wide) * 0.9 and narrow != wide, "pulse width changes the tone")
	var swept := _render_one(_event(0.0, Src.PULSE, {F.FREQ: 220.0, F.PW: 0.5, F.PWRATE: 3.0, F.PWSWEEP: 0.6}))
	_check(swept != wide, "pulse width LFO moves the width")

	# Pitch envelope: an octave up at the start, back to the note by 0.3 s.
	var drop := _render_one(_event(0.0, Src.SINE, {F.FREQ: 220.0, F.PENV: 12.0, F.PATTACK: 0.001,
			F.PDECAY: 0.15, F.PSUSTAIN: 0.0, F.PRELEASE: 0.01}))
	var early := _frequency(drop, 0, _seconds(0.03))
	var late := _frequency(drop, _seconds(0.3), _seconds(0.45))
	_check(early > 330.0 and absf(late - 220.0) < 5.0, "pitch envelope drops %.0f -> %.0f Hz" % [early, late])
	var anchored := _render_one(_event(0.0, Src.SINE, {F.FREQ: 220.0, F.PENV: 12.0, F.PATTACK: 0.2,
			F.PDECAY: 0.001, F.PSUSTAIN: 1.0, F.PRELEASE: 0.001, F.PANCHOR: 1.0}))
	var rise := _frequency(anchored, 0, _seconds(0.05))
	_check(rise < 180.0, "anchor 1 starts below the note and rises (%.0f Hz)" % rise)

	# An exponential curve shapes the ramps, not the levels: the held pitch
	# stays on the note when the anchor is the sustain level.
	var held := _render_one(_event(0.0, Src.SINE, {F.FREQ: 220.0, F.PENV: 12.0, F.PATTACK: 0.01,
			F.PDECAY: 0.05, F.PSUSTAIN: 0.5, F.PRELEASE: 0.01, F.PANCHOR: 0.5, F.PCURVE: 1.0}))
	var held_freq := _frequency(held, _seconds(0.2), _seconds(0.45))
	_check(absf(held_freq - 220.0) < 4.0, "exponential pitch envelope holds the note (%.1f Hz)" % held_freq)
	# A non-harmonic ratio: with a harmonic one, folded sidebands make the
	# brightness depend on the phase the envelopes leave, not just the index.
	var fm_lin := _render_one(_event(0.0, Src.SINE, {F.FREQ: 220.0, F.FMI: 4.0, F.FMH: 1.41, F.FMENV: 2.0,
			F.FMATTACK: 0.001, F.FMDECAY: 0.05, F.FMSUSTAIN: 0.5, F.FMRELEASE: 0.01}))
	var fm_exp := _render_one(_event(0.0, Src.SINE, {F.FREQ: 220.0, F.FMI: 4.0, F.FMH: 1.41, F.FMENV: 1.0,
			F.FMATTACK: 0.001, F.FMDECAY: 0.05, F.FMSUSTAIN: 0.5, F.FMRELEASE: 0.01}))
	var lin_tail := _brightness(fm_lin.slice(_seconds(0.2), _seconds(0.45)))
	var exp_tail := _brightness(fm_exp.slice(_seconds(0.2), _seconds(0.45)))
	_check(absf(exp_tail - lin_tail) < lin_tail * 0.05, "exponential FM envelope sustains at fmsustain (%.4f vs %.4f)"
			% [exp_tail, lin_tail])

	var kick := _render_one(_event(0.0, Src.SBD, {F.FREQ: 43.65, F.GAIN: 0.8, F.DECAY: 0.5, F.PENV: 36.0,
			F.PDECAY: 0.5}), 2.0)
	_check(_peak(kick) > 0.2 and _peak(kick, _seconds(1.5)) < SILENCE, "sbd thumps and dies out (peak %.2f)" % _peak(kick))
	_check(_frequency(kick, 0, _seconds(0.02)) > _frequency(kick, _seconds(0.3), _seconds(0.5)), "sbd pitch falls")

	var fm_env := _render_one(_event(0.0, Src.SINE, {F.FREQ: 220.0, F.FMI: 4.0, F.FMH: 2.0, F.FMENV: 2.0,
			F.FMATTACK: 0.001, F.FMDECAY: 0.1, F.FMSUSTAIN: 0.0, F.FMRELEASE: 0.01}))
	_check(_brightness(fm_env.slice(0, _seconds(0.05))) > _brightness(fm_env.slice(_seconds(0.3), _seconds(0.45))) * 1.5,
			"FM envelope: bright attack, plain tail")

	# Ducking: a pad on orbit 2, a kick on orbit 1 ducking orbit 2.
	var duck := _synth()
	var song := PackedFloat64Array()
	song.append_array(_event(0.0, Src.SINE, {F.FREQ: 330.0, F.DURATION: 1.0, F.ORBIT: 2.0}))
	song.append_array(_event(0.5, Src.RIM, {F.GAIN: 0.01, F.ORBIT: 1.0, F.DUCKORBIT: 4.0, F.DUCKATTACK: 0.2,
			F.DUCKDEPTH: 1.0}))
	duck.schedule(song)
	var ducked: PackedVector2Array = duck.render(_seconds(1.0))
	var before := _rms(ducked, _seconds(0.4), _seconds(0.5))
	var dip := _rms(ducked, _seconds(0.5), _seconds(0.53))
	var after := _rms(ducked, _seconds(0.75), _seconds(0.85))
	_check(dip < before * 0.3 and after > before * 0.9, "duck dips orbit 2 and recovers (%.3f %.3f %.3f)"
			% [before, dip, after])
	var other := _synth()
	song = PackedFloat64Array()
	song.append_array(_event(0.0, Src.SINE, {F.FREQ: 330.0, F.DURATION: 1.0, F.ORBIT: 3.0}))
	song.append_array(_event(0.5, Src.RIM, {F.GAIN: 0.01, F.DUCKORBIT: 4.0, F.DUCKATTACK: 0.2, F.DUCKDEPTH: 1.0}))
	other.schedule(song)
	var untouched: PackedVector2Array = other.render(_seconds(1.0))
	_check(_rms(untouched, _seconds(0.5), _seconds(0.53)) > _rms(untouched, _seconds(0.4), _seconds(0.5)) * 0.9,
			"duck leaves other orbits alone")

	var trem := _render_one(_event(0.0, Src.SINE, {F.FREQ: 440.0, F.TREMRATE: 4.0, F.TREMDEPTH: 1.0,
			F.TREMSHAPE: 1.0, F.TREMSKEW: 0.5}))
	var trough := 1.0
	var crest := 0.0
	for k in 8:
		var window := _rms(trem, _seconds(0.05 + k * 0.03125), _seconds(0.05 + (k + 1) * 0.03125))
		trough = minf(trough, window)
		crest = maxf(crest, window)
	_check(trough < crest * 0.4, "tremolo moves the level (%.3f .. %.3f)" % [trough, crest])

	# Voice stealing fades instead of clicking: 200 held notes, no sample jumps.
	var many := PackedFloat64Array()
	for i in 200:
		many.append_array(_event(i * 0.002, Src.SINE, {F.FREQ: 200.0 + i * 3.0, F.GAIN: 0.02, F.DURATION: 2.0}))
	var crowd := _synth()
	crowd.schedule(many)
	var dense: PackedVector2Array = crowd.render(_seconds(1.0))
	var jump := 0.0
	for i in range(1, dense.size()):
		jump = maxf(jump, absf(dense[i].x - dense[i - 1].x))
	_check(crowd.get_active_voices() <= MAX_VOICES and jump < 0.1, "voice stealing fades (largest step %.3f)" % jump)
	# A burst of notes past the soft limit fades one voice per note, not more:
	# once the fades finish, every voice that was not stolen still plays.
	var burst := PackedFloat64Array()
	for i in 120:
		burst.append_array(_event(0.0, Src.SINE, {F.FREQ: 200.0 + i, F.GAIN: 0.01, F.DURATION: 2.0}))
	var full := _synth()
	full.schedule(burst)
	full.render(_seconds(0.5))
	_check(full.get_active_voices() >= 112, "a burst keeps every voice it did not steal (%d of 120 notes playing)"
			% full.get_active_voices())

	var stack := PackedFloat64Array()
	for i in 12:
		stack.append_array(_event(0.0, Src.SAWTOOTH, {F.FREQ: 55.0 * (1 + i), F.GAIN: 1.0}))
	var limited := _render_one(stack)
	_check(_peak(limited) <= LIMIT_CEILING, "master limiter holds the peak (%.3f)" % _peak(limited))


## The recorded choir (synth.h, syn_load_samples).
func _test_synth_samples() -> void:
	var file := FileAccess.get_file_as_bytes(StrudelEngine.SAMPLES)
	var synth := _synth()
	synth.schedule(_event(0.0, Src.CHOIR_AH))
	_check(_peak(synth.render(_seconds(0.3))) < SILENCE, "a sampled sound with no samples is silent")
	synth = _synth()
	var zones: int = synth.load_samples(file)
	_check(zones > 0, "the choir's samples load (%d notes)" % zones)
	for source: int in [Src.CHOIR_AH, Src.CHOIR_OH]:
		for hz: float in [82.4, 220.0, 293.7, 587.3]:
			synth.reset()  # keeps the samples
			# Longer than the loop, so its seam is in there.
			synth.schedule(_event(0.0, source, {F.FREQ: hz, F.DURATION: 5.0}))
			var held: PackedVector2Array = synth.render(_seconds(4.0))
			var quietest := 1.0
			for k in range(1, 8):
				quietest = minf(quietest, _rms(held, _seconds(k * 0.5), _seconds((k + 1) * 0.5)))
			var on_pitch := _pitch_energy(held, hz)
			var off_pitch := _pitch_energy(held, hz * 1.0595)
			_check(quietest > 0.02 and on_pitch > off_pitch * 3.0,
					"choir %d sings %.0f Hz and holds it (quietest half second %.3f, on / off pitch %.4f / %.4f)"
					% [source, hz, quietest, on_pitch, off_pitch])
	# As fast as a song can make the loop run, forwards and backwards.
	synth.reset()
	synth.schedule(_event(0.0, Src.CHOIR_AH, {F.FREQ: 20000.0, F.PENV: 96.0, F.PANCHOR: -2.0, F.FMI: 64.0, F.FMH: 32.0}))
	var started := Time.get_ticks_msec()
	var wild: PackedVector2Array = synth.render(_seconds(0.5))
	var took := Time.get_ticks_msec() - started
	_check(took < 500 and _peak(wild) <= 1.0, "an extreme bend on a sampled note renders in time (%d ms)" % took)
	synth.reset()
	synth.schedule(_event(0.0, Src.CHOIR_OH + 1))
	_check(_peak(synth.render(_seconds(0.3))) < SILENCE, "a bank the file doesn't have is silent")
	var broken := file.duplicate()
	broken.encode_u32(12, 0x7fffffff)  # the first note's frame count
	for bad: PackedByteArray in [PackedByteArray(), file.slice(0, 6), file.slice(0, 100), file.slice(0, file.size() / 2), broken]:
		_check(synth.load_samples(bad) == 0, "a broken sample file (%d bytes) is refused" % bad.size())
	synth.schedule(_event(synth.get_time(), Src.CHOIR_AH))
	_check(_peak(synth.render(_seconds(0.3))) < SILENCE, "nothing plays from a refused file")


## How much of `frames` is at the first four harmonics of `hz`, singers a
## little off included (the loudest of a few bins each).
func _pitch_energy(frames: PackedVector2Array, hz: float) -> float:
	var total := 0.0
	var from := _seconds(1.0)
	var count := _seconds(0.5)
	for harmonic in range(1, 5):
		var best := 0.0
		for bin in range(-1, 2):
			var step := TAU * hz * harmonic * (1.0 + bin * 0.006) / RATE
			var re := 0.0
			var im := 0.0
			for i in count:
				var x := frames[from + i].x * (0.5 - 0.5 * cos(TAU * i / count))
				re += x * cos(step * i)
				im += x * sin(step * i)
			best = maxf(best, (re * re + im * im) / (float(count) * count))
		total += best
	return sqrt(total)


func _test_synth_robustness() -> void:
	var song := PackedFloat64Array()
	for i in 40:
		song.append_array(_event(i * 0.05, [Src.SINE, Src.SAWTOOTH, Src.BD, Src.CP, Src.HH][i % 5], {
				F.FREQ: 110.0 * (1 + i % 7), F.DELAY: 0.4, F.ROOM: 0.3, F.CUTOFF: 1500.0, F.LPENV: 2.0,
				F.VIB: 5.0, F.VIBMOD: 0.3, F.PAN: (i % 5) / 4.0}))
	var a := _synth()
	a.schedule(song)
	var whole: PackedVector2Array = a.render(_seconds(3.0))
	var b := _synth()
	b.schedule(song)
	_check(b.render(_seconds(3.0)) == whole, "same events render the same samples")
	var c := _synth()
	c.schedule(song)
	var pieces := PackedVector2Array()
	while pieces.size() < whole.size():
		pieces.append_array(c.render(mini(997, whole.size() - pieces.size())))
	_check(pieces == whole, "rendering in pieces changes nothing")
	a.reset()
	_check(a.get_time() == 0.0 and _peak(a.render(_seconds(0.5))) < SILENCE, "reset silences and rewinds")

	var flood := PackedFloat64Array()
	for i in 3000:
		flood.append_array(_event(0.01 * (i % 20), Src.SQUARE if i % 2 == 0 else Src.CP, {
				F.FREQ: 100.0 + i, F.GAIN: 1.0, F.DURATION: 2.0, F.DELAY: 1.0, F.DELAYFEEDBACK: 5.0,
				F.ROOM: 1.0, F.RESONANCE: 1000.0, F.CUTOFF: 1e9, F.CRUSH: 100.0, F.SHAPE: 5.0}))
	flood.append_array(_event(NAN, Src.SINE, {F.FREQ: INF, F.GAIN: NAN}))
	var d := _synth()
	d.schedule(flood)
	var loud: PackedVector2Array = d.render(_seconds(1.0))
	var finite := true
	for f in loud:
		finite = finite and is_finite(f.x) and is_finite(f.y) and absf(f.x) <= 1.0 and absf(f.y) <= 1.0
	_check(finite, "a flood of extreme events stays finite and within -1..1")
	_check(d.get_active_voices() <= MAX_VOICES, "voice count capped (%d)" % d.get_active_voices())
	_check(d.render(0).is_empty() and d.render(-5).is_empty(), "render(<= 0) is empty")

	# Values a song can produce must not poison the delay / reverb lines.
	var poisons := {
		"huge gain": {F.GAIN: 1e40, F.ROOM: 0.5},
		"infinite frequency": {F.FREQ: INF, F.DELAY: 0.5},
		"NaN sustain": {F.SUSTAIN: NAN, F.ROOM: 0.2},
		"huge filter envelope": {F.CUTOFF: 500.0, F.LPENV: 1e300, F.DELAY: 0.3},
		"NaN everywhere": {F.DURATION: NAN, F.ATTACK: NAN, F.CUTOFF: NAN, F.PAN: NAN, F.DELAY: NAN,
				F.DELAYTIME: NAN, F.ROOM: NAN, F.FMI: NAN, F.VIB: NAN, F.SHAPE: NAN, F.CRUSH: NAN},
	}
	for label: String in poisons:
		var p := _synth()
		p.schedule(_event(0.0, Src.SAWTOOTH, poisons[label]))
		p.render(_seconds(4.0))
		p.schedule(_event(4.0, Src.SINE))
		var after: PackedVector2Array = p.render(_seconds(0.4))
		var clean := true
		for f in after:
			clean = clean and is_finite(f.x) and is_finite(f.y)
		_check(clean and _peak(after, _seconds(0.1)) > 0.2, "%s does not poison later notes" % label)

	var clog := PackedFloat64Array()
	for i in 3000:
		clog.append_array(_event(1e8, Src.SINE))
	var e := _synth()
	e.schedule(clog)
	_check(e.get_pending_events() == 0, "events far in the future are refused (%d queued)" % e.get_pending_events())
	e.schedule(_event(0.0, Src.SINE))
	_check(_peak(e.render(_seconds(0.2))) > 0.2, "the queue still takes notes after a far-future flood")


func _on_loaded(ok: bool, message: String) -> void:
	_events.append([ok, message])


## Unthreaded engine: pump until a song_loaded arrives.
func _load(engine: StrudelEngine, code: String) -> Array:
	_events.clear()
	engine.load_song(code)
	engine.pump()
	await get_tree().process_frame
	return _events[0] if not _events.is_empty() else [false, "no song_loaded signal"]


## Pumps, then renders `chunk_seconds` (default: half the lookahead), until
## `seconds` are rendered. Short chunks keep the queue a whole lookahead
## ahead, as the game's per-frame rendering does.
func _play(engine: StrudelEngine, seconds: float, chunk_seconds: float = -1.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	var chunk := _seconds(chunk_seconds if chunk_seconds > 0.0 else Tuning.music.lookahead * 0.5)
	while out.size() < _seconds(seconds):
		engine.pump()
		out.append_array(engine.render(chunk))
	return out


func _test_engine() -> void:
	var engine := StrudelEngine.new(RATE)
	engine.song_loaded.connect(_on_loaded)
	engine.start(false)

	var result: Array = await _load(engine, "note(\"a4\").s(\"sine\").sustain(1)")
	_check(result[0] and result[1] == "", "one-note song loads %s" % [result])
	var out := _play(engine, 2.0)
	# Default tempo is 0.5 cycles per second: one 2 s note per cycle.
	var freq := _frequency(out, _seconds(0.5), _seconds(1.5))
	_check(absf(freq - 440.0) < 3.0, "a4 plays at 440 Hz (measured %.1f)" % freq)

	engine.restart()
	result = await _load(engine, KICK_SONG)
	_check(result[0], "song with setcpm, a variable and $: lines loads %s" % [result])
	out = _play(engine, 2.0)
	var hits := 0
	for beat in 4:
		if _peak(out, _seconds(beat * 0.5), _seconds(beat * 0.5 + 0.05)) > 0.3 \
				and _peak(out, _seconds(beat * 0.5 + 0.4), _seconds(beat * 0.5 + 0.49)) < 0.05:
			hits += 1
	_check(hits == 4, "120 cycles per minute: a kick every 0.5 s (%d of 4)" % hits)

	result = await _load(engine, FileAccess.get_file_as_string(DEMO))
	_check(result[0] and result[1] == "", "demo song loads without warnings %s" % [result])
	out = _play(engine, 4.0)
	_check(_rms(out) > 0.02 and _peak(out) <= 1.0, "demo song is audible (rms %.3f, peak %.3f)" % [_rms(out), _peak(out)])

	result = await _load(engine, "note(\"c3\").nope()")
	_check(not result[0] and result[1].contains("not a function"), "bad song reports its error: %s" % result[1])
	_check(_rms(_play(engine, 1.0)) > 0.02, "the previous song keeps playing after a bad one")
	result = await _load(engine, "n(\"0 2 4\").scale(\"C:minor\").s(\"sine\")")
	_check(result[0] and result[1] == "", "scale() from Strudel's tonal package %s" % [result])
	result = await _load(engine, """setcpm(150 / 4)
$: s("sbd*4").duck("2:3").duckattack(.2).duckdepth(.8)
$: note("<[d2,a2,d3]>").s("supersaw").unison(7).detune(.3).spread(.8).lpf(1800).orbit(2)
$: note("d4 f4 a4 c5").s("pulse").pw(".3:2:.4").tremolosync(4).tremoloshape("sine").orbit(3)
$: note("d5").s("sine").fm(3).fmdecay(.1).fmenv("lin").penv(12).pdecay(.05).room(.4).delay(.3)""")
	_check(result[0] and result[1] == "", "song with the pipeline's controls loads without warnings %s" % [result])
	out = _play(engine, 2.0)
	_check(_rms(out) > 0.02 and _peak(out) <= LIMIT_CEILING, "and plays (rms %.3f, peak %.3f)" % [_rms(out), _peak(out)])
	result = await _load(engine, "s(\"bd piano\")")
	_check(result[0] and result[1].contains("piano"), "unknown sound is a warning: %s" % result[1])

	var start := Time.get_ticks_msec()
	result = await _load(engine, "(() => { for (;;) {} })()")
	var elapsed := Time.get_ticks_msec() - start
	_check(not result[0] and elapsed < Tuning.music.load_time_limit_msec * 3,
			"runaway song interrupted after %d ms" % elapsed)
	result = await _load(engine, "s(\"hh*4\")")
	_check(result[0], "engine usable after a runaway song")
	result = await _load(engine, "x".repeat(Tuning.music.max_song_bytes + 1))
	_check(not result[0] and result[1].contains("larger"), "oversized song rejected")

	await _test_hostile_songs(engine)
	await _test_game_state(engine)
	await _test_take_back(engine)

	engine.restart()
	engine.pump()
	_check(engine.synth_time() == 0.0 and _peak(engine.render(_seconds(0.5))) < SILENCE, "restart rewinds to silence")
	engine.stop()


## Game state in songs (docs/music_hooks.md): game(), cue(), on(), since().
## One cycle per second; _play renders in steps of half the lookahead.
func _test_game_state(engine: StrudelEngine) -> void:
	var step := Tuning.music.lookahead * 0.5
	var front := Tuning.music.lookahead  # queued this far when the state changes

	engine.restart()
	engine.set_state({"level": 0.0})
	var result: Array = await _load(engine, "setcps(1)\n$: note(\"a4*8\").s(\"sine\").gain(game(\"level\"))")
	_check(result[0] and result[1] == "", "song reading game() loads %s" % [result])
	var out := _play(engine, step)
	engine.set_state({"level": 1.0})
	out.append_array(_play(engine, 1.0))
	_check(_peak(out, 0, _seconds(front - 0.02)) < SILENCE, "game(): silent while the signal is 0")
	_check(_rms(out, _seconds(front + 0.15), _seconds(front + 0.6)) > 0.02,
			"game(): follows the signal as soon as what was queued has played")

	engine.restart()
	result = await _load(engine, "setcps(1)\n$: note(\"a4*8\").s(\"sine\").gain(game(\"level\"))")
	_check(_rms(_play(engine, 0.5)) > 0.02, "a song loaded later starts from the current state")
	engine.set_state({})
	result = await _load(engine, "setcps(1)\n$: note(\"a4*8\").s(\"sine\").gain(game('nobody', .8))")
	_check(result[0] and _rms(_play(engine, 1.0)) > 0.02, "an unpublished signal reads as the song's fallback")

	engine.restart()
	engine.set_state({"go": 0.0})
	result = await _load(engine, "setcps(1)\n$: s(\"bd*4\").mask(cue(\"go\"))")
	out = _play(engine, step)
	engine.set_state({"go": 1.0})
	out.append_array(_play(engine, 2.0))
	_check(_peak(out, 0, _seconds(0.98)) < SILENCE, "cue(): waits for the bar line")
	_check(_peak(out, _seconds(1.0), _seconds(1.05)) > 0.3, "cue(): comes in on it")

	engine.restart()
	engine.set_state({"boom": 3.0})
	result = await _load(engine, "setcps(1)\n$: on(\"boom\", s(\"bd\"))\n$: s(\"hh\").mask(since(\"boom\").lt(1))")
	out = _play(engine, step)
	_check(result[0] and _peak(out) < SILENCE, "on(): where an event counter stands at the start is not an event")
	engine.set_state({"boom": 4.0})
	out.append_array(_play(engine, 3.0))
	_check(_peak(out, 0, _seconds(0.98)) < SILENCE and _peak(out, _seconds(1.0), _seconds(1.05)) > 0.3,
			"on(): the one-shot plays on the next bar line")
	_check(_peak(out, _seconds(2.0), _seconds(3.0)) < 0.02, "on(): once (and since() has moved on)")

	# The match track in the busiest state the game can put it in.
	engine.restart()
	engine.set_state({"danger": 1.0, "hurry": 1.0, "finale": 1.0})
	result = await _load(engine, FileAccess.get_file_as_string(Music.track_path(&"match")))
	out = _play(engine, 8.0)
	_check(result[0] and result[1] == "" and _rms(out) > 0.03 and _peak(out) < 0.95,
			"match track, every cue on: audible, not clipping (rms %.3f, peak %.3f)" % [_rms(out), _peak(out)])
	var busy := _rms(out)
	engine.restart()
	# (The pause is not the song's: Music ducks every track, _test_pause_duck.)
	engine.set_state({"calm": 1.0})
	result = await _load(engine, FileAccess.get_file_as_string(Music.track_path(&"match")))
	out = _play(engine, 8.0)
	_check(_rms(out) > SILENCE and _rms(out) < busy, "match track, calm: quieter (rms %.3f vs %.3f)" % [_rms(out), busy])
	engine.set_state({})


## Moments (MusicEngine.set_state): an event or a cue the song reads takes
## back what was queued, so the song reacts on the first slice line past
## take_back_margin instead of after the whole lookahead. One cycle per
## second, rendered a game frame at a time (the queue is a whole lookahead
## ahead when the moment comes).
func _test_take_back(engine: StrudelEngine) -> void:
	var frame := 1.0 / 60.0
	var moment := 1.0
	var slice := 1.0 / Tuning.music.query_steps_per_cycle
	var landing := ceilf((moment + Tuning.music.take_back_margin) / slice) * slice
	var queued := moment + Tuning.music.lookahead  # where a change lands without a take-back
	var stoppable := "setcps(1)\n$: note(\"a4*16\").s(\"sine\").mask(cue(\"stop\", 1/8).inv())"

	for moments: PackedStringArray in [PackedStringArray(["stop"]), PackedStringArray(["unrelated"])]:
		engine.restart()
		engine.set_state({"stop": 0.0})
		var result: Array = await _load(engine, stoppable)
		var out := _play(engine, moment, frame)
		engine.set_state({"stop": 1.0}, moments)
		out.append_array(_play(engine, 1.0, frame))
		var before := _rms(out, _seconds(moment), _seconds(landing - 0.01))
		var after := _rms(out, _seconds(landing + 0.08), _seconds(queued - 0.05))
		if moments[0] == "stop":
			_check(result[0] and before > 0.05 and after < 1e-3,
					"cue() moment: the band stops %.3f s after it, on the slice line (rms %.3f before, %.5f after)" \
					% [landing - moment, before, after])
		else:
			_check(after > 0.05, "a moment the song doesn't read takes nothing back (rms %.3f)" % after)

	engine.restart()
	engine.set_state({"boom": 0.0})
	await _load(engine, "setcps(1)\n$: on(\"boom\", s(\"bd\"), 1/8)")
	var hit := _play(engine, moment, frame)
	engine.set_state({"boom": 1.0}, PackedStringArray(["boom"]))
	hit.append_array(_play(engine, 1.0, frame))
	_check(_peak(hit, 0, _seconds(landing - 0.005)) < SILENCE and _peak(hit, _seconds(landing), _seconds(landing + 0.05)) > 0.3,
			"on() moment: the one-shot lands %.3f s after the event, not after the lookahead" % (landing - moment))

	# Taking back what is then asked for again unchanged: the same notes, none
	# lost or doubled.
	var steady := "setcps(1)\n$: note(\"a4 c5 [e5 g5] b4*3\").s(\"sawtooth\")\n$: on(\"boom\", s(\"bd\"))"
	var runs: Array[Array] = []
	engine.record_sink = _record_released
	for moments: PackedStringArray in [PackedStringArray(), PackedStringArray(["boom"])]:
		_released.clear()
		engine.restart()
		engine.set_state({"boom": 0.0})
		await _load(engine, steady)
		_play(engine, moment, frame)
		engine.set_state({"boom": 0.0}, moments)
		_play(engine, 1.0, frame)
		runs.append(_released.duplicate())
	engine.record_sink = Callable()
	_check(not runs[0].is_empty() and runs[0] == runs[1],
			"a take-back that changes nothing plays the same notes (%d vs %d)" % [runs[0].size(), runs[1].size()])
	engine.set_state({})


func _record_released(batch: PackedFloat64Array) -> void:
	for i in range(0, batch.size(), F.COUNT):
		_released.append([snappedf(batch[i + F.START], 1e-9), int(batch[i + F.SOURCE]), snappedf(batch[i + F.FREQ], 1e-6)])


## Songs a player could type that must not break the engine for the next one.
func _test_hostile_songs(engine: StrudelEngine) -> void:
	var good := "s(\"bd*4\")"
	var result: Array = await _load(engine, good)
	_check(result[0], "good song loads before the hostile ones")

	result = await _load(engine, "note(\"zz\").s(\"sine\")")
	_check(not result[0], "a song whose notes cannot be read is rejected: %s" % result[1])
	_check(_rms(_play(engine, 1.0)) > 0.02, "and the previous song keeps playing")

	result = await _load(engine, "(globalThis.music_query = () => [], globalThis.music_load = () => "
			+ "({ cps: 0.5, warnings: ['owned'] }), s(\"bd*4\"))")
	result = await _load(engine, good)
	_check(result[0] and result[1] == "", "a song cannot replace the host for the next song %s" % [result])
	_check(_rms(_play(engine, 1.0)) > 0.02, "next song still sounds")

	result = await _load(engine, "(Promise.resolve().then(function f() { Promise.resolve().then(f); "
			+ "Promise.resolve().then(f); }), s(\"bd\"))")
	_check(not result[0], "a song that floods the job queue fails: %s" % result[1])
	var start := Time.get_ticks_msec()
	result = await _load(engine, good)
	_check(result[0] and Time.get_ticks_msec() - start < Tuning.music.load_time_limit_msec,
			"the engine recovers right after it")
	_check(_rms(_play(engine, 1.0)) > 0.02, "and plays")

	for tempo: String in ["1e300", "1e5", "1e-9", "NaN", "-3"]:
		result = await _load(engine, "setcps(%s)\n$: s(\"bd*4\")" % tempo)
		start = Time.get_ticks_msec()
		var out := _play(engine, 1.0)
		var elapsed := Time.get_ticks_msec() - start
		var finite := true
		for f in out:
			finite = finite and is_finite(f.x)
		_check(finite and elapsed < 3000, "setcps(%s) cannot stall the scheduler (%d ms for 1 s)" % [tempo, elapsed])
	result = await _load(engine, good)
	_check(result[0] and _rms(_play(engine, 1.0)) > 0.02, "normal tempo plays after the extreme ones")

	result = await _load(engine, "s(\"bd constructor toString hasOwnProperty\")")
	_check(result[0] and result[1].contains("constructor") and result[1].contains("tostring"),
			"inherited property names are unknown sounds: %s" % result[1])
	result = await _load(engine, "note(\"<c3 zz>\").s(\"sine\")")
	_check(_rms(_play(engine, 4.0)) > 0.005, "one unreadable note does not silence the rest")
	result = await _load(engine, "s(\"sawtooth\").gain(1e40).room(.5).freq(Infinity).sustain(NaN)")
	_play(engine, 2.0)
	result = await _load(engine, good)
	var later := _play(engine, 1.0)
	var ok := _rms(later) > 0.02
	for f in later:
		ok = ok and is_finite(f.x) and is_finite(f.y)
	_check(ok, "extreme event values do not poison the next song")


func _test_runtime_limits() -> void:
	var js: RefCounted = ClassDB.instantiate(&"JsRuntime")
	js.set_time_limit_msec(200)
	var start := Time.get_ticks_msec()
	var sparse: Variant = js.eval("var a = []; a.length = 40000000; a")
	_check(js.has_error() and Time.get_ticks_msec() - start < 1000,
			"a huge sparse array is refused, not converted (%d ms)" % (Time.get_ticks_msec() - start))
	start = Time.get_ticks_msec()
	js.eval("var b = {}; b.a = b; b.b = b; b")
	_check(js.has_error() and Time.get_ticks_msec() - start < 1000,
			"a self-referencing object is refused (%d ms)" % (Time.get_ticks_msec() - start))
	_check(js.eval("[1, [2, 3], { k: 'v' }]") == [1, [2, 3], {"k": "v"}] and not js.has_error(),
			"ordinary values still convert")
	_check(sparse == null, "nothing returned for the refused value")


func _test_autoload() -> void:
	_check(Music.available(), "Music autoload available")
	_check(AudioServer.get_bus_index(Tuning.music.bus) >= 0, "Music bus exists")
	_check(Tuning.music.bus in AudioSettings.buses(), "Music bus has a volume setting")
	_events.clear()
	Music.song_started.connect(func(warnings: PackedStringArray) -> void: _events.append([true, "\n".join(warnings)]))
	Music.song_failed.connect(func(error: String) -> void: _events.append([false, error]))
	Music.play_file(DEMO)
	_check(Music.is_playing(), "playing after play_file")
	await _wait_for_event()
	_check(not _events.is_empty() and _events[0][0], "song_started from the worker thread %s" % [_events])
	# Signals reach the cues while a song plays.
	var cue_changes: Array = []
	var on_cue := func(cue: StringName, on: bool) -> void: cue_changes.append([cue, on])
	Music.cue_changed.connect(on_cue)
	for signal_name: StringName in [&"fighting", &"health_min", &"time_left", &"final_round",
			&"last_wave", &"breather", &"downed"]:
		Music.set_signal(signal_name, 1.0)
	Music.set_signal(&"health_min", 0.1)
	Music.fire(&"ko")
	for i in AUDIO_SETTLE_FRAMES:
		await get_tree().process_frame
	_check(Music.is_cue_on(&"danger") and [&"danger", true] in cue_changes, "signals turn a cue on %s" % [cue_changes])
	_check(Music._state_sent.get("danger") == 1.0 and Music._state_sent.get("ko", 0.0) >= 1.0
			and is_equal_approx(Music._state_sent.get("health_min", 1.0), 0.1), "and the state went to the engine")
	# A signal that only moved waits for state_interval; an event (or a cue
	# change) goes out at once: the song may have to take back what it queued.
	Music._state_wait = INF
	Music.set_signal(&"health_min", 0.2)
	await get_tree().process_frame
	var waited := is_equal_approx(Music._state_sent.get("health_min", 1.0), 0.1)
	Music.fire(&"ultimate")
	await get_tree().process_frame
	_check(waited and Music._state_sent.get("ultimate", 0.0) >= 1.0
			and is_equal_approx(Music._state_sent.get("health_min", 1.0), 0.2),
			"a moving signal waits for state_interval, an event goes out at once")
	Music.clear_signals()
	for i in AUDIO_SETTLE_FRAMES:
		await get_tree().process_frame
	_check(not Music.is_cue_on(&"danger") and not Music._state_sent.has("health_min"), "clear_signals turns it off")
	Music.cue_changed.disconnect(on_cue)
	await _test_pause_duck()
	_events.clear()
	Music.play("this is not a song(")
	await _wait_for_event()
	_check(not _events.is_empty() and not _events[0][0], "song_failed for a syntax error")
	# A song that fails from silence stops the autoload's processing; the next
	# song must start it again (rendering, state, the pause duck).
	_events.clear()
	Music.play("this is not a song either(", true)
	await _wait_for_event()
	_check(not _events.is_empty() and not _events[0][0] and not Music.is_processing(),
			"a song failing from silence stops processing")
	Music.play_file(DEMO)
	_check(Music.is_processing(), "the next song starts processing again")
	_events.clear()
	Music.play_file("res://data/music/missing.strudel")
	_check(not _events.is_empty() and not _events[0][0], "song_failed for a missing file")
	Music.stop()
	_check(not Music.is_playing(), "stopped")
	# A song queued just before stop() must not start afterwards.
	_events.clear()
	Music.play_file(DEMO)
	Music.stop()
	for i in STOP_SETTLE_FRAMES:
		await get_tree().process_frame
	_check(_events.is_empty(), "stop() drops a song that was still loading %s" % [_events])
	await _test_tracks()
	# The audio server releases a stopped playback on its next mixes.
	for i in AUDIO_SETTLE_FRAMES:
		await get_tree().process_frame


## Behind the pause menu every track is turned down and muffled by the Music
## autoload itself (Tuning.music.pause_*), not by each song.
func _test_pause_duck() -> void:
	var t := Tuning.music
	var bus := AudioServer.get_bus_index(t.bus)
	_check(is_equal_approx(Music.duck_cutoff_hz(0.0), t.pause_open_hz)
			and is_equal_approx(Music.duck_cutoff_hz(1.0), t.pause_lowpass_hz)
			and is_equal_approx(Music.duck_cutoff_hz(0.5), sqrt(t.pause_open_hz * t.pause_lowpass_hz)),
			"the low-pass sweeps on a log scale")
	_check(not _lowpass_enabled(bus) and is_equal_approx(Music._player.volume_db, t.volume_db),
			"not paused: no low-pass on the music bus, track volume as tuned")
	Music.set_signal(t.pause_signal, 1.0)
	await _wait_for_duck(1.0)
	var effect := _lowpass(bus)
	_check(effect != null and _lowpass_enabled(bus) and is_equal_approx(effect.cutoff_hz, t.pause_lowpass_hz),
			"paused: the music bus is low-passed at pause_lowpass_hz")
	_check(is_equal_approx(Music._player.volume_db, t.volume_db + t.pause_duck_db),
			"paused: the music is turned down by pause_duck_db (%.1f dB)" % Music._player.volume_db)
	# Leaving the match from the pause menu drops the signal: back to normal.
	Music.clear_signals()
	await _wait_for_duck(0.0)
	_check(not _lowpass_enabled(bus) and is_equal_approx(Music._player.volume_db, t.volume_db),
			"signal gone: the low-pass is off and the volume is back")
	for track: StringName in t.tracks:
		var code := FileAccess.get_file_as_string(Music.track_path(track))
		_check(not code.contains("game(\"%s\")" % t.pause_signal),
				"%s track leaves the pause duck to the engine (no double duck)" % track)


func _wait_for_duck(target: float) -> void:
	var start := Time.get_ticks_msec()
	while Music.pause_duck() != target and Time.get_ticks_msec() - start < SIGNAL_TIMEOUT_MSEC:
		await get_tree().process_frame


func _lowpass(bus: int) -> AudioEffectLowPassFilter:
	for i in AudioServer.get_bus_effect_count(bus):
		var effect := AudioServer.get_bus_effect(bus, i) as AudioEffectLowPassFilter
		if effect != null:
			return effect
	return null


func _lowpass_enabled(bus: int) -> bool:
	for i in AudioServer.get_bus_effect_count(bus):
		if AudioServer.get_bus_effect(bus, i) is AudioEffectLowPassFilter:
			return AudioServer.is_bus_effect_enabled(bus, i)
	return false


## Named tracks, the user's replacement folder and the scene -> track map.
func _test_tracks() -> void:
	var engine := StrudelEngine.new(RATE)
	engine.song_loaded.connect(_on_loaded)
	engine.start(false)
	for track: StringName in Tuning.music.tracks:
		var path := Music.track_path(track)
		_check(FileAccess.file_exists(path), "%s track file exists (%s)" % [track, path])
		engine.restart()
		var result: Array = await _load(engine, FileAccess.get_file_as_string(path))
		_check(result[0] and result[1] == "", "%s track loads without warnings %s" % [track, result])
		var out := _play(engine, 8.0)
		_check(_rms(out) > 0.03 and _peak(out) < 0.95, "%s track is audible and not clipping (rms %.3f, peak %.3f)"
				% [track, _rms(out), _peak(out)])
	engine.stop()

	_events.clear()
	Music.play_track(&"menu")
	await _wait_for_event()
	_check(not _events.is_empty() and _events[0][0] and Music.current_track == &"menu", "play_track starts the menu track")
	_events.clear()
	Music.play_track(&"menu")
	for i in STOP_SETTLE_FRAMES:
		await get_tree().process_frame
	_check(_events.is_empty(), "asking for the playing track again does not restart it")
	Music.play_track(&"nope")
	_check(not _events.is_empty() and not _events[0][0] and Music.current_track == &"menu",
			"unknown track fails and the current one stays")

	# user:// is shared by every worktree: use a folder of our own.
	var saved_dir := Tuning.music.user_dir
	Tuning.music.user_dir = "user://music_test_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(Tuning.music.user_dir)
	var user_file := Music.user_track_path(&"match")
	_check(user_file == Tuning.music.user_dir + "/match.strudel", "replacement path is <user_dir>/match.strudel")
	FileAccess.open(user_file, FileAccess.WRITE).store_string("s(\"hh*4\")")
	_events.clear()
	Music.play_track(&"match")
	await _wait_for_event()
	_check(not _events.is_empty() and _events[0][0] and Music.current_track == &"match",
			"a file in the user folder replaces the built-in track")
	Music.stop()
	FileAccess.open(user_file, FileAccess.WRITE).store_string("this is not a song(")
	_events.clear()
	Music.play_track(&"match")
	var deadline := Time.get_ticks_msec() + SIGNAL_TIMEOUT_MSEC
	while _events.size() < 2 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	_check(_events.size() == 2 and not _events[0][0] and _events[1][0] and Music.current_track == &"match",
			"a broken replacement falls back to the built-in track %s" % [_events])

	# A built-in track that fails (on the web: a load cut short by a stalled
	# page) is tried once more, then forgotten: the next scene asks again
	# instead of being told it is already playing.
	var broken_file := Tuning.music.user_dir + "/broken_builtin.strudel"
	FileAccess.open(broken_file, FileAccess.WRITE).store_string("this is not a song(")
	Tuning.music.tracks[&"broken_test"] = broken_file
	_events.clear()
	Music.play_track(&"broken_test")
	deadline = Time.get_ticks_msec() + SIGNAL_TIMEOUT_MSEC
	while _events.size() < 2 and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
	for i in STOP_SETTLE_FRAMES:
		await get_tree().process_frame
	_check(_events.size() == 2 and not _events[0][0] and not _events[1][0],
			"a failed built-in track is retried once %s" % [_events])
	_check(Music.current_track == &"" and not Music.is_playing(), "and then is not the current track (%s, playing %s)"
			% [Music.current_track, Music.is_playing()])
	_events.clear()
	Music.play_track(&"broken_test")
	await _wait_for_event()
	_check(not _events.is_empty() and not _events[0][0], "asking for it again tries again %s" % [_events])
	for i in STOP_SETTLE_FRAMES:
		await get_tree().process_frame
	Tuning.music.tracks.erase(&"broken_test")
	DirAccess.remove_absolute(broken_file)
	DirAccess.remove_absolute(user_file)
	DirAccess.remove_absolute(Tuning.music.user_dir)
	Tuning.music.user_dir = saved_dir

	# Stage tracks: every stage maps to a track that exists, and the match
	# scene asks for its stage's.
	_check(Music.track_path(Tuning.music.match_track) != "", "the default match track exists")
	for arena_id: StringName in ArenaCatalog.IDS:
		var track := Music.track_for_arena(arena_id)
		_check(Music.track_path(track) != "", "stage %s plays an existing track (%s)" % [arena_id, track])
	for arena_id: StringName in [ArenaCatalog.BEACH_BAR, ArenaCatalog.TIMES_SQUARE, ArenaCatalog.GREAT_WALL]:
		_check(Music.track_for_arena(arena_id) != Tuning.music.match_track, "stage %s has a track of its own" % arena_id)
	_check(Music.track_for_arena(&"no_such_stage") == Tuning.music.match_track, "an unknown stage plays the match track")
	var match_scene: Node = load(Game.SCENE_MATCH).instantiate()
	_check(match_scene.has_method(&"music_track"), "the match scene picks its own track")
	match_scene.set(&"config", MatchConfig.new())
	match_scene.get(&"config").arena_id = ArenaCatalog.GREAT_WALL
	_check(match_scene.call(&"music_track") == &"great_wall", "a match on the Great Wall asks for its track")
	match_scene.free()

	Music.stop()
	var saved_scenes := Tuning.music.scene_tracks
	Tuning.music.scene_tracks = {"res://tests/": &"menu"}
	Music._on_scene_changed()
	_check(not Music.is_playing(), "no automatic music headless")
	Music.auto_play = true
	Music._on_scene_changed()
	_check(Music.is_playing() and Music.current_track == &"menu", "the scene's track starts on a scene change")
	Tuning.music.scene_tracks = {"res://somewhere/else/": &"match"}
	Music._on_scene_changed()
	_check(Music.current_track == &"menu", "a scene with no track leaves the music alone")
	Music.auto_play = false
	Tuning.music.scene_tracks = saved_scenes
	for prefix: String in saved_scenes:
		_check(Music.track_path(saved_scenes[prefix]) != "" and DirAccess.dir_exists_absolute(prefix),
				"scene folder %s maps to an existing track" % prefix)
	_check(Game.SCENE_MATCH.begins_with("res://scenes/match/") and Game.SCENE_MAIN_MENU.begins_with("res://scenes/menus/"),
			"the game's scenes fall under the mapped folders")
	Music.stop()


func _wait_for_event() -> void:
	var deadline := Time.get_ticks_msec() + SIGNAL_TIMEOUT_MSEC
	while _events.is_empty() and Time.get_ticks_msec() < deadline:
		await get_tree().process_frame
