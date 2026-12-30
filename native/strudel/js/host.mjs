// Music host glue, bundled with Strudel's pattern engine into
// presentation/audio/music/strudel_bundle.mjs (npm run build). The bundle
// runs in JsRuntime on desktop and in the browser on web. It evaluates song
// code the way strudel.cc does (Strudel's own repl and transpiler) and turns
// the events of a time window into flat records for the synth
// (native/strudel/src/synth.h: the F and SRC tables below mirror its enums).
//
// Globals for the host (one runtime per song: the game boots a fresh one
// for every load, so a song can only ever damage itself):
//   music_load(code)  -> { cps, warnings, names } ; throws on a bad song.
//                        `names`: the game state names the song reads
//   music_query(begin_cycle, end_cycle, begin_seconds, cps, state)
//                     -> flat array, FIELDS numbers per event; the game owns
//                        the tempo (it clamps the song's cps). `state` is
//                        the game state when it has changed since the last
//                        query ({ name: number }, all of it), else null. A
//                        query that starts before the previous one ended
//                        means the game took back what it had queued from
//                        there (see "Game state" below)
//
// Game state in songs (docs/music_hooks.md): the game publishes named
// numbers (signals, cues as 0/1, events as counters) and a song reads them
// as patterns with game(), cue(), on(), since() and from().
//   music_fields()    -> FIELDS
import './shim.mjs';
import * as core from '@strudel/core';
import * as mini from '@strudel/mini';
import * as tonal from '@strudel/tonal';
import { transpiler } from '@strudel/transpiler';

const F = {
  START: 0, DURATION: 1, SOURCE: 2, FREQ: 3, GAIN: 4, ATTACK: 5, DECAY: 6, SUSTAIN: 7, RELEASE: 8,
  CUTOFF: 9, RESONANCE: 10, HCUTOFF: 11, HRESONANCE: 12, LPENV: 13, LPATTACK: 14, LPDECAY: 15,
  LPSUSTAIN: 16, LPRELEASE: 17, PAN: 18, DELAY: 19, DELAYTIME: 20, DELAYFEEDBACK: 21, ROOM: 22,
  ROOMSIZE: 23, FMI: 24, FMH: 25, VIB: 26, VIBMOD: 27, SHAPE: 28, CRUSH: 29, NOISE: 30,
  UNISON: 31, DETUNE: 32, SPREAD: 33, PW: 34, PWRATE: 35, PWSWEEP: 36,
  PENV: 37, PATTACK: 38, PDECAY: 39, PSUSTAIN: 40, PRELEASE: 41, PANCHOR: 42, PCURVE: 43,
  FMENV: 44, FMATTACK: 45, FMDECAY: 46, FMSUSTAIN: 47, FMRELEASE: 48,
  ORBIT: 49, DUCKORBIT: 50, DUCKATTACK: 51, DUCKDEPTH: 52,
  TREMRATE: 53, TREMDEPTH: 54, TREMSHAPE: 55, TREMSKEW: 56, TREMPHASE: 57,
};
const FIELDS = 59;

const SRC = {
  sine: 0, sin: 0, sawtooth: 1, saw: 1, square: 2, sqr: 2, triangle: 3, tri: 3,
  white: 4, noise: 4, pink: 5, brown: 6, supersaw: 7, pulse: 8,
  bd: 16, sd: 17, sn: 17, hh: 18, ch: 18, oh: 19, cp: 20, rim: 21, rs: 21,
  lt: 22, mt: 23, ht: 24, cr: 25, cy: 25, rd: 26, sbd: 27,
  choir_ah: 32, choir_oh: 33, // recorded (tools/generate_choir_samples.gd)
};
const FIRST_DRUM = SRC.bd;
const LAST_DRUM = SRC.sbd;

// Strudel's own defaults (superdough), so pasted songs sit at a similar level.
const DEFAULT_CPS = 0.5;
const DEFAULT_SOURCE = 'triangle';
const DEFAULT_NOTE = 36;
const DEFAULT_GAIN = 0.8;
const OSCILLATOR_LEVEL = 0.3;
const AMP_ENVELOPE = [0.001, 0.05, 0.6, 0.01];
const FILTER_ENVELOPE = [0.005, 0.14, 0, 0.1];
const ENVELOPE_MIN = 0.001;
const RELEASE_MIN = 0.01;
const DEFAULT_RESONANCE_DB = 1;
const DEFAULT_PAN = 0.5;
const DEFAULT_VIBMOD = 0.5;
const DEFAULT_ROOM_SIZE = 2; // seconds to fall 60 dB
const DEFAULT_DELAY_CYCLES = 3 / 16;
const MAX_DELAY_SECONDS = 1;
const DEFAULT_DELAY_FEEDBACK = 0.5;
const MAX_DELAY_FEEDBACK = 0.98;
const SUPERSAW = { unison: 5, detune: 0.18, spread: 0.6 };
const DEFAULT_PULSE_WIDTH = 0.5;
const DEFAULT_PW_RATE = 1;
const DEFAULT_PW_SWEEP = 0.3;
const PITCH_ENVELOPE_ALONE = [0.2, 0.001, 1, 0.001]; // penv with no pitch ADSR field
const PITCH_DEFAULT_AMOUNT = 1; // semitones, when only an ADSR field is given
const ENVELOPE_FIELD_DEFAULTS = { attack: 0.001, decay: 0.001, release: 0.01, sustainAfterDecay: 0.001 };
const SBD = { note: 29, decay: 0.5, penv: 36, pdecay: 0.5 }; // F1
const DEFAULT_ORBIT = 1;
const ORBITS = 16;
const DEFAULT_DUCK_ATTACK = 0.1;
const DEFAULT_DUCK_DEPTH = 1;
const TREMOLO_SHAPES = { triangle: 0, tri: 0, sine: 1, sin: 1, ramp: 2, saw: 3, sawtooth: 3, square: 4, sqr: 4 };
const TREMOLO_SHAPE_COUNT = 5;
const TREMOLO_SKEW_NO_SHAPE = 1; // a rising ramp
const TREMOLO_SKEW_WITH_SHAPE = 0.5;
const KEEP = -1; // "leave the global effect setting alone"
const MAX_WARNINGS = 16;

let pattern = core.silence;
const warnings = new Set();
const warn = (text) => { if (warnings.size < MAX_WARNINGS) warnings.add(text); };

const number = (value, fallback) => (typeof value === 'number' && Number.isFinite(value) ? value : fallback);

// Envelope defaults the way Strudel fills them in: all unset -> the preset;
// otherwise a missing sustain is full unless a decay was given.
function envelope(a, d, s, r, preset) {
  [a, d, s, r] = [a, d, s, r].map((x) => (x == null ? null : number(x, 0)));
  if (a == null && d == null && s == null && r == null) return preset;
  const sustain = s != null ? s : (a != null && d == null) || (a == null && d == null) ? 1 : ENVELOPE_MIN;
  return [Math.max(a ?? 0, ENVELOPE_MIN), Math.max(d ?? 0, ENVELOPE_MIN), Math.min(sustain, 1), Math.max(r ?? 0, RELEASE_MIN)];
}

// Hz, or 0 (which the synth skips) when the note makes no sense.
function frequency(value, defaultNote = DEFAULT_NOTE) {
  if (typeof value.freq === 'number') return number(value.freq, 0);
  let note = value.note ?? value.n ?? defaultNote;
  if (typeof note === 'string') note = core.noteToMidi(note); // throws on a name it cannot read
  return typeof note === 'number' ? number(core.midiToFreq(note), 0) : 0;
}

const decibels = (db) => Math.pow(10, db / 20);
const first = (x) => (Array.isArray(x) ? x[0] : x);

// A secondary ADSR (pitch, FM depth) the way superdough fills it in once any
// of its fields is named: omitted attack/decay 1 ms, release 10 ms, sustain
// 0.001 after a decay, else full.
function fieldEnvelope(a, d, s, r) {
  const D = ENVELOPE_FIELD_DEFAULTS;
  const sustain = s != null ? number(s, 1) : d != null ? D.sustainAfterDecay : 1;
  return [Math.max(number(a, D.attack), ENVELOPE_MIN), Math.max(number(d, D.decay), ENVELOPE_MIN),
    Math.min(Math.max(sustain, 0), 1), Math.max(number(r, D.release), RELEASE_MIN)];
}

// Orbit numbers as a bitmask (duckorbit("2:3") arrives as an array).
function orbitMask(value) {
  let mask = 0;
  for (const o of Array.isArray(value) ? value : [value]) {
    const n = Math.trunc(number(Number(o), -1));
    if (n >= 0) mask |= 1 << (n % ORBITS);
  }
  return mask;
}

function tremoloShape(value) {
  if (value == null) return 0;
  if (typeof value === 'string') return TREMOLO_SHAPES[value.toLowerCase()] ?? 0;
  const n = Math.trunc(number(value, 0)) % TREMOLO_SHAPE_COUNT;
  return n < 0 ? n + TREMOLO_SHAPE_COUNT : n;
}

// Controls beyond the basic voice, with superdough's defaults (see the
// matching fields in synth.h).
function extras(out, base, value, source, cps) {
  if (source === SRC.supersaw) {
    out[base + F.UNISON] = number(value.unison, SUPERSAW.unison);
    out[base + F.DETUNE] = Math.max(number(value.detune, SUPERSAW.detune), 0);
    out[base + F.SPREAD] = number(value.spread, SUPERSAW.spread);
  }
  if (source === SRC.pulse) {
    out[base + F.PW] = number(value.pw, DEFAULT_PULSE_WIDTH);
    const rate = value.pwrate, sweep = value.pwsweep;
    if (rate != null || sweep != null) {
      out[base + F.PWRATE] = number(rate, DEFAULT_PW_RATE);
      out[base + F.PWSWEEP] = number(sweep, DEFAULT_PW_SWEEP);
    }
  }
  const pitchFields = [value.pattack, value.pdecay, value.psustain, value.prelease];
  if (source === SRC.sbd) {
    out[base + F.DECAY] = number(value.decay, SBD.decay);
    out[base + F.PENV] = number(value.penv, SBD.penv);
    out[base + F.PDECAY] = number(value.pdecay, SBD.pdecay);
  } else if (value.penv != null || pitchFields.some((x) => x != null)) {
    const env = pitchFields.every((x) => x == null) ? PITCH_ENVELOPE_ALONE : fieldEnvelope(...pitchFields);
    out[base + F.PENV] = number(value.penv, PITCH_DEFAULT_AMOUNT);
    out[base + F.PATTACK] = env[0];
    out[base + F.PDECAY] = env[1];
    out[base + F.PSUSTAIN] = env[2];
    out[base + F.PRELEASE] = env[3];
    out[base + F.PANCHOR] = number(value.panchor, env[2]);
    out[base + F.PCURVE] = number(value.pcurve, 0) === 1 ? 1 : 0;
  }
  const fmFields = [value.fmattack, value.fmdecay, value.fmsustain, value.fmrelease];
  if (fmFields.some((x) => x != null)) {
    const env = fieldEnvelope(...fmFields);
    out[base + F.FMENV] = /^lin/i.test(String(value.fmenv ?? 'exp')) ? 2 : 1;
    out[base + F.FMATTACK] = env[0];
    out[base + F.FMDECAY] = env[1];
    out[base + F.FMSUSTAIN] = env[2];
    out[base + F.FMRELEASE] = env[3];
  }
  out[base + F.ORBIT] = Math.abs(Math.trunc(number(Number(first(value.orbit)), DEFAULT_ORBIT))) % ORBITS;
  if (value.duckorbit != null) {
    out[base + F.DUCKORBIT] = orbitMask(value.duckorbit);
    out[base + F.DUCKATTACK] = number(first(value.duckattack), DEFAULT_DUCK_ATTACK);
    out[base + F.DUCKDEPTH] = number(first(value.duckdepth), DEFAULT_DUCK_DEPTH);
  }
  const rate = value.tremolosync != null ? number(value.tremolosync, 0) * cps : number(value.tremolo, 0);
  if (rate > 0) {
    out[base + F.TREMRATE] = rate;
    out[base + F.TREMDEPTH] = number(value.tremolodepth, 1);
    out[base + F.TREMSHAPE] = tremoloShape(value.tremoloshape);
    out[base + F.TREMSKEW] = number(value.tremoloskew,
      value.tremoloshape != null ? TREMOLO_SKEW_WITH_SHAPE : TREMOLO_SKEW_NO_SHAPE);
    out[base + F.TREMPHASE] = number(value.tremolophase, 0);
  }
}

function record(out, hap, start, duration, cps) {
  const value = hap.value;
  if (value == null || typeof value !== 'object') return;
  const name = String(value.s ?? DEFAULT_SOURCE).split(':')[0].toLowerCase();
  if (!Object.hasOwn(SRC, name)) {
    warn(`unknown sound "${name}"`);
    return;
  }
  const source = SRC[name];
  const drum = source >= FIRST_DRUM && source <= LAST_DRUM;
  const base = out.length;
  for (let i = 0; i < FIELDS; i++) out.push(0);
  const amp = envelope(value.attack, value.decay, value.sustain, value.release, AMP_ENVELOPE);
  const anyFilterEnv = [value.lpattack, value.lpdecay, value.lpsustain, value.lprelease].some((x) => x != null);
  const filter = envelope(value.lpattack, value.lpdecay, value.lpsustain, value.lprelease, FILTER_ENVELOPE);
  const hold = duration * number(value.clip ?? value.legato, 1);
  out[base + F.START] = start;
  out[base + F.DURATION] = hold;
  out[base + F.SOURCE] = source;
  out[base + F.FREQ] = source === SRC.sbd ? frequency(value, SBD.note) : drum ? 0 : frequency(value);
  out[base + F.GAIN] = number(value.gain, DEFAULT_GAIN) * number(value.velocity, 1) * number(value.postgain, 1)
    * (drum ? 1 : OSCILLATOR_LEVEL);
  out[base + F.ATTACK] = amp[0];
  out[base + F.DECAY] = amp[1];
  out[base + F.SUSTAIN] = amp[2];
  out[base + F.RELEASE] = amp[3];
  out[base + F.CUTOFF] = number(value.cutoff, 0);
  out[base + F.RESONANCE] = decibels(number(value.resonance, DEFAULT_RESONANCE_DB));
  out[base + F.HCUTOFF] = number(value.hcutoff, 0);
  out[base + F.HRESONANCE] = decibels(number(value.hresonance, DEFAULT_RESONANCE_DB));
  out[base + F.LPENV] = number(value.lpenv, anyFilterEnv ? 1 : 0);
  out[base + F.LPATTACK] = filter[0];
  out[base + F.LPDECAY] = filter[1];
  out[base + F.LPSUSTAIN] = filter[2];
  out[base + F.LPRELEASE] = filter[3];
  out[base + F.PAN] = number(value.pan, DEFAULT_PAN);
  // Delay and room are one shared line each (not per orbit): a sending
  // event sets them, with superdough's per-event defaults.
  const delay = number(value.delay, 0);
  out[base + F.DELAY] = delay;
  const delaySeconds = value.delaytime != null ? number(value.delaytime, 0)
    : number(value.delaysync, DEFAULT_DELAY_CYCLES) / cps;
  out[base + F.DELAYTIME] = delay > 0 ? Math.min(Math.max(delaySeconds, 0), MAX_DELAY_SECONDS) : KEEP;
  out[base + F.DELAYFEEDBACK] = delay > 0
    ? Math.min(Math.max(number(value.delayfeedback, DEFAULT_DELAY_FEEDBACK), 0), MAX_DELAY_FEEDBACK) : KEEP;
  const room = number(value.room, 0);
  out[base + F.ROOM] = room;
  out[base + F.ROOMSIZE] = room > 0 ? Math.max(number(value.roomsize ?? value.size, DEFAULT_ROOM_SIZE), 0) : KEEP;
  out[base + F.FMI] = number(value.fmi, 0);
  out[base + F.FMH] = number(value.fmh, 1);
  out[base + F.VIB] = number(value.vib, 0);
  out[base + F.VIBMOD] = number(value.vibmod, DEFAULT_VIBMOD);
  const distort = number(value.distort, 0);
  out[base + F.SHAPE] = number(value.shape, distort > 0 ? distort / (1 + distort) : 0);
  out[base + F.CRUSH] = number(value.crush, 0);
  out[base + F.NOISE] = number(value.noise, 0);
  extras(out, base, value, source, cps);
}

// --- Game state ---------------------------------------------------------------
// One timeline per name: the values it has had and the cycle each one took
// effect from (the start of the query it arrived with, i.e. the scheduling
// front). Keeping the history lets a song hold a value until the next bar
// line (cue) and place a one-shot on the grid (on) whichever slice of the
// bar is being queried.
//
// What is queued is revised only when the game takes it back: on an event
// or a cue change that the song reads, the engine drops the notes it had
// queued past a point just ahead of the audio and asks for that stretch
// again (music_load's `names` tells it what the song reads). A query that
// starts before the end of the previous one is that: the changes committed
// from its start on are forgotten and arrive again with it.
const HISTORY_CYCLES = 64; // also the coarsest grid of cue / on / since
const MAX_STATE_NAMES = 128;
// Changes kept per name: a slow song's 64 cycles can be an hour of a busy
// signal. Beyond it the oldest go, which only shortens how far back a
// coarse grid can look.
const MAX_HISTORY_ENTRIES = 1024;
const NEVER = 1e9; // since() of an event that has not happened
const GRID_EPSILON = 1e-9;
const timelines = new Map(); // name -> [{ at, value (null = unset), fire }], oldest first
let stateSeen = false;
const used = new Set(); // names the song's hooks read (collected while it evaluates)
let queriedUntil = -Infinity; // end of the last query

// The game took back what was queued from `cycle` on.
function rewindState(cycle) {
  for (const line of timelines.values()) {
    while (line.length > 1 && line[line.length - 1].at >= cycle) line.pop();
    // The oldest entry stays: it is where things stood.
    if (line[0].at >= cycle) line[0] = { at: -Infinity, value: line[0].value, fire: false };
  }
}

function commitState(values, cycle) {
  if (values == null || typeof values !== 'object') return;
  const oldest = cycle - HISTORY_CYCLES;
  for (const [name, line] of timelines) {
    // A name the game no longer publishes goes back to the song's fallback.
    if (!Object.hasOwn(values, name) && line[line.length - 1].value !== null) {
      line.push({ at: cycle, value: null, fire: false });
    }
    while (line.length > 1 && line[1].at <= oldest) line.shift();
  }
  for (const name of Object.keys(values)) {
    const value = number(values[name], null);
    if (value === null) continue;
    let line = timelines.get(name);
    if (!line) {
      if (timelines.size >= MAX_STATE_NAMES) continue;
      // What a song starts with is where things stand, not news; a name
      // that turns up later counts from 0.
      line = [{ at: -Infinity, value: stateSeen ? 0 : value, fire: false }];
      timelines.set(name, line);
    }
    const last = line[line.length - 1];
    if (last.value !== value) line.push({ at: cycle, value, fire: last.value !== null });
    if (line.length > MAX_HISTORY_ENTRIES) line.splice(0, line.length - MAX_HISTORY_ENTRIES);
  }
  stateSeen = true;
}

// The value in force at cycle `t` (undefined / null when there is none).
function valueAt(name, t) {
  const line = timelines.get(name);
  if (!line) return undefined;
  for (let i = line.length - 1; i > 0; i--) {
    if (line[i].at <= t) return line[i].value;
  }
  return line[0].value;
}

const gridFloor = (t, grid) => (grid > 0 ? Math.floor(t / grid + GRID_EPSILON) * grid : t);
const gridCeil = (t, grid) => (grid > 0 ? Math.ceil(t / grid - GRID_EPSILON) * grid : t);

// Cycles at which the changes of `name` (an event counter) land on the grid.
function fireStarts(name, grid) {
  const line = timelines.get(name);
  const out = [];
  if (!line) return out;
  for (const entry of line) {
    if (!entry.fire) continue;
    const start = gridCeil(entry.at, grid);
    if (out[out.length - 1] !== start) out.push(start);
  }
  return out;
}

// Song code is transpiled the way strudel.cc does it: a double-quoted string
// arrives as a mini-notation pattern, so game("health") and game('health')
// both have to work.
function nameOf(value) {
  let name = null;
  if (typeof value === 'string') name = value;
  else if (value instanceof core.Pattern) {
    const first = value.queryArc(0, 1)[0];
    if (first != null && first.value != null) name = String(first.value);
  }
  if (name === null) throw new Error('expected the name of a game signal');
  used.add(name);
  return name;
}

const gridOf = (grid, fallback) => Math.min(Math.max(number(grid, fallback), 0), HISTORY_CYCLES);

// game(name, fallback = 0): the signal's value, followed as it changes.
const game = (name, fallback = 0) => {
  const key = nameOf(name);
  return core.signal((t) => valueAt(key, Number(t)) ?? fallback);
};

// cue(name, grid = 1): 1 while the cue (or any signal) is on, else 0, read
// at the last grid line: it switches on the bar, not in the middle of one.
const cue = (name, grid = 1) => {
  const key = nameOf(name);
  const g = gridOf(grid, 1);
  return core.signal((t) => (valueAt(key, gridFloor(Number(t), g)) ? 1 : 0));
};

// on(name, pattern, grid = 1, cycles = 1): each time the event happens,
// the first `cycles` cycles of `pattern`, once, from the next grid line.
const on = (name, pattern, grid = 1, cycles = 1) => {
  const key = nameOf(name);
  const source = core.reify(pattern);
  const g = gridOf(grid, 1);
  const length = Math.min(Math.max(number(cycles, 1), 0), HISTORY_CYCLES);
  return new core.Pattern((state) => {
    const out = [];
    const from = Number(state.span.begin);
    const to = Number(state.span.end);
    for (const start of fireStarts(key, g)) {
      const begin = Math.max(start, from);
      const end = Math.min(start + length, to);
      if (begin >= end) continue;
      const span = new core.TimeSpan(core.Fraction(begin), core.Fraction(end));
      out.push(...source.late(start).query(state.setSpan(span)));
    }
    return out;
  });
};

// from(name, pattern, grid = 1): `pattern` started over on the grid line
// after each time the event happens, for as long as it takes until the
// next one (before the first, it plays as it is, from cycle 0):
// from("fight", song) begins a song's form again at every FIGHT!.
const from = (name, pattern, grid = 1) => {
  const key = nameOf(name);
  const source = core.reify(pattern);
  const g = gridOf(grid, 1);
  return new core.Pattern((state) => {
    const begin = Number(state.span.begin);
    const end = Number(state.span.end);
    const starts = fireStarts(key, g);
    // The start in force at `begin`, then each one inside the span.
    let offset = 0;
    let next = 0;
    while (next < starts.length && starts[next] <= begin) offset = starts[next++];
    const out = [];
    let at = begin;
    while (at < end) {
      const until = next < starts.length && starts[next] < end ? starts[next] : end;
      if (until > at) {
        const span = new core.TimeSpan(core.Fraction(at), core.Fraction(until));
        out.push(...source.late(offset).query(state.setSpan(span)));
      }
      if (until >= end) break;
      offset = starts[next++];
      at = until;
    }
    return out;
  });
};

// since(name, grid = 0): cycles since the event last happened (a very large
// number if it has not), counted from the grid line it landed on.
const since = (name, grid = 0) => {
  const key = nameOf(name);
  const g = gridOf(grid, 0);
  return core.signal((t) => {
    const now = Number(t);
    let last = -Infinity;
    for (const start of fireStarts(key, g)) {
      if (start <= now) last = start;
    }
    return last === -Infinity ? NEVER : now - last;
  });
};

// Strudel's REPL, used only to evaluate: it gives songs `$:` lines, all(),
// hush(), setcpm() and friends. Its scheduler is never started; the game
// schedules from music_query().
let evalError = null;
const strudel = core.repl({
  defaultOutput: () => {},
  getTime: () => 0,
  transpiler,
  onEvalError: (error) => { evalError = error; },
});
await core.evalScope(core, mini, tonal, {
  samples: () => {}, // synths only: sample packs are ignored
  game, cue, on, since, from,
});

globalThis.music_fields = () => FIELDS;

// Events of [beginCycle, endCycle) as synth records. An event that cannot
// be converted (e.g. a note name Strudel cannot read) is left out with a
// warning instead of taking the rest of the window with it.
function collect(source, beginCycle, endCycle, beginSeconds, cps) {
  const out = [];
  for (const hap of source.queryArc(beginCycle, endCycle)) {
    if (!hap.hasOnset()) continue;
    const begin = hap.whole.begin.valueOf();
    const duration = (hap.whole.end.valueOf() - begin) / cps;
    const length = out.length;
    try {
      record(out, hap, beginSeconds + (begin - beginCycle) / cps, duration, cps);
    } catch (error) {
      out.length = length;
      warn(String(error?.message ?? error));
    }
  }
  return out;
}

globalThis.music_load = async (code) => {
  evalError = null;
  used.clear();
  strudel.setCps(DEFAULT_CPS); // each song starts from Strudel's default tempo
  const evaluated = await strudel.evaluate(code, false);
  if (evalError) throw evalError;
  if (!evaluated || typeof evaluated.queryArc !== 'function') {
    throw new Error('the song did not evaluate to a pattern');
  }
  // Try the first cycle before accepting the song: a pattern that cannot be
  // queried throws here, and what it uses that the synth lacks is listed.
  warnings.clear();
  const first = collect(evaluated, 0, 1, 0, DEFAULT_CPS);
  if (first.length === 0 && warnings.size > 0) {
    throw new Error([...warnings][0]);
  }
  pattern = evaluated;
  return { cps: Number(strudel.scheduler.cps), warnings: [...warnings], names: [...used] };
};

globalThis.music_query = (beginCycle, endCycle, beginSeconds, cps, state) => {
  if (beginCycle < queriedUntil - GRID_EPSILON) rewindState(beginCycle);
  queriedUntil = endCycle;
  commitState(state, beginCycle);
  return collect(pattern, beginCycle, endCycle, beginSeconds, cps);
};
