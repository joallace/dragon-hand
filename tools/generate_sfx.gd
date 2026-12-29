extends SceneTree
## Sound effects pipeline (sfxr):
##   1. writes data/sfx/<name>.sfs for every PRESETS entry that doesn't exist
##      yet (pass --force to overwrite with the presets below);
##   2. renders EVERY data/sfx/*.sfs to assets/sfx/<name>.wav, peak-normalized.
##   godot --headless --script res://tools/generate_sfx.gd [-- --force]
##
## The .sfs files are sfxr's own "Save sound" format: open one in sfxr.exe
## (`wine sfxr.exe`, then "LOAD SOUND"), tweak, "SAVE SOUND" over it, and rerun
## this script. Adding a sound: drop a new .sfs in data/sfx/ (or add a preset),
## rerun, then reference its name from presentation/audio/.
## Volume mixing happens in data/tuning/sfx.tres, not here.

const SfxrParams := preload("res://tools/sfxr/sfxr_params.gd")
const SfxrSynth := preload("res://tools/sfxr/sfxr_synth.gd")

const SFS_DIR := "res://data/sfx/"
const WAV_DIR := "res://assets/sfx/"
## Every render is scaled so its loudest sample hits this level.
const NORMALIZE_PEAK := 0.8

const SQUARE := SfxrParams.Wave.SQUARE
const SAW := SfxrParams.Wave.SAWTOOTH
const SINE := SfxrParams.Wave.SINE
const NOISE := SfxrParams.Wave.NOISE

## name -> sfxr parameter overrides (unlisted params keep sfxr's defaults:
## base_freq 0.3, env_sustain 0.3, env_decay 0.4, lpf_freq 1, others 0).
const PRESETS := {
	# --- combat ---------------------------------------------------------------
	"hit_light": {"wave_type": NOISE, "base_freq": 0.42, "freq_ramp": -0.35,
			"env_sustain": 0.1, "env_decay": 0.25, "env_punch": 0.6, "hpf_freq": 0.05},
	"hit_heavy": {"wave_type": NOISE, "base_freq": 0.22, "freq_ramp": -0.25,
			"env_sustain": 0.15, "env_decay": 0.38, "env_punch": 0.75,
			"pha_offset": 0.15, "pha_ramp": -0.1, "lpf_freq": 0.75, "lpf_resonance": 0.3},
	# Bulk's heavies (CharacterDef.hit_fx "shock"): a deep belly thud.
	"hit_shock": {"wave_type": NOISE, "base_freq": 0.13, "freq_ramp": -0.2,
			"env_sustain": 0.2, "env_decay": 0.45, "env_punch": 0.8,
			"lpf_freq": 0.5, "lpf_resonance": 0.45},
	# Sprite's heavies ("star"): a bright, snappy pop.
	"hit_star": {"wave_type": NOISE, "base_freq": 0.55, "freq_ramp": -0.42,
			"env_sustain": 0.07, "env_decay": 0.24, "env_punch": 0.85, "hpf_freq": 0.12},
	# Titan's heavies ("slash"): a long tearing cut over a low hit.
	"hit_slash": {"wave_type": NOISE, "base_freq": 0.42, "freq_ramp": -0.16,
			"env_sustain": 0.16, "env_decay": 0.4, "env_punch": 0.7, "pha_offset": 0.25, "pha_ramp": -0.2},
	"hit_block": {"wave_type": SQUARE, "base_freq": 0.62, "freq_ramp": -0.45, "duty": 0.4,
			"env_sustain": 0.06, "env_decay": 0.22, "env_punch": 0.45, "hpf_freq": 0.25},
	"swing_light": {"wave_type": NOISE, "base_freq": 0.55, "freq_ramp": -0.2,
			"env_attack": 0.15, "env_sustain": 0.08, "env_decay": 0.22,
			"lpf_freq": 0.35, "lpf_ramp": 0.3, "hpf_freq": 0.2},
	"swing_heavy": {"wave_type": NOISE, "base_freq": 0.4, "freq_ramp": -0.15,
			"env_attack": 0.2, "env_sustain": 0.12, "env_decay": 0.3,
			"lpf_freq": 0.28, "lpf_ramp": 0.25, "lpf_resonance": 0.4, "hpf_freq": 0.1},
	"guard_break": {"wave_type": NOISE, "base_freq": 0.5, "freq_ramp": -0.3,
			"env_sustain": 0.15, "env_decay": 0.45, "env_punch": 0.8,
			"pha_offset": 0.35, "pha_ramp": -0.2, "hpf_freq": 0.05},
	"stagger": {"wave_type": SQUARE, "base_freq": 0.4, "freq_ramp": -0.2, "duty": 0.2,
			"vib_strength": 0.5, "vib_speed": 0.7, "env_sustain": 0.15, "env_decay": 0.35},
	"knockdown": {"wave_type": NOISE, "base_freq": 0.08, "freq_ramp": -0.1,
			"env_sustain": 0.08, "env_decay": 0.35, "env_punch": 0.6, "lpf_freq": 0.3},
	# Ki guard: a buzzy energy block, lower and longer than a plain block.
	"ki_guard": {"wave_type": SAW, "base_freq": 0.38, "freq_ramp": -0.3,
			"env_sustain": 0.08, "env_decay": 0.28, "env_punch": 0.5,
			"vib_strength": 0.25, "vib_speed": 0.75, "pha_offset": 0.15, "hpf_freq": 0.12},
	# Push-off: a bright, ringing clang as the guard repels the attacker.
	"push_off": {"wave_type": SQUARE, "base_freq": 0.72, "freq_ramp": -0.15, "duty": 0.15,
			"env_sustain": 0.05, "env_decay": 0.42, "env_punch": 0.7,
			"arp_speed": 0.7, "arp_mod": 0.35, "pha_offset": 0.08, "hpf_freq": 0.2},
	# Counter stance catching a hit: sharp parry ping rising.
	"counter_guard": {"wave_type": SINE, "base_freq": 0.55, "freq_ramp": 0.2,
			"env_sustain": 0.06, "env_decay": 0.35, "env_punch": 0.8,
			"arp_speed": 0.5, "arp_mod": 0.5, "hpf_freq": 0.15},
	# Grab connecting: short low cloth/body snatch.
	"throw": {"wave_type": NOISE, "base_freq": 0.2, "freq_ramp": 0.1,
			"env_sustain": 0.06, "env_decay": 0.2, "env_punch": 0.5,
			"lpf_freq": 0.45, "hpf_freq": 0.05},
	# Breaking a grab: a slap followed by a quick descending swish.
	"throw_break": {"wave_type": NOISE, "base_freq": 0.55, "freq_ramp": -0.35,
			"env_sustain": 0.05, "env_decay": 0.3, "env_punch": 0.65,
			"pha_offset": 0.2, "pha_ramp": -0.15, "hpf_freq": 0.18},
	# Bouncing off the floor: deep thud.
	"ground_bounce": {"wave_type": NOISE, "base_freq": 0.06, "freq_ramp": -0.08,
			"env_sustain": 0.1, "env_decay": 0.4, "env_punch": 0.8, "lpf_freq": 0.22},
	"ko": {"wave_type": NOISE, "base_freq": 0.12, "freq_ramp": -0.05,
			"env_sustain": 0.3, "env_decay": 0.75, "env_punch": 0.85,
			"pha_offset": -0.3, "pha_ramp": -0.15, "lpf_freq": 0.8, "lpf_ramp": -0.1},
	# --- movement / defense ---------------------------------------------------
	"jump": {"wave_type": SQUARE, "duty": 0.35, "base_freq": 0.32, "freq_ramp": 0.22,
			"env_sustain": 0.15, "env_decay": 0.22, "hpf_freq": 0.1},
	"dash": {"wave_type": NOISE, "base_freq": 0.3, "freq_ramp": 0.15,
			"env_attack": 0.08, "env_sustain": 0.12, "env_decay": 0.25,
			"lpf_freq": 0.5, "hpf_freq": 0.15},
	"dodge": {"wave_type": NOISE, "base_freq": 0.6, "freq_ramp": -0.1,
			"env_attack": 0.12, "env_sustain": 0.08, "env_decay": 0.28,
			"lpf_freq": 0.45, "lpf_ramp": -0.2, "hpf_freq": 0.3},
	# Footsteps, one per stage surface (Tuning.sfx.arena_surfaces): a short
	# tap each walk footfall. Stone: a dry click with a low knock under it.
	"step_stone": {"wave_type": NOISE, "base_freq": 0.34, "freq_ramp": -0.2,
			"env_sustain": 0.06, "env_decay": 0.2, "env_punch": 0.5,
			"lpf_freq": 0.55, "hpf_freq": 0.08},
	# Sand: a soft, muffled crunch, slower in and out.
	"step_sand": {"wave_type": NOISE, "base_freq": 0.62, "freq_ramp": -0.1,
			"env_attack": 0.07, "env_sustain": 0.07, "env_decay": 0.22,
			"lpf_freq": 0.3, "lpf_resonance": 0.1, "hpf_freq": 0.12},
	# Wood planking: a hollow, slightly tonal knock.
	"step_wood": {"wave_type": SQUARE, "base_freq": 0.2, "freq_ramp": -0.25, "duty": 0.5,
			"env_sustain": 0.05, "env_decay": 0.2, "env_punch": 0.6,
			"lpf_freq": 0.32, "lpf_resonance": 0.5, "hpf_freq": 0.02},
	# Landing a jump on both feet: the surface's step, heavier and longer.
	"land_stone": {"wave_type": NOISE, "base_freq": 0.2, "freq_ramp": -0.2,
			"env_sustain": 0.08, "env_decay": 0.3, "env_punch": 0.6,
			"lpf_freq": 0.45, "hpf_freq": 0.03},
	"land_sand": {"wave_type": NOISE, "base_freq": 0.5, "freq_ramp": -0.15,
			"env_attack": 0.06, "env_sustain": 0.1, "env_decay": 0.32,
			"lpf_freq": 0.24, "lpf_resonance": 0.15, "hpf_freq": 0.05},
	"land_wood": {"wave_type": SQUARE, "base_freq": 0.14, "freq_ramp": -0.2, "duty": 0.5,
			"env_sustain": 0.06, "env_decay": 0.3, "env_punch": 0.7,
			"lpf_freq": 0.26, "lpf_resonance": 0.55, "hpf_freq": 0.01},
	# A knocked-down body hitting the floor flat: a dull thud, duller than
	# the slam's ground_bounce.
	"body_fall": {"wave_type": NOISE, "base_freq": 0.1, "freq_ramp": -0.12,
			"env_sustain": 0.12, "env_decay": 0.38, "env_punch": 0.55, "lpf_freq": 0.18},
	# Getting up: a quick scuff, cloth and feet on the floor.
	"wakeup": {"wave_type": NOISE, "base_freq": 0.45, "freq_ramp": 0.12,
			"env_attack": 0.12, "env_sustain": 0.1, "env_decay": 0.3,
			"lpf_freq": 0.4, "lpf_ramp": 0.1, "hpf_freq": 0.15},
	"perfect_dodge": {"wave_type": SINE, "base_freq": 0.62, "env_sustain": 0.05,
			"env_decay": 0.4, "env_punch": 0.4, "arp_speed": 0.55, "arp_mod": 0.5,
			"vib_strength": 0.05, "vib_speed": 0.6, "pha_offset": 0.05},
	# --- ki / specials --------------------------------------------------------
	"teleport": {"wave_type": SQUARE, "base_freq": 0.3, "freq_ramp": 0.5, "freq_dramp": 0.2,
			"duty": 0.2, "duty_ramp": 0.3, "env_sustain": 0.15, "env_decay": 0.25,
			"pha_offset": 0.2, "pha_ramp": 0.3, "hpf_freq": 0.15},
	"vanish": {"wave_type": SAW, "base_freq": 0.75, "freq_ramp": -0.4,
			"env_sustain": 0.15, "env_decay": 0.32, "env_punch": 0.3,
			"pha_offset": 0.3, "pha_ramp": -0.2, "hpf_freq": 0.1},
	"reappear": {"wave_type": SQUARE, "base_freq": 0.5, "freq_ramp": -0.3, "duty": 0.3,
			"env_sustain": 0.08, "env_decay": 0.22, "hpf_freq": 0.2},
	"vanish_battle_end": {"wave_type": SQUARE, "base_freq": 0.45, "env_sustain": 0.06,
			"env_decay": 0.3, "env_punch": 0.5, "arp_speed": 0.6, "arp_mod": -0.3, "hpf_freq": 0.1},
	"ki_blast": {"wave_type": SAW, "base_freq": 0.7, "freq_limit": 0.2, "freq_ramp": -0.3,
			"env_sustain": 0.15, "env_decay": 0.3, "env_punch": 0.35,
			"pha_offset": 0.12, "hpf_freq": 0.12},
	"ki_charge_start": {"wave_type": SAW, "base_freq": 0.15, "freq_ramp": 0.3,
			"env_attack": 0.1, "env_sustain": 0.2, "env_decay": 0.35,
			"vib_strength": 0.2, "vib_speed": 0.5, "pha_offset": 0.2, "lpf_freq": 0.6},
	# Looped while charging: flat envelope so the loop seam is inaudible.
	"ki_charge_loop": {"wave_type": NOISE, "base_freq": 0.18, "env_sustain": 0.75,
			"env_decay": 0.0, "lpf_freq": 0.4, "lpf_resonance": 0.5,
			"vib_strength": 0.3, "vib_speed": 0.4, "pha_offset": 0.25},
	# Taunt: cocky two-note "wah-wah" warble.
	"taunt": {"wave_type": SQUARE, "base_freq": 0.35, "duty": 0.3,
			"env_sustain": 0.25, "env_decay": 0.3, "arp_speed": 0.5, "arp_mod": -0.25,
			"vib_strength": 0.2, "vib_speed": 0.45, "lpf_freq": 0.7},
	# Taunt finished: ki surges up.
	"taunt_done": {"wave_type": SAW, "base_freq": 0.25, "freq_ramp": 0.35,
			"env_sustain": 0.1, "env_decay": 0.3, "env_punch": 0.3,
			"pha_offset": 0.2, "pha_ramp": 0.1, "lpf_freq": 0.7},
	"not_enough_ki": {"wave_type": SQUARE, "base_freq": 0.16, "freq_ramp": -0.05,
			"env_sustain": 0.2, "env_decay": 0.2, "lpf_freq": 0.6},
	"super_rush": {"wave_type": SQUARE, "base_freq": 0.25, "freq_ramp": 0.3, "duty": 0.4,
			"duty_ramp": -0.2, "env_sustain": 0.25, "env_decay": 0.38,
			"vib_strength": 0.15, "vib_speed": 0.6, "repeat_speed": 0.55},
	"beam_charge": {"wave_type": SAW, "base_freq": 0.12, "freq_ramp": 0.2,
			"env_attack": 0.3, "env_sustain": 0.4, "env_decay": 0.2,
			"vib_strength": 0.15, "vib_speed": 0.7, "pha_offset": 0.3, "pha_ramp": 0.1,
			"lpf_freq": 0.5, "lpf_ramp": 0.15},
	"beam_fire": {"wave_type": NOISE, "base_freq": 0.3, "env_sustain": 0.55,
			"env_decay": 0.55, "env_punch": 0.5, "pha_offset": 0.2, "pha_ramp": 0.05,
			"lpf_freq": 0.6, "lpf_resonance": 0.3, "vib_strength": 0.2, "vib_speed": 0.3},
	"ultimate": {"wave_type": SAW, "base_freq": 0.1, "freq_ramp": 0.25, "freq_dramp": 0.05,
			"env_attack": 0.1, "env_sustain": 0.4, "env_decay": 0.5, "env_punch": 0.3,
			"vib_strength": 0.3, "vib_speed": 0.5, "pha_offset": 0.4, "pha_ramp": -0.1,
			"lpf_freq": 0.7},
	# --- match flow -----------------------------------------------------------
	"round_start": {"wave_type": SQUARE, "base_freq": 0.45, "env_sustain": 0.15,
			"env_decay": 0.32, "env_punch": 0.2, "hpf_freq": 0.1},
	"fight": {"wave_type": SQUARE, "base_freq": 0.35, "duty": 0.3, "env_sustain": 0.15,
			"env_decay": 0.45, "env_punch": 0.5, "arp_speed": 0.62, "arp_mod": 0.45,
			"vib_strength": 0.05, "vib_speed": 0.5},
	"time_up": {"wave_type": SQUARE, "base_freq": 0.4, "freq_ramp": -0.15, "duty": 0.3,
			"env_sustain": 0.4, "env_decay": 0.4, "repeat_speed": 0.5},
	"timer_tick": {"wave_type": SINE, "base_freq": 0.55, "env_sustain": 0.05,
			"env_decay": 0.18, "hpf_freq": 0.1},
	"match_win": {"wave_type": SQUARE, "base_freq": 0.3, "duty": 0.25, "env_sustain": 0.5,
			"env_decay": 0.6, "env_punch": 0.4, "arp_speed": 0.55, "arp_mod": 0.55,
			"vib_strength": 0.1, "vib_speed": 0.6},
	# --- co-op ----------------------------------------------------------------
	# Teammate down: a heavy falling thud with a sinking tone.
	"downed": {"wave_type": SQUARE, "base_freq": 0.32, "freq_ramp": -0.35, "duty": 0.3,
			"env_sustain": 0.2, "env_decay": 0.5, "env_punch": 0.4, "lpf_freq": 0.6},
	# Revive starting: soft rising shimmer.
	"revive_start": {"wave_type": SINE, "base_freq": 0.3, "freq_ramp": 0.15,
			"env_attack": 0.1, "env_sustain": 0.15, "env_decay": 0.3,
			"vib_strength": 0.2, "vib_speed": 0.6},
	# Revived: bright rising arpeggio.
	"revived": {"wave_type": SQUARE, "base_freq": 0.35, "duty": 0.25, "env_sustain": 0.25,
			"env_decay": 0.45, "env_punch": 0.3, "arp_speed": 0.6, "arp_mod": 0.5, "hpf_freq": 0.05},
	# Bled out: long falling tone.
	"out": {"wave_type": SAW, "base_freq": 0.3, "freq_ramp": -0.2, "env_sustain": 0.35,
			"env_decay": 0.55, "lpf_freq": 0.45, "vib_strength": 0.15, "vib_speed": 0.4},
	# Enemy appearing at the ring edge: reversed-vanish zip.
	"enemy_entry": {"wave_type": SAW, "base_freq": 0.25, "freq_ramp": 0.45,
			"env_attack": 0.05, "env_sustain": 0.08, "env_decay": 0.25, "pha_offset": 0.2,
			"hpf_freq": 0.1},
	# A third party breaking a throw / vanish battle: sharp crack.
	"lock_broken": {"wave_type": NOISE, "base_freq": 0.6, "freq_ramp": -0.3,
			"env_sustain": 0.06, "env_decay": 0.3, "env_punch": 0.8, "hpf_freq": 0.15},
	# Wave entering: low brassy swell with vibrato, like a gong call.
	"wave_start": {"wave_type": SQUARE, "base_freq": 0.22, "freq_ramp": 0.08, "duty": 0.4,
			"env_attack": 0.15, "env_sustain": 0.35, "env_decay": 0.45, "env_punch": 0.2,
			"vib_strength": 0.25, "vib_speed": 0.5, "lpf_freq": 0.7},
	# Wave cleared: short rising two-step chime.
	"wave_clear": {"wave_type": SINE, "base_freq": 0.42, "env_sustain": 0.2,
			"env_decay": 0.4, "env_punch": 0.35, "arp_speed": 0.5, "arp_mod": 0.45,
			"hpf_freq": 0.05},
	# --- ringside crowd (CrowdSfx) --------------------------------------------
	# Many voices at once are noise shaped like a mouth: a low-pass with some
	# resonance in the voice's range (0.3-2 kHz), slow in and out; quiet in
	# the synth (sound_vol) so the resonance doesn't clip. Murmur: dull and
	# flat, looped (no envelope, like ki_charge_loop).
	"crowd_loop": {"wave_type": NOISE, "base_freq": 0.2, "sound_vol": 0.15, "env_sustain": 1.0,
			"env_decay": 0.0, "lpf_freq": 0.14, "lpf_resonance": 0.3, "hpf_freq": 0.06,
			"vib_strength": 0.2, "vib_speed": 0.12},
	# Cheer: brighter "yeah!", up quickly and trailing off.
	"crowd_cheer": {"wave_type": NOISE, "base_freq": 0.26, "freq_ramp": 0.08, "sound_vol": 0.15,
			"env_attack": 0.3, "env_sustain": 0.42, "env_decay": 0.75, "env_punch": 0.2,
			"lpf_freq": 0.19, "lpf_resonance": 0.45, "hpf_freq": 0.12,
			"vib_strength": 0.25, "vib_speed": 0.22},
	# Roar: the same, everybody at once: longer, opening up.
	"crowd_roar": {"wave_type": NOISE, "base_freq": 0.28, "freq_ramp": 0.06, "sound_vol": 0.15,
			"env_attack": 0.35, "env_sustain": 0.65, "env_decay": 0.95, "env_punch": 0.3,
			"lpf_freq": 0.18, "lpf_ramp": 0.02, "lpf_resonance": 0.4, "hpf_freq": 0.1,
			"vib_strength": 0.3, "vib_speed": 0.2},
	# Groan: a dull "ohhh" sinking.
	"crowd_groan": {"wave_type": NOISE, "base_freq": 0.2, "freq_ramp": -0.1, "sound_vol": 0.15,
			"env_attack": 0.25, "env_sustain": 0.4, "env_decay": 0.7,
			"lpf_freq": 0.15, "lpf_ramp": -0.05, "lpf_resonance": 0.55, "hpf_freq": 0.05,
			"vib_strength": 0.15, "vib_speed": 0.15},
	# --- results screen -------------------------------------------------------
	# Someone won: a brassy "ta-DAAA", the first note then up a fifth
	# (arp_mod 0.6 = period x0.68), held with a late vibrato; fuller and
	# longer (~1.8 s) than the match_win blip just before it.
	"results_victory": {"wave_type": SAW, "base_freq": 0.27, "env_attack": 0.02,
			"env_sustain": 0.55, "env_decay": 0.7, "env_punch": 0.35,
			"arp_speed": 0.42, "arp_mod": 0.6, "vib_strength": 0.12, "vib_speed": 0.3,
			"pha_offset": 0.1, "lpf_freq": 0.75, "lpf_resonance": 0.2},
	# Nobody won (a draw, a wiped run): a muffled "wah-wahhh", a step down
	# (arp_mod -0.16 = period x1.26, about a major third) sliding lower, with
	# a slow trombone wobble.
	"results_defeat": {"wave_type": SAW, "base_freq": 0.24, "freq_ramp": -0.08,
			"env_attack": 0.03, "env_sustain": 0.5, "env_decay": 0.6,
			"arp_speed": 0.42, "arp_mod": -0.16, "vib_strength": 0.25, "vib_speed": 0.29,
			"lpf_freq": 0.42, "lpf_resonance": 0.35},
	# --- story pickups --------------------------------------------------------
	# Coin: the classic two-note pickup chirp, short and bright.
	"coin": {"wave_type": SQUARE, "base_freq": 0.52, "duty": 0.3, "env_sustain": 0.04,
			"env_decay": 0.22, "env_punch": 0.35, "arp_speed": 0.62, "arp_mod": 0.45, "hpf_freq": 0.1},
	# Coin drop: gold spilling out of a hit enemy, a falling tinkle that
	# repeats while the coins are in the air (they can't be taken yet).
	"coin_drop": {"wave_type": SQUARE, "base_freq": 0.6, "duty": 0.4, "freq_ramp": -0.08,
			"env_sustain": 0.22, "env_decay": 0.4, "env_punch": 0.25, "arp_speed": 0.55,
			"arp_mod": 0.3, "repeat_speed": 0.62, "hpf_freq": 0.18},
	# Health orb: a soft rising sine shimmer, longer than the coin.
	"heal_orb": {"wave_type": SINE, "base_freq": 0.34, "freq_ramp": 0.18, "env_attack": 0.04,
			"env_sustain": 0.18, "env_decay": 0.35, "vib_strength": 0.12, "vib_speed": 0.55,
			"pha_offset": 0.08, "hpf_freq": 0.05},
	# --- menus ----------------------------------------------------------------
	"ui_move": {"wave_type": SQUARE, "base_freq": 0.5, "env_sustain": 0.05,
			"env_decay": 0.14, "hpf_freq": 0.15},
	"ui_confirm": {"wave_type": SQUARE, "base_freq": 0.45, "env_sustain": 0.08,
			"env_decay": 0.25, "env_punch": 0.3, "arp_speed": 0.6, "arp_mod": 0.4, "hpf_freq": 0.1},
	# Starting a run: a long rising fanfare step, far bigger than ui_confirm.
	"ui_start": {"wave_type": SAW, "base_freq": 0.27, "freq_ramp": 0.06, "env_sustain": 0.34,
			"env_decay": 0.55, "env_punch": 0.55, "vib_strength": 0.08, "vib_speed": 0.5,
			"arp_speed": 0.52, "arp_mod": 0.42, "pha_offset": 0.12, "pha_ramp": -0.06,
			"lpf_freq": 0.6, "lpf_ramp": 0.12, "hpf_freq": 0.05},
	"ui_back": {"wave_type": SQUARE, "base_freq": 0.4, "freq_ramp": -0.3,
			"env_sustain": 0.06, "env_decay": 0.2, "hpf_freq": 0.1},
	"pause": {"wave_type": SINE, "base_freq": 0.4, "env_sustain": 0.1, "env_decay": 0.3,
			"arp_speed": 0.65, "arp_mod": -0.4},
}


func _init() -> void:
	var force := "--force" in OS.get_cmdline_user_args()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SFS_DIR))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(WAV_DIR))
	var failed := false
	for name: String in PRESETS:
		var path := SFS_DIR + name + ".sfs"
		if FileAccess.file_exists(path) and not force:
			continue
		var err: Error = SfxrParams.from_dict(PRESETS[name]).save_sfs(path)
		print("write ", path, " -> ", error_string(err))
		failed = failed or err != OK
	for file in DirAccess.get_files_at(SFS_DIR):
		if file.get_extension() == "sfs":
			failed = not _render(file.get_basename()) or failed
	quit(1 if failed else 0)


func _render(name: String) -> bool:
	var params := SfxrParams.new()
	var err := params.load_sfs(SFS_DIR + name + ".sfs")
	if err != OK:
		printerr("bad .sfs ", name, ": ", error_string(err))
		return false
	var samples := SfxrSynth.render(params, hash(name))
	var pk := SfxrSynth.peak(samples)
	var gain := NORMALIZE_PEAK / pk if pk > 0.0 else 1.0
	var path := WAV_DIR + name + ".wav"
	err = SfxrSynth.to_stream(samples, gain).save_to_wav(path)
	print("render %s (%.2fs, peak %.2f) -> %s" % [path, samples.size() / float(SfxrSynth.SAMPLE_RATE), pk, error_string(err)])
	return err == OK
