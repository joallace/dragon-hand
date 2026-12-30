extends "res://tools/crowd/crowd_synth.gd"
## The crowd's voices singing with nothing around them: no echoes, no hall and
## no fade, for loops the music synth gives a room of its own
## (generate_choir_samples.gd).

## One-pole share of the rumble taken off.
const RUMBLE := 0.006
## The ring that carries singers over a band: what is above about 1.8 kHz
## (one-pole share) comes up by 1 + RING.
const RING_SPLIT := 0.23
const RING := 10.0


func _finish(dry: PackedFloat32Array) -> PackedFloat32Array:
	var low := 0.0
	var dull := 0.0
	for i in dry.size():
		low += (dry[i] - low) * RUMBLE
		var x := dry[i] - low
		dull += (x - dull) * RING_SPLIT
		dry[i] = x + (x - dull) * RING
	return dry
