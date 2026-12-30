/* See synth.h. Freestanding C: no libc, no libm. */
#include "synth.h"

#include <stddef.h>

#define MAX_VOICES 128
#define SOFT_VOICES 112 /* past this many, the oldest voice fades out to make room */
#define STEAL_FADE_SECONDS 0.05f
#define MAX_LANES 16 /* supersaw unison ceiling */
#define ORBITS 16
#define MAX_ZONES 32 /* recorded notes in the sample file */
#define SAMPLE_MAGIC 0x31534847u /* "GHS1" */
#define PCM_SCALE (1.0f / 32768.0f)
#define MAX_EVENTS 2048
#define CHUNK 128 /* frames mixed per pass */
#define CTRL 16 /* samples between pitch / filter updates */
#define DELAY_FRAMES 131072 /* power of two, > 2 s at 48 kHz */
#define DELAY_MAX_SECONDS 2.0f
#define COMBS 4
#define ALLPASSES 2
#define COMB_FRAMES 4096
#define ALLPASS_FRAMES 2048
#define REVERB_REF_RATE 44100.0f /* the tunings below are in frames at this rate */
#define REVERB_STEREO_SPREAD 23
#define REVERB_INPUT_GAIN 0.06f
#define REVERB_DAMP 0.25f
#define REVERB_MEAN_COMB_FRAMES 1234.0f /* mean of COMB_TUNING */
#define REVERB_MAX_FEEDBACK 0.98f
#define REVERB_MIN_SECONDS 0.05f
#define REVERB_MAX_SECONDS 10.0f
#define LOG2_THOUSAND 9.965784f /* -60 dB = 1/1000 */
#define ALLPASS_FEEDBACK 0.5f
#define DEFAULT_DELAY_SECONDS 0.25f
#define DEFAULT_DELAY_FEEDBACK 0.5f
#define MAX_DELAY_FEEDBACK 0.95f
#define DEFAULT_ROOM_SECONDS 2.0f /* superdough's roomsize default */
#define MIN_ENV_SECONDS 0.001f
#define MAX_NOTE_SECONDS 60.0 /* longest hold / envelope stage */
#define MAX_SCHEDULE_AHEAD_SECONDS 30.0 /* events later than this are refused */
#define MAX_SAMPLE 8.0f /* anything louder (or not a number) is a broken voice */
#define DRUM_ATTACK_SECONDS 0.001f
#define DRUM_RELEASE_SECONDS 0.005f
#define DECAY_TAUS_TO_SILENCE 6.9f /* e^-6.9 = -60 dB */
#define SBD_TAUS_PER_DECAY 4.0f /* the sbd body / pitch drop reach ~-35 dB at their time */
#define SBD_SHAPE 0.5f
#define SBD_NOISE_LEVEL 0.5f
#define SBD_NOISE_TAU 0.008f /* ~25 ms click */
#define MIN_CUTOFF 20.0f
#define MAX_CUTOFF_RATIO 0.45f /* of the sample rate */
#define SEMITONE_RATIO 0.059463f /* 2^(1/12) - 1 */
#define DEFAULT_PULSE_WIDTH 0.5f
#define MIN_PULSE_WIDTH 0.01f
/* Master bus: a gentle glue compressor, then a peak limiter. */
#define COMP_THRESHOLD 0.5f /* -6 dBFS */
#define COMP_RATIO 3.0f
#define COMP_ATTACK_SECONDS 0.01f
#define COMP_RELEASE_SECONDS 0.15f
#define LIMIT_CEILING 0.891f /* -1 dBFS */
#define LIMIT_RELEASE_SECONDS 0.08f
#define ANTI_DENORMAL 1e-20f
#define NOISE_SEED 0x9E3779B9u
#define PI 3.14159265358979f
#define TWO_PI 6.28318530717959f
#define SQRT2 1.41421356f
#define INV_LN2 1.44269504f
#define LN2 0.69314718f
#define SRC_CLAP_BURST 64 /* internal: a later burst of SYN_SRC_CP; SYN_RESERVED = 1 for the tail */

static const int COMB_TUNING[COMBS] = { 1116, 1188, 1277, 1356 };
static const int ALLPASS_TUNING[ALLPASSES] = { 556, 441 };

typedef struct {
	int active;
	int wave;
	int32_t age, hold, release; /* samples */
	int32_t fade, fade_len; /* stolen: samples left of the fade-out */
	float freq, phase, dt, gain;
	float attack, decay, sustain; /* attack / decay in samples */
	int exp_env; /* drums: exponential decay instead of the ADSR */
	float exp_level, exp_coef;
	float pitch_oct, pitch_env, pitch_coef; /* drum pitch sweep, per CTRL step */
	float penv, p_attack, p_decay, p_sustain, p_release, p_anchor; /* pitch envelope (samples) */
	int p_exp;
	float noise_mix;
	float fm_index, fm_ratio, fm_phase, fm_dt, fm_dev;
	int fm_env;
	float fm_attack, fm_decay, fm_sustain, fm_release;
	float vib_dt, vib_depth, vib_phase;
	int lanes, stereo;
	float lane_phase[MAX_LANES], lane_ratio[MAX_LANES], lane_l[MAX_LANES], lane_r[MAX_LANES];
	float pw, pw_dt, pw_sweep, pw_phase;
	const int16_t *pcm; /* sampled voice: its zone's loop */
	int32_t pcm_frames;
	float pcm_step; /* frames per cycle of the note */
	double pcm_pos;
	float cutoff, lp_k, lp_env, lp_attack, lp_decay, lp_sustain, lp_release;
	float lp_a1, lp_a2, lp_a3, lp_ic1[2], lp_ic2[2];
	float hcutoff, hp_k, hp_a1, hp_a2, hp_a3, hp_ic1[2], hp_ic2[2];
	float shape_k, crush_steps;
	float trem_dt, trem_depth, trem_skew, trem_phase;
	int trem_shape;
	int orbit;
	float pan_l, pan_r, delay_send, room_send;
	float pink0, pink1, pink2, brown;
	uint32_t rng;
} Voice;

typedef struct {
	int64_t start; /* sample index */
	float f[SYN_EVENT_FIELDS];
} Event;

typedef struct {
	float buf[COMB_FRAMES];
	int len, pos;
	float store;
} Comb;

typedef struct {
	float buf[ALLPASS_FRAMES];
	int len, pos;
} Allpass;

typedef struct {
	int bank;
	const int16_t *pcm;
	int32_t frames;
	float rate, freq;
} Zone;

struct Synth {
	float rate;
	float master_gain;
	int64_t now;
	uint32_t rng;
	Voice voices[MAX_VOICES];
	Event events[MAX_EVENTS];
	int event_count;
	float delay_l[DELAY_FRAMES], delay_r[DELAY_FRAMES];
	int delay_pos, delay_len;
	float delay_feedback;
	Comb combs[2][COMBS];
	Allpass allpasses[2][ALLPASSES];
	float comb_feedback;
	float duck_level[ORBITS], duck_step[ORBITS]; /* gain now, recovery per sample */
	int ducked[ORBITS]; /* this chunk: duck_gain[o] holds the per-frame gain */
	float duck_gain[ORBITS][CHUNK];
	float comp_env, comp_attack, comp_release;
	float limit_env, limit_release;
	/* Kept by syn_reset(), which clears everything above. */
	int zone_count;
	Zone zones[MAX_ZONES];
};

/* ---- math without libm ---- */

static float f_floor(float x) {
	int32_t i = (int32_t)x;
	return (float)(i - (x < (float)i));
}

static float f_clamp(float x, float lo, float hi) {
	return x < lo ? lo : (x > hi ? hi : x);
}

static float f_abs(float x) {
	return x < 0.0f ? -x : x;
}

/* sin(2 pi t) for t in [-0.5, 0.5]; error below 4e-6. */
static float sin_turn(float t) {
	if (t > 0.25f) {
		t = 0.5f - t;
	} else if (t < -0.25f) {
		t = -0.5f - t;
	}
	float x = t * TWO_PI;
	float x2 = x * x;
	return x * (1.0f + x2 * (-1.0f / 6.0f + x2 * (1.0f / 120.0f + x2 * (-1.0f / 5040.0f + x2 * (1.0f / 362880.0f)))));
}

static float sin_rad(float x) {
	float t = x * (1.0f / TWO_PI);
	return sin_turn(t - f_floor(t + 0.5f));
}

static float cos_rad(float x) {
	return sin_rad(x + PI * 0.5f);
}

/* 2^x; relative error below 2e-5. */
static float exp2_approx(float x) {
	x = f_clamp(x, -60.0f, 60.0f);
	float whole = f_floor(x);
	float y = (x - whole) * LN2;
	float frac = 1.0f + y * (1.0f + y * (0.5f + y * (1.0f / 6.0f + y * (1.0f / 24.0f + y * (1.0f / 120.0f + y * (1.0f / 720.0f))))));
	union {
		float f;
		uint32_t u;
	} scale;
	scale.u = (uint32_t)((int32_t)whole + 127) << 23;
	return frac * scale.f;
}

/* log2(x) for x > 0; error below 0.005 (enough for gain computers). */
static float log2_approx(float x) {
	union {
		float f;
		uint32_t u;
	} v;
	v.f = x;
	float exponent = (float)((int32_t)((v.u >> 23) & 255u) - 127);
	v.u = (v.u & 0x007FFFFFu) | 0x3F800000u; /* mantissa in [1, 2) */
	float m = v.f;
	return exponent + (-0.34484843f * m + 2.02466578f) * m - 0.67487759f;
}

static uint32_t xorshift(uint32_t x) {
	x ^= x << 13;
	x ^= x >> 17;
	x ^= x << 5;
	return x;
}

/* Each voice has its own generator, so the output does not depend on how
 * rendering is split into calls. */
static float noise(Voice *v) {
	v->rng = xorshift(v->rng);
	return (float)(int32_t)v->rng * (1.0f / 2147483648.0f);
}

static void zero(void *ptr, uint32_t bytes) {
	volatile unsigned char *p = (volatile unsigned char *)ptr; /* volatile: no memset call */
	while (bytes--) {
		*p++ = 0;
	}
}

/* ---- envelopes and filters ---- */

static float adsr(float age, float attack, float decay, float sustain) {
	if (age < attack) {
		return age / attack;
	}
	if (age < attack + decay) {
		return 1.0f - (1.0f - sustain) * (age - attack) / decay;
	}
	return sustain;
}

/* The ADSR while held, then a linear release from the level at note-off. */
static float envelope(int32_t age, int32_t hold, float attack, float decay, float sustain, float release) {
	if (age < hold) {
		return adsr((float)age, attack, decay, sustain);
	}
	float left = 1.0f - (float)(age - hold) / release;
	return left > 0.0f ? adsr((float)hold, attack, decay, sustain) * left : 0.0f;
}

/* The ADSR with exponential-style segments: each ramp moves fast first and
 * settles (attack rises late), between the same levels as envelope(), so
 * sustain and the release's start are unchanged. */
static float curved_envelope(int32_t age, int32_t hold, float attack, float decay, float sustain, float release) {
	float at = (float)(age < hold ? age : hold);
	float level;
	if (at < attack) {
		float x = at / attack;
		level = x * x * x;
	} else if (at < attack + decay) {
		float y = 1.0f - (at - attack) / decay;
		level = sustain + (1.0f - sustain) * y * y * y;
	} else {
		level = sustain;
	}
	if (age < hold) {
		return level;
	}
	float left = 1.0f - (float)(age - hold) / release;
	return left > 0.0f ? level * left * left * left : 0.0f;
}

/* State-variable filter coefficients (trapezoidal integration). */
static void svf_coefficients(float rate, float cutoff, float k, float *a1, float *a2, float *a3) {
	float turn = f_clamp(cutoff, MIN_CUTOFF, rate * MAX_CUTOFF_RATIO) / rate * 0.5f;
	float g = sin_turn(turn) / sin_turn(turn + 0.25f); /* tan(pi fc / rate) */
	*a1 = 1.0f / (1.0f + g * (g + k));
	*a2 = g * *a1;
	*a3 = g * *a2;
}

static float poly_blep(float t, float dt) {
	if (dt <= 0.0f) {
		return 0.0f;
	}
	if (t < dt) {
		t /= dt;
		return t + t - t * t - 1.0f;
	}
	if (t > 1.0f - dt) {
		t = (t - 1.0f) / dt;
		return t * t + t + t + 1.0f;
	}
	return 0.0f;
}

/* ---- voices ---- */

static float seconds_to_samples(const Synth *s, float seconds) {
	return (seconds > MIN_ENV_SECONDS ? seconds : MIN_ENV_SECONDS) * s->rate;
}

/* A free voice. Past SOFT_VOICES the oldest voice that is not already
 * fading starts a short fade-out (no click); only when every voice is busy
 * is the oldest cut. */
static Voice *allocate_voice(Synth *s) {
	Voice *free_voice = 0;
	Voice *oldest = 0;
	Voice *oldest_unfaded = 0;
	int playing = 0; /* active and not already fading out */
	for (int i = 0; i < MAX_VOICES; i++) {
		Voice *v = &s->voices[i];
		if (!v->active) {
			if (!free_voice) {
				free_voice = v;
			}
			continue;
		}
		if (!oldest || v->age > oldest->age) {
			oldest = v;
		}
		if (v->fade_len == 0) {
			playing++;
			if (!oldest_unfaded || v->age > oldest_unfaded->age) {
				oldest_unfaded = v;
			}
		}
	}
	if (!free_voice) {
		return oldest; /* every slot busy: cut the oldest, fading or not */
	}
	if (playing >= SOFT_VOICES && oldest_unfaded) {
		oldest_unfaded->fade_len = (int32_t)(STEAL_FADE_SECONDS * s->rate);
		oldest_unfaded->fade = oldest_unfaded->fade_len;
	}
	return free_voice;
}

/* Per-sample multiplier that decays by 1/e every `tau` seconds. */
static float decay_coef(const Synth *s, float tau, int samples_per_step) {
	return exp2_approx(-INV_LN2 * (float)samples_per_step / (tau * s->rate));
}

static void setup_lanes(Voice *v, const float *f) {
	int n = (int)(f[SYN_UNISON] + 0.999f);
	n = n < 1 ? 1 : (n > MAX_LANES ? MAX_LANES : n);
	float detune = f[SYN_DETUNE] > 0.0f ? f[SYN_DETUNE] : 0.0f;
	float spread = f_clamp(f[SYN_SPREAD], 0.0f, 1.0f);
	/* 1/sqrt(n) keeps the stack about as loud as one saw (random phases). */
	float norm = 1.0f;
	for (int i = 0; i < 8; i++) {
		norm = 0.5f * (norm + 1.0f / ((float)n * norm));
	}
	v->lanes = n;
	v->stereo = n > 1 && spread > 0.0f;
	for (int i = 0; i < n; i++) {
		float semis = n > 1 ? (float)i * detune / (float)(n - 1) - detune * 0.5f : 0.0f;
		v->lane_ratio[i] = exp2_approx(semis / 12.0f);
		v->lane_phase[i] = (noise(v) + 1.0f) * 0.5f;
		float side = n > 1 ? ((i & 1) ? 1.0f : -1.0f) : 0.0f;
		float pos = 0.5f + 0.5f * spread * side;
		/* Equal power per lane, scaled so a centred lane is at unit gain. */
		v->lane_l[i] = cos_rad(pos * PI * 0.5f) * SQRT2 * norm;
		v->lane_r[i] = sin_rad(pos * PI * 0.5f) * SQRT2 * norm;
	}
}

/* The recorded note of `bank` nearest to `freq` (as a ratio), or null. */
static const Zone *find_zone(const Synth *s, int bank, float freq) {
	const Zone *best = 0;
	float best_ratio = 0.0f;
	for (int i = 0; i < s->zone_count; i++) {
		const Zone *z = &s->zones[i];
		if (z->bank != bank) {
			continue;
		}
		float ratio = z->freq > freq ? z->freq / freq : freq / z->freq;
		if (!best || ratio < best_ratio) {
			best = z;
			best_ratio = ratio;
		}
	}
	return best;
}

/* Starts a voice from event fields. exp_tau > 0 selects a drum-style
 * exponential decay; pitch_oct sweeps the pitch down from that many octaves
 * above freq with time constant pitch_tau. */
static void start_voice(Synth *s, const float *f, int wave, float exp_tau, float pitch_oct, float pitch_tau) {
	Voice *v = allocate_voice(s);
	zero(v, sizeof(Voice));
	v->active = 1;
	s->rng = xorshift(s->rng);
	v->rng = s->rng;
	v->wave = wave;
	v->freq = f[SYN_FREQ];
	v->gain = f[SYN_GAIN];
	v->orbit = (int)f[SYN_ORBIT];
	v->noise_mix = f_clamp(f[SYN_NOISE], 0.0f, 1.0f);
	if (exp_tau > 0.0f) {
		v->exp_env = 1;
		v->exp_level = 1.0f;
		v->exp_coef = decay_coef(s, exp_tau, 1);
		v->attack = seconds_to_samples(s, DRUM_ATTACK_SECONDS);
		v->hold = (int32_t)(exp_tau * DECAY_TAUS_TO_SILENCE * s->rate);
		v->release = (int32_t)seconds_to_samples(s, DRUM_RELEASE_SECONDS);
	} else {
		v->attack = seconds_to_samples(s, f[SYN_ATTACK]);
		v->decay = seconds_to_samples(s, f[SYN_DECAY]);
		v->sustain = f_clamp(f[SYN_SUSTAIN], 0.0f, 1.0f);
		v->hold = (int32_t)seconds_to_samples(s, f[SYN_DURATION]);
		v->release = (int32_t)seconds_to_samples(s, f[SYN_RELEASE]);
	}
	if (pitch_oct != 0.0f) {
		v->pitch_oct = pitch_oct;
		v->pitch_env = 1.0f;
		v->pitch_coef = decay_coef(s, pitch_tau, CTRL);
	}
	if (f[SYN_PENV] != 0.0f) {
		v->penv = f[SYN_PENV];
		v->p_attack = seconds_to_samples(s, f[SYN_PATTACK]);
		v->p_decay = seconds_to_samples(s, f[SYN_PDECAY]);
		v->p_sustain = f_clamp(f[SYN_PSUSTAIN], 0.0f, 1.0f);
		v->p_release = seconds_to_samples(s, f[SYN_PRELEASE]);
		v->p_anchor = f[SYN_PANCHOR];
		v->p_exp = f[SYN_PCURVE] >= 0.5f;
	}
	if (f[SYN_FMI] != 0.0f) {
		v->fm_index = f[SYN_FMI];
		v->fm_ratio = f[SYN_FMH] > 0.0f ? f[SYN_FMH] : 1.0f;
		v->fm_env = (int)f[SYN_FMENV];
		v->fm_attack = seconds_to_samples(s, f[SYN_FMATTACK]);
		v->fm_decay = seconds_to_samples(s, f[SYN_FMDECAY]);
		v->fm_sustain = f_clamp(f[SYN_FMSUSTAIN], 0.0f, 1.0f);
		v->fm_release = seconds_to_samples(s, f[SYN_FMRELEASE]);
	}
	if (f[SYN_VIB] > 0.0f && f[SYN_VIBMOD] != 0.0f) {
		v->vib_dt = f[SYN_VIB] * (float)CTRL / s->rate;
		v->vib_depth = f[SYN_VIBMOD] * SEMITONE_RATIO;
	}
	if (wave == SYN_SRC_SUPERSAW) {
		setup_lanes(v, f);
	}
	if (wave >= SYN_SRC_SAMPLE) {
		const Zone *z = find_zone(s, wave - SYN_SRC_SAMPLE, v->freq);
		if (!z) {
			v->active = 0;
			return;
		}
		v->pcm = z->pcm;
		v->pcm_frames = z->frames;
		v->pcm_step = z->rate / z->freq;
		v->pcm_pos = (double)((noise(v) + 1.0f) * 0.5f) * (double)z->frames;
		v->stereo = 1;
	}
	if (wave == SYN_SRC_PULSE) {
		v->pw = f[SYN_PW] > 0.0f ? f[SYN_PW] : DEFAULT_PULSE_WIDTH;
		v->pw_sweep = f[SYN_PWSWEEP];
		v->pw_dt = f[SYN_PWRATE] / s->rate;
	}
	if (f[SYN_CUTOFF] > 0.0f) {
		v->cutoff = f[SYN_CUTOFF];
		v->lp_k = 1.0f / (f[SYN_RESONANCE] > 0.05f ? f[SYN_RESONANCE] : 0.05f);
		v->lp_env = f[SYN_LPENV];
		v->lp_attack = seconds_to_samples(s, f[SYN_LPATTACK]);
		v->lp_decay = seconds_to_samples(s, f[SYN_LPDECAY]);
		v->lp_sustain = f_clamp(f[SYN_LPSUSTAIN], 0.0f, 1.0f);
		v->lp_release = seconds_to_samples(s, f[SYN_LPRELEASE]);
	}
	if (f[SYN_HCUTOFF] > 0.0f) {
		v->hcutoff = f[SYN_HCUTOFF];
		v->hp_k = 1.0f / (f[SYN_HRESONANCE] > 0.05f ? f[SYN_HRESONANCE] : 0.05f);
		svf_coefficients(s->rate, v->hcutoff, v->hp_k, &v->hp_a1, &v->hp_a2, &v->hp_a3);
	}
	float shape = f_clamp(f[SYN_SHAPE], 0.0f, 0.99f);
	v->shape_k = shape > 0.0f ? 2.0f * shape / (1.0f - shape) : 0.0f;
	v->crush_steps = f[SYN_CRUSH] > 0.0f ? exp2_approx(f_clamp(f[SYN_CRUSH], 1.0f, 16.0f) - 1.0f) : 0.0f;
	if (f[SYN_TREMRATE] > 0.0f && f[SYN_TREMDEPTH] > 0.0f) {
		v->trem_dt = f[SYN_TREMRATE] / s->rate;
		v->trem_depth = f[SYN_TREMDEPTH];
		v->trem_shape = (int)f[SYN_TREMSHAPE];
		v->trem_skew = f_clamp(f[SYN_TREMSKEW], 0.0f, 1.0f);
		v->trem_phase = f_clamp(f[SYN_TREMPHASE], 0.0f, 1.0f);
	}
	float pan = f_clamp(f[SYN_PAN], 0.0f, 1.0f);
	v->pan_l = cos_rad(pan * PI * 0.5f);
	v->pan_r = sin_rad(pan * PI * 0.5f);
	v->delay_send = f[SYN_DELAY] > 0.0f ? f[SYN_DELAY] : 0.0f;
	v->room_send = f[SYN_ROOM] > 0.0f ? f[SYN_ROOM] : 0.0f;
}

static void copy_fields(float *to, const float *from) {
	for (int i = 0; i < SYN_EVENT_FIELDS; i++) {
		to[i] = from[i];
	}
}

/* One synthesized drum layer: `level` scales the event gain; a filter the
 * event already asks for wins over the layer's own. */
static void drum_layer(Synth *s, const float *event, int wave, float freq, float level, float tau,
		float pitch_oct, float pitch_tau, float lowpass, float highpass) {
	float f[SYN_EVENT_FIELDS];
	copy_fields(f, event);
	f[SYN_FREQ] = freq;
	f[SYN_GAIN] = event[SYN_GAIN] * level;
	f[SYN_FMI] = 0.0f;
	f[SYN_VIB] = 0.0f;
	f[SYN_NOISE] = 0.0f;
	f[SYN_LPENV] = 0.0f;
	f[SYN_PENV] = 0.0f;
	if (f[SYN_CUTOFF] <= 0.0f && lowpass > 0.0f) {
		f[SYN_CUTOFF] = lowpass;
		f[SYN_RESONANCE] = 0.7f;
	}
	if (f[SYN_HCUTOFF] <= 0.0f && highpass > 0.0f) {
		f[SYN_HCUTOFF] = highpass;
		f[SYN_HRESONANCE] = 0.7f;
	}
	start_voice(s, f, wave, tau, pitch_oct, pitch_tau);
}

/* A drum layer that starts `delay` seconds late (clap bursts): queued again. */
static void queue_event(Synth *s, int64_t start, const float *f) {
	if (s->event_count >= MAX_EVENTS) {
		return;
	}
	Event *e = &s->events[s->event_count++];
	e->start = start;
	copy_fields(e->f, f);
}

/* Comb feedback that makes the reverb fall 60 dB in `seconds`. */
static float reverb_feedback(float seconds) {
	seconds = f_clamp(seconds, REVERB_MIN_SECONDS, REVERB_MAX_SECONDS);
	float g = exp2_approx(-LOG2_THOUSAND * REVERB_MEAN_COMB_FRAMES / (seconds * REVERB_REF_RATE));
	return g < REVERB_MAX_FEEDBACK ? g : REVERB_MAX_FEEDBACK;
}

static void start_duck(Synth *s, const float *f) {
	int mask = (int)f[SYN_DUCKORBIT];
	float depth = f_clamp(f[SYN_DUCKDEPTH], 0.0f, 1.0f);
	float recover = seconds_to_samples(s, f[SYN_DUCKATTACK]);
	for (int o = 0; o < ORBITS; o++) {
		if (!(mask & (1 << o))) {
			continue;
		}
		float level = 1.0f - depth;
		if (level < s->duck_level[o]) {
			s->duck_level[o] = level;
		}
		s->duck_step[o] = (1.0f - s->duck_level[o]) / recover;
	}
}

static void start_event(Synth *s, const float *f) {
	int source = (int)f[SYN_SOURCE];
	if (f[SYN_DELAY] > 0.0f) {
		if (f[SYN_DELAYTIME] >= 0.0f) {
			float seconds = f_clamp(f[SYN_DELAYTIME], 0.0f, DELAY_MAX_SECONDS);
			int len = (int)(seconds * s->rate);
			s->delay_len = len < 1 ? 1 : (len > DELAY_FRAMES - 1 ? DELAY_FRAMES - 1 : len);
		}
		if (f[SYN_DELAYFEEDBACK] >= 0.0f) {
			s->delay_feedback = f_clamp(f[SYN_DELAYFEEDBACK], 0.0f, MAX_DELAY_FEEDBACK);
		}
	}
	if (f[SYN_ROOM] > 0.0f && f[SYN_ROOMSIZE] >= 0.0f) {
		s->comb_feedback = reverb_feedback(f[SYN_ROOMSIZE]);
	}
	if (f[SYN_DUCKORBIT] > 0.0f && source != SRC_CLAP_BURST) {
		start_duck(s, f);
	}
	switch (source) {
		case SYN_SRC_BD:
			drum_layer(s, f, SYN_SRC_SINE, 48.0f, 1.0f, 0.11f, 2.3f, 0.03f, 0.0f, 0.0f);
			break;
		case SYN_SRC_SD:
			drum_layer(s, f, SYN_SRC_SINE, 180.0f, 0.7f, 0.05f, 0.8f, 0.02f, 0.0f, 0.0f);
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.75f, 0.06f, 0.0f, 0.0f, 9000.0f, 1400.0f);
			break;
		case SYN_SRC_HH:
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.45f, 0.014f, 0.0f, 0.0f, 0.0f, 7000.0f);
			break;
		case SYN_SRC_OH:
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.4f, 0.09f, 0.0f, 0.0f, 0.0f, 6500.0f);
			break;
		case SYN_SRC_CP: {
			/* Three short bursts 10 ms apart, then the tail. */
			float burst[SYN_EVENT_FIELDS];
			copy_fields(burst, f);
			burst[SYN_SOURCE] = (float)SRC_CLAP_BURST;
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.7f, 0.004f, 0.0f, 0.0f, 3200.0f, 900.0f);
			queue_event(s, s->now + (int64_t)(0.010f * s->rate), burst);
			burst[SYN_RESERVED] = 1.0f;
			queue_event(s, s->now + (int64_t)(0.020f * s->rate), burst);
			break;
		}
		case SRC_CLAP_BURST:
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.7f, f[SYN_RESERVED] > 0.0f ? 0.055f : 0.004f,
					0.0f, 0.0f, 3200.0f, 900.0f);
			break;
		case SYN_SRC_RIM:
			drum_layer(s, f, SYN_SRC_SINE, 1700.0f, 0.6f, 0.008f, 0.0f, 0.0f, 0.0f, 0.0f);
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.4f, 0.004f, 0.0f, 0.0f, 0.0f, 3000.0f);
			break;
		case SYN_SRC_LT:
			drum_layer(s, f, SYN_SRC_SINE, 90.0f, 0.8f, 0.10f, 0.7f, 0.05f, 0.0f, 0.0f);
			break;
		case SYN_SRC_MT:
			drum_layer(s, f, SYN_SRC_SINE, 130.0f, 0.8f, 0.09f, 0.7f, 0.05f, 0.0f, 0.0f);
			break;
		case SYN_SRC_HT:
			drum_layer(s, f, SYN_SRC_SINE, 180.0f, 0.8f, 0.08f, 0.7f, 0.05f, 0.0f, 0.0f);
			break;
		case SYN_SRC_CR:
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.4f, 0.28f, 0.0f, 0.0f, 0.0f, 5000.0f);
			break;
		case SYN_SRC_RD:
			drum_layer(s, f, SYN_SRC_WHITE, 0.0f, 0.3f, 0.16f, 0.0f, 0.0f, 0.0f, 6500.0f);
			break;
		case SYN_SRC_SBD: {
			/* Saturated triangle with an exponential pitch drop, plus a brown-noise click. */
			if (f[SYN_FREQ] <= 0.0f) {
				break;
			}
			float body[SYN_EVENT_FIELDS];
			copy_fields(body, f);
			if (body[SYN_SHAPE] <= 0.0f) {
				body[SYN_SHAPE] = SBD_SHAPE;
			}
			float decay = f[SYN_DECAY] > MIN_ENV_SECONDS ? f[SYN_DECAY] : MIN_ENV_SECONDS;
			float pdecay = f[SYN_PDECAY] > MIN_ENV_SECONDS ? f[SYN_PDECAY] : MIN_ENV_SECONDS;
			drum_layer(s, body, SYN_SRC_TRIANGLE, f[SYN_FREQ], 1.0f, decay / SBD_TAUS_PER_DECAY,
					f[SYN_PENV] / 12.0f, pdecay / SBD_TAUS_PER_DECAY, 0.0f, 0.0f);
			drum_layer(s, f, SYN_SRC_BROWN, 0.0f, SBD_NOISE_LEVEL, SBD_NOISE_TAU, 0.0f, 0.0f, 0.0f, 0.0f);
			break;
		}
		default:
			if (source >= SYN_SRC_SAMPLE && source < SYN_SRC_SAMPLE + SYN_BANKS) {
				if (f[SYN_FREQ] > 0.0f) {
					start_voice(s, f, source, 0.0f, 0.0f, 0.0f);
				}
			} else if (source >= SYN_SRC_SINE && source <= SYN_SRC_PULSE && (f[SYN_FREQ] > 0.0f || (source >= SYN_SRC_WHITE && source <= SYN_SRC_BROWN))) {
				start_voice(s, f, source, 0.0f, 0.0f, 0.0f);
			}
			break;
	}
}

static void voice_control(const Synth *s, Voice *v) {
	float freq = v->freq;
	if (v->pitch_oct != 0.0f) {
		freq *= exp2_approx(v->pitch_oct * v->pitch_env);
		v->pitch_env *= v->pitch_coef;
	}
	if (v->penv != 0.0f) {
		/* Exponential: bends fast, then settles (kick drops). */
		float e = v->p_exp ? curved_envelope(v->age, v->hold, v->p_attack, v->p_decay, v->p_sustain, v->p_release)
						   : envelope(v->age, v->hold, v->p_attack, v->p_decay, v->p_sustain, v->p_release);
		freq *= exp2_approx(v->penv * (e - v->p_anchor) * (1.0f / 12.0f));
	}
	if (v->vib_depth != 0.0f) {
		freq *= 1.0f + v->vib_depth * sin_turn(v->vib_phase - 0.5f);
		v->vib_phase += v->vib_dt;
		v->vib_phase -= f_floor(v->vib_phase);
	}
	v->dt = freq / s->rate;
	if (v->fm_index != 0.0f) {
		float depth = v->fm_index;
		if (v->fm_env) {
			depth *= v->fm_env == 1
					? curved_envelope(v->age, v->hold, v->fm_attack, v->fm_decay, v->fm_sustain, v->fm_release)
					: envelope(v->age, v->hold, v->fm_attack, v->fm_decay, v->fm_sustain, v->fm_release);
		}
		v->fm_dt = v->dt * v->fm_ratio;
		v->fm_dev = depth * v->fm_dt;
	}
	if (v->cutoff > 0.0f) {
		float cutoff = v->cutoff;
		if (v->lp_env != 0.0f) {
			cutoff *= exp2_approx(v->lp_env * envelope(v->age, v->hold, v->lp_attack, v->lp_decay, v->lp_sustain, v->lp_release));
		}
		svf_coefficients(s->rate, cutoff, v->lp_k, &v->lp_a1, &v->lp_a2, &v->lp_a3);
	}
}

/* A loop read at a fractional frame (0 <= pos < frames), cubic (Hermite). */
static float read_loop(const int16_t *pcm, int32_t frames, double pos) {
	int32_t i = (int32_t)pos;
	if (i >= frames) {
		i = frames - 1;
	}
	float t = (float)(pos - (double)i);
	float a = (float)pcm[i > 0 ? i - 1 : frames - 1];
	float b = (float)pcm[i];
	float c = (float)pcm[i + 1 < frames ? i + 1 : i + 1 - frames];
	float d = (float)pcm[i + 2 < frames ? i + 2 : i + 2 - frames];
	float c1 = 0.5f * (c - a);
	float c2 = a - 2.5f * b + 2.0f * c - 0.5f * d;
	float c3 = 0.5f * (d - a) + 1.5f * (b - c);
	return (((c3 * t + c2) * t + c1) * t + b) * PCM_SCALE;
}

/* One sample into out[0] (mono) or out[0..1] (a stereo supersaw or a loop). */
static void oscillator(Voice *v, float *out) {
	float inc = v->dt;
	if (v->fm_index != 0.0f) {
		inc += v->fm_dev * sin_turn(v->fm_phase - 0.5f);
		v->fm_phase += v->fm_dt;
		v->fm_phase -= f_floor(v->fm_phase);
	}
	if (v->wave == SYN_SRC_SUPERSAW) {
		float l = 0.0f, r = 0.0f;
		for (int i = 0; i < v->lanes; i++) {
			float step = inc * v->lane_ratio[i];
			float p = v->lane_phase[i] + step;
			p -= f_floor(p);
			v->lane_phase[i] = p;
			float saw = 2.0f * p - 1.0f - poly_blep(p, step);
			l += saw * v->lane_l[i];
			r += saw * v->lane_r[i];
		}
		out[0] = l; /* mono: every lane is centred, so l == r */
		out[1] = r;
		return;
	}
	if (v->pcm) {
		double frames = (double)v->pcm_frames;
		double pos = v->pcm_pos + (double)(inc * v->pcm_step);
		if (!(pos >= 0.0 && pos < frames)) {
			/* In one step: an extreme bend skips many loops a sample, and deep
			 * FM runs backwards. */
			double loops = pos / frames;
			if (!(loops > -1e15 && loops < 1e15)) {
				loops = 0.0;
				pos = 0.0;
			}
			int64_t whole = (int64_t)loops;
			pos -= (double)(whole - (loops < (double)whole)) * frames;
			if (!(pos >= 0.0 && pos < frames)) { /* rounding */
				pos = 0.0;
			}
		}
		v->pcm_pos = pos;
		double other = pos + 0.5 * frames;
		out[0] = read_loop(v->pcm, v->pcm_frames, pos);
		out[1] = read_loop(v->pcm, v->pcm_frames, other >= frames ? other - frames : other);
		return;
	}
	v->phase += inc;
	v->phase -= f_floor(v->phase);
	float p = v->phase;
	switch (v->wave) {
		case SYN_SRC_SINE:
			out[0] = -sin_turn(p - 0.5f);
			return;
		case SYN_SRC_SAWTOOTH:
			out[0] = 2.0f * p - 1.0f - poly_blep(p, inc);
			return;
		case SYN_SRC_SQUARE: {
			float half = p + 0.5f;
			half -= f_floor(half);
			out[0] = (p < 0.5f ? 1.0f : -1.0f) + poly_blep(p, inc) - poly_blep(half, inc);
			return;
		}
		case SYN_SRC_PULSE: {
			float w = v->pw;
			if (v->pw_dt > 0.0f && v->pw_sweep != 0.0f) {
				w += 0.5f * v->pw_sweep * sin_turn(v->pw_phase - 0.5f);
				v->pw_phase += v->pw_dt;
				v->pw_phase -= f_floor(v->pw_phase);
			}
			w = f_clamp(w, MIN_PULSE_WIDTH, 1.0f - MIN_PULSE_WIDTH);
			float edge = p - w + 1.0f;
			edge -= f_floor(edge);
			/* Minus the DC of the duty cycle, so narrow pulses stay centred. */
			out[0] = (p < w ? 1.0f : -1.0f) + poly_blep(p, inc) - poly_blep(edge, inc) - (2.0f * w - 1.0f);
			return;
		}
		case SYN_SRC_TRIANGLE:
			out[0] = 1.0f - 4.0f * (p < 0.5f ? p : 1.0f - p);
			return;
		case SYN_SRC_PINK: {
			float w = noise(v);
			v->pink0 = 0.99765f * v->pink0 + w * 0.0990460f;
			v->pink1 = 0.96300f * v->pink1 + w * 0.2965164f;
			v->pink2 = 0.57000f * v->pink2 + w * 1.0526913f;
			out[0] = (v->pink0 + v->pink1 + v->pink2 + w * 0.1848f) * 0.2f;
			return;
		}
		case SYN_SRC_BROWN:
			v->brown = (v->brown + 0.02f * noise(v)) / 1.02f;
			out[0] = v->brown * 3.5f;
			return;
		default:
			out[0] = noise(v);
			return;
	}
}

/* Filters and shapers for one channel of a voice. */
static float process(Voice *v, float x, int ch) {
	if (v->cutoff > 0.0f) {
		float v3 = x - v->lp_ic2[ch];
		float v1 = v->lp_a1 * v->lp_ic1[ch] + v->lp_a2 * v3;
		float v2 = v->lp_ic2[ch] + v->lp_a2 * v->lp_ic1[ch] + v->lp_a3 * v3;
		v->lp_ic1[ch] = 2.0f * v1 - v->lp_ic1[ch] + ANTI_DENORMAL;
		v->lp_ic2[ch] = 2.0f * v2 - v->lp_ic2[ch];
		x = v2;
	}
	if (v->hcutoff > 0.0f) {
		float v3 = x - v->hp_ic2[ch];
		float v1 = v->hp_a1 * v->hp_ic1[ch] + v->hp_a2 * v3;
		float v2 = v->hp_ic2[ch] + v->hp_a2 * v->hp_ic1[ch] + v->hp_a3 * v3;
		v->hp_ic1[ch] = 2.0f * v1 - v->hp_ic1[ch] + ANTI_DENORMAL;
		v->hp_ic2[ch] = 2.0f * v2 - v->hp_ic2[ch];
		x = x - v->hp_k * v1 - v2;
	}
	if (v->shape_k > 0.0f) {
		x = (1.0f + v->shape_k) * x / (1.0f + v->shape_k * f_abs(x));
	}
	if (v->crush_steps > 0.0f) {
		x = f_floor(x * v->crush_steps + 0.5f) / v->crush_steps;
	}
	return x;
}

/* Tremolo gain for the current phase: 1 - depth * (1 - shape(phase)). */
static float tremolo(Voice *v) {
	float p = v->trem_phase;
	float k = v->trem_skew;
	float w;
	switch (v->trem_shape) {
		case 1:
			w = 0.5f + 0.5f * sin_turn(p - 0.5f);
			break;
		case 2:
			w = p;
			break;
		case 3:
			w = 1.0f - p;
			break;
		case 4:
			w = p < k ? 1.0f : 0.0f;
			break;
		default: /* triangle with its peak at `skew` (1 = a rising ramp) */
			w = p < k ? p / k : (k < 1.0f ? (1.0f - p) / (1.0f - k) : 1.0f);
			break;
	}
	v->trem_phase += v->trem_dt;
	v->trem_phase -= f_floor(v->trem_phase);
	float g = 1.0f - v->trem_depth * (1.0f - w);
	return g > 0.0f ? g : 0.0f;
}

/* Mixes up to CHUNK frames of one voice into the dry and send buses. */
static void render_voice(Synth *s, Voice *v, float *dry, float *delay_bus, float *room_bus, int frames) {
	int32_t total = v->hold + v->release;
	const float *duck = s->ducked[v->orbit] ? s->duck_gain[v->orbit] : 0;
	for (int i = 0; i < frames; i++) {
		if (v->age >= total) {
			v->active = 0;
			return;
		}
		if (v->age % CTRL == 0) {
			voice_control(s, v);
		}
		float raw[2] = { 0.0f, 0.0f };
		oscillator(v, raw);
		if (v->noise_mix > 0.0f) {
			float n = noise(v) * v->noise_mix;
			raw[0] = raw[0] * (1.0f - v->noise_mix) + n;
			raw[1] = raw[1] * (1.0f - v->noise_mix) + n;
		}
		float xl = process(v, raw[0], 0);
		float xr = v->stereo ? process(v, raw[1], 1) : xl;
		float env;
		if (v->exp_env) {
			float age = (float)v->age;
			env = v->exp_level * (age < v->attack ? age / v->attack : 1.0f);
			v->exp_level *= v->exp_coef;
			if (v->age >= v->hold) {
				env *= 1.0f - (float)(v->age - v->hold) / (float)v->release;
			}
		} else {
			env = envelope(v->age, v->hold, v->attack, v->decay, v->sustain, (float)v->release);
		}
		float amp = env * v->gain;
		if (v->trem_dt > 0.0f) {
			amp *= tremolo(v);
		}
		if (duck) {
			amp *= duck[i];
		}
		if (v->fade_len > 0) {
			amp *= (float)v->fade / (float)v->fade_len;
			if (--v->fade <= 0) {
				v->active = 0;
				return;
			}
		}
		xl *= amp;
		xr *= amp;
		if (!(xl > -MAX_SAMPLE && xl < MAX_SAMPLE && xr > -MAX_SAMPLE && xr < MAX_SAMPLE)) { /* also NaN */
			v->active = 0;
			return;
		}
		float l = xl * v->pan_l;
		float r = xr * v->pan_r;
		dry[2 * i] += l;
		dry[2 * i + 1] += r;
		if (v->delay_send > 0.0f) {
			delay_bus[2 * i] += l * v->delay_send;
			delay_bus[2 * i + 1] += r * v->delay_send;
		}
		if (v->room_send > 0.0f) {
			room_bus[2 * i] += l * v->room_send;
			room_bus[2 * i + 1] += r * v->room_send;
		}
		v->age++;
	}
}

/* ---- effects ---- */

static float comb_tick(Comb *c, float in, float feedback) {
	float out = c->buf[c->pos];
	c->store = out * (1.0f - REVERB_DAMP) + c->store * REVERB_DAMP + ANTI_DENORMAL;
	c->buf[c->pos] = in + c->store * feedback;
	if (++c->pos >= c->len) {
		c->pos = 0;
	}
	return out;
}

static float allpass_tick(Allpass *a, float in) {
	float delayed = a->buf[a->pos];
	a->buf[a->pos] = in + delayed * ALLPASS_FEEDBACK;
	if (++a->pos >= a->len) {
		a->pos = 0;
	}
	return delayed - in;
}

/* Per-frame duck gains of each orbit that is recovering this chunk. */
static void duck_chunk(Synth *s, int frames) {
	for (int o = 0; o < ORBITS; o++) {
		s->ducked[o] = s->duck_level[o] < 1.0f;
		if (!s->ducked[o]) {
			continue;
		}
		float level = s->duck_level[o];
		for (int i = 0; i < frames; i++) {
			s->duck_gain[o][i] = level;
			level += s->duck_step[o];
			if (level > 1.0f) {
				level = 1.0f;
			}
		}
		s->duck_level[o] = level;
	}
}

/* Glue compressor on the mix, the volume, then a peak limiter. */
static void master(Synth *s, float *l, float *r) {
	float peak = f_abs(*l) > f_abs(*r) ? f_abs(*l) : f_abs(*r);
	s->comp_env += (peak - s->comp_env) * (peak > s->comp_env ? s->comp_attack : s->comp_release);
	float gain = s->master_gain;
	if (s->comp_env > COMP_THRESHOLD) {
		gain *= exp2_approx((1.0f / COMP_RATIO - 1.0f) * log2_approx(s->comp_env / COMP_THRESHOLD));
	}
	float out_l = *l * gain;
	float out_r = *r * gain;
	float out_peak = f_abs(out_l) > f_abs(out_r) ? f_abs(out_l) : f_abs(out_r);
	if (!(out_peak < MAX_SAMPLE)) { /* NaN or a runaway bus: drop the frame */
		*l = 0.0f;
		*r = 0.0f;
		return;
	}
	if (out_peak > s->limit_env) {
		s->limit_env = out_peak;
	} else {
		s->limit_env += (out_peak - s->limit_env) * s->limit_release;
	}
	float limit = s->limit_env > LIMIT_CEILING ? LIMIT_CEILING / s->limit_env : 1.0f;
	*l = f_clamp(out_l * limit, -1.0f, 1.0f);
	*r = f_clamp(out_r * limit, -1.0f, 1.0f);
}

static void render_chunk(Synth *s, float *out, int frames) {
	float dry[2 * CHUNK], delay_bus[2 * CHUNK], room_bus[2 * CHUNK];
	for (int i = 0; i < 2 * frames; i++) {
		dry[i] = 0.0f;
		delay_bus[i] = 0.0f;
		room_bus[i] = 0.0f;
	}
	duck_chunk(s, frames);
	for (int i = 0; i < MAX_VOICES; i++) {
		if (s->voices[i].active) {
			render_voice(s, &s->voices[i], dry, delay_bus, room_bus, frames);
		}
	}
	for (int i = 0; i < frames; i++) {
		int read = (s->delay_pos - s->delay_len) & (DELAY_FRAMES - 1);
		float dl = s->delay_l[read];
		float dr = s->delay_r[read];
		s->delay_l[s->delay_pos] = delay_bus[2 * i] + dl * s->delay_feedback + ANTI_DENORMAL;
		s->delay_r[s->delay_pos] = delay_bus[2 * i + 1] + dr * s->delay_feedback + ANTI_DENORMAL;
		s->delay_pos = (s->delay_pos + 1) & (DELAY_FRAMES - 1);

		float in = (room_bus[2 * i] + room_bus[2 * i + 1]) * REVERB_INPUT_GAIN;
		float wet[2] = { 0.0f, 0.0f };
		for (int ch = 0; ch < 2; ch++) {
			for (int c = 0; c < COMBS; c++) {
				wet[ch] += comb_tick(&s->combs[ch][c], in, s->comb_feedback);
			}
			for (int a = 0; a < ALLPASSES; a++) {
				wet[ch] = allpass_tick(&s->allpasses[ch][a], wet[ch]);
			}
		}
		float l = dry[2 * i] + dl + wet[0];
		float r = dry[2 * i + 1] + dr + wet[1];
		master(s, &l, &r);
		out[2 * i] = l;
		out[2 * i + 1] = r;
	}
}

/* ---- public ---- */

uint32_t syn_sizeof(void) {
	return (uint32_t)sizeof(Synth);
}

/* 1 - e^(-1 / (seconds * rate)): a one-pole follower's per-sample step. */
static float follower(const Synth *s, float seconds) {
	return 1.0f - decay_coef(s, seconds, 1);
}

void syn_reset(Synth *s) {
	float rate = s->rate;
	float master_gain = s->master_gain;
	zero(s, (uint32_t)offsetof(Synth, zone_count));
	s->rate = rate;
	s->master_gain = master_gain;
	s->rng = NOISE_SEED;
	s->delay_len = (int)(DEFAULT_DELAY_SECONDS * rate);
	s->delay_feedback = DEFAULT_DELAY_FEEDBACK;
	s->comb_feedback = reverb_feedback(DEFAULT_ROOM_SECONDS);
	for (int o = 0; o < ORBITS; o++) {
		s->duck_level[o] = 1.0f;
	}
	s->comp_attack = follower(s, COMP_ATTACK_SECONDS);
	s->comp_release = follower(s, COMP_RELEASE_SECONDS);
	s->limit_release = follower(s, LIMIT_RELEASE_SECONDS);
	float scale = rate / REVERB_REF_RATE;
	for (int ch = 0; ch < 2; ch++) {
		for (int c = 0; c < COMBS; c++) {
			int len = (int)((float)(COMB_TUNING[c] + ch * REVERB_STEREO_SPREAD) * scale);
			s->combs[ch][c].len = len < COMB_FRAMES ? len : COMB_FRAMES;
		}
		for (int a = 0; a < ALLPASSES; a++) {
			int len = (int)((float)(ALLPASS_TUNING[a] + ch * REVERB_STEREO_SPREAD) * scale);
			s->allpasses[ch][a].len = len < ALLPASS_FRAMES ? len : ALLPASS_FRAMES;
		}
	}
}

void syn_init(Synth *s, float sample_rate) {
	s->rate = sample_rate > 8000.0f ? sample_rate : 8000.0f;
	s->master_gain = 1.0f;
	s->zone_count = 0;
	syn_reset(s);
}

int syn_load_samples(Synth *s, const void *file, int bytes) {
	const uint32_t *head = (const uint32_t *)file;
	/* Voices may be reading the samples being replaced. */
	for (int i = 0; i < MAX_VOICES; i++) {
		if (s->voices[i].pcm) {
			s->voices[i].active = 0;
		}
	}
	s->zone_count = 0;
	if (bytes < 8 || head[0] != SAMPLE_MAGIC || head[1] > MAX_ZONES) {
		return 0;
	}
	int count = (int)head[1];
	int64_t at = 8 + 16 * (int64_t)count;
	if (at > bytes) {
		return 0;
	}
	for (int i = 0; i < count; i++) {
		const uint32_t *h = head + 2 + 4 * i;
		const float *hf = (const float *)(const void *)h;
		Zone z = { (int)h[0], (const int16_t *)(const void *)((const char *)file + at), (int32_t)h[1], hf[2], hf[3] };
		at += 2 * (int64_t)h[1];
		if (h[0] >= SYN_BANKS || h[1] < 4 || at > bytes || !(z.rate >= 1000.0f && z.rate <= 192000.0f)
				|| !(z.freq >= 10.0f && z.freq <= 20000.0f)) {
			return 0;
		}
		s->zones[i] = z;
	}
	s->zone_count = count;
	return count;
}

void syn_set_master_gain(Synth *s, float gain) {
	s->master_gain = gain;
}

/* Allowed range per event field; anything outside is clamped and a value
 * that is not a number becomes `fallback`. Event values come from song code,
 * so this is where they stop being trusted. */
typedef struct {
	double lo, hi, fallback;
} FieldRange;

static const FieldRange FIELD_RANGES[SYN_EVENT_FIELDS] = {
	[SYN_START] = { 0.0, 1e12, 0.0 }, /* checked against the clock below */
	[SYN_DURATION] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_SOURCE] = { 0.0, 63.0, 63.0 }, /* 63 = no such source: silent */
	[SYN_FREQ] = { 0.0, 20000.0, 0.0 },
	[SYN_GAIN] = { 0.0, 4.0, 0.0 },
	[SYN_ATTACK] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_DECAY] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_SUSTAIN] = { 0.0, 1.0, 0.0 },
	[SYN_RELEASE] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_CUTOFF] = { 0.0, 30000.0, 0.0 },
	[SYN_RESONANCE] = { 0.05, 50.0, 1.0 },
	[SYN_HCUTOFF] = { 0.0, 30000.0, 0.0 },
	[SYN_HRESONANCE] = { 0.05, 50.0, 1.0 },
	[SYN_LPENV] = { -8.0, 8.0, 0.0 },
	[SYN_LPATTACK] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_LPDECAY] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_LPSUSTAIN] = { 0.0, 1.0, 0.0 },
	[SYN_LPRELEASE] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_PAN] = { 0.0, 1.0, 0.5 },
	[SYN_DELAY] = { 0.0, 1.0, 0.0 },
	[SYN_DELAYTIME] = { -1.0, DELAY_MAX_SECONDS, -1.0 },
	[SYN_DELAYFEEDBACK] = { -1.0, MAX_DELAY_FEEDBACK, -1.0 },
	[SYN_ROOM] = { 0.0, 1.0, 0.0 },
	[SYN_ROOMSIZE] = { -1.0, REVERB_MAX_SECONDS, -1.0 },
	[SYN_FMI] = { -64.0, 64.0, 0.0 },
	[SYN_FMH] = { 0.0, 32.0, 1.0 },
	[SYN_VIB] = { 0.0, 64.0, 0.0 },
	[SYN_VIBMOD] = { -24.0, 24.0, 0.0 },
	[SYN_SHAPE] = { 0.0, 0.99, 0.0 },
	[SYN_CRUSH] = { 0.0, 16.0, 0.0 },
	[SYN_NOISE] = { 0.0, 1.0, 0.0 },
	[SYN_UNISON] = { 0.0, MAX_LANES, 0.0 },
	[SYN_DETUNE] = { 0.0, 12.0, 0.0 },
	[SYN_SPREAD] = { 0.0, 1.0, 0.0 },
	[SYN_PW] = { 0.0, 1.0, 0.0 }, /* 0 = the default 0.5 */
	[SYN_PWRATE] = { 0.0, 100.0, 0.0 },
	[SYN_PWSWEEP] = { -2.0, 2.0, 0.0 },
	[SYN_PENV] = { -96.0, 96.0, 0.0 },
	[SYN_PATTACK] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_PDECAY] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_PSUSTAIN] = { 0.0, 1.0, 0.0 },
	[SYN_PRELEASE] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_PANCHOR] = { -2.0, 2.0, 0.0 },
	[SYN_PCURVE] = { 0.0, 1.0, 0.0 },
	[SYN_FMENV] = { 0.0, 2.0, 0.0 },
	[SYN_FMATTACK] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_FMDECAY] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_FMSUSTAIN] = { 0.0, 1.0, 0.0 },
	[SYN_FMRELEASE] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_ORBIT] = { 0.0, ORBITS - 1, 0.0 },
	[SYN_DUCKORBIT] = { 0.0, (1 << ORBITS) - 1, 0.0 },
	[SYN_DUCKATTACK] = { 0.0, MAX_NOTE_SECONDS, 0.0 },
	[SYN_DUCKDEPTH] = { 0.0, 1.0, 0.0 },
	[SYN_TREMRATE] = { 0.0, 200.0, 0.0 },
	[SYN_TREMDEPTH] = { 0.0, 2.0, 0.0 },
	[SYN_TREMSHAPE] = { 0.0, 4.0, 0.0 },
	[SYN_TREMSKEW] = { 0.0, 1.0, 0.0 },
	[SYN_TREMPHASE] = { 0.0, 1.0, 0.0 },
	[SYN_RESERVED] = { 0.0, 0.0, 0.0 },
};

void syn_schedule(Synth *s, const double *records, int count) {
	double now = (double)s->now / (double)s->rate;
	for (int n = 0; n < count; n++) {
		const double *r = records + (long)n * SYN_EVENT_FIELDS;
		double start = r[SYN_START];
		/* NaN fails every comparison, so it is dropped here too. */
		if (!(start >= 0.0 && start <= now + MAX_SCHEDULE_AHEAD_SECONDS)) {
			continue;
		}
		float f[SYN_EVENT_FIELDS];
		for (int i = 0; i < SYN_EVENT_FIELDS; i++) {
			const FieldRange *range = &FIELD_RANGES[i];
			double value = r[i];
			if (!(value == value)) {
				value = range->fallback;
			} else if (value < range->lo) {
				value = range->lo;
			} else if (value > range->hi) {
				value = range->hi;
			}
			f[i] = (float)value;
		}
		queue_event(s, (int64_t)(start * (double)s->rate), f);
	}
}

void syn_render(Synth *s, float *out, int frames) {
	while (frames > 0) {
		int64_t next = s->now + CHUNK;
		for (int i = 0; i < s->event_count; i++) {
			Event *e = &s->events[i];
			if (e->start <= s->now) {
				float f[SYN_EVENT_FIELDS];
				copy_fields(f, e->f);
				*e = s->events[--s->event_count];
				i--;
				start_event(s, f);
			} else if (e->start < next) {
				next = e->start;
			}
		}
		int span = (int)(next - s->now);
		if (span > frames) {
			span = frames;
		}
		render_chunk(s, out, span);
		out += 2 * span;
		s->now += span;
		frames -= span;
	}
}

double syn_time(const Synth *s) {
	return (double)s->now / (double)s->rate;
}

int syn_active_voices(const Synth *s) {
	int count = 0;
	for (int i = 0; i < MAX_VOICES; i++) {
		count += s->voices[i].active;
	}
	return count;
}

int syn_pending_events(const Synth *s) {
	return s->event_count;
}
