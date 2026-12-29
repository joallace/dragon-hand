//! Rust port of the benchmark slice (tools/native_sim/slice_fighter.gd and
//! slice_world.gd), behind the C interface of ../src/core.h. GDScript floats
//! are f64 but Vector components are f32: every `as f32` mirrors a narrowing
//! there. Safe code except at the C boundary.

use std::ops::{Add, Mul, Neg, Sub};

const PI: f64 = std::f64::consts::PI;
const CMP_EPSILON: f64 = 0.00001;
const BUFFER_SIZE: usize = 12;
const NEVER: i32 = 1 << 20;
const KNOCKDOWN_HITS: i32 = 5;
const MAX_FIGHTERS: usize = 16;
const MAX_MOVES: usize = 16;

/// Field order = `Tuning` in core.h.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Tuning {
    max_health: f64, walk_speed: f64, dash_speed: f64, dash_startup_frames: f64, dash_frames: f64,
    dash_end_lag_frames: f64, dash_cooldown_frames: f64, jump_velocity: f64, gravity: f64,
    knockdown_fall_gravity: f64, body_radius: f64, body_height: f64, duck_height: f64, lying_height: f64,
    turn_speed_deg: f64, attack_track_turn_deg: f64, attack_track_lock_frames: f64, lunge_stop_reach: f64,
    ground_friction: f64, dodge_invuln_start: f64, duck_total_frames: f64, duck_invuln_frames: f64,
    sway_distance: f64, sway_move_frames: f64, sway_total_frames: f64, sway_invuln_frames: f64,
    backflip_distance: f64, backflip_move_frames: f64, backflip_total_frames: f64, backflip_invuln_frames: f64,
    dodge_cancel_recovery_frames: f64, knockdown_frames: f64, wakeup_frames: f64, wakeup_invuln_frames: f64,
    guard_half_angle_deg: f64, guard_pushback_ratio: f64, guard_chip_ratio: f64, chip_min_health: f64,
    knockback_taken_mult: f64, combo_scaling_start_hit: f64, combo_scaling_step: f64, combo_scaling_min: f64,
    juggle_knockback_mult: f64, juggle_pop_velocity: f64, hitstop_light: f64,
    angle_weight: f64, distance_weight: f64, far_range: f64, far_weight: f64, close_range: f64,
    close_bonus: f64, attacking_bonus: f64, engaged_bonus: f64, engaged_frames: f64,
    intent_stick_threshold: f64, intent_weight: f64, hysteresis_margin: f64, retarget_check_frames: f64,
    input_buffer_frames: f64, tick_rate: f64, arena_radius: f64,
}

/// Field order = `Move` in core.h.
#[repr(C)]
#[derive(Clone, Copy)]
pub struct Move {
    startup: f64, active: f64, recovery: f64, damage: f64, hitstun: f64, guard_stun: f64,
    kx: f64, ky: f64, kz: f64, knockdown: f64, hitstop: f64, ox: f64, oy: f64, oz: f64,
    radius: f64, length: f64, lunge_speed: f64, lunge_start: f64, lunge_frames: f64, track_frames: f64,
    cancel_start: f64, cancel_end: f64, cancel_requires_hit: f64,
}

#[derive(Clone, Copy, Default)]
struct V2 { x: f32, y: f32 }

impl V2 {
    fn length_squared(self) -> f32 { self.x * self.x + self.y * self.y }
    fn length(self) -> f32 { self.length_squared().sqrt() }
    fn div(self, s: f32) -> V2 { V2 { x: self.x / s, y: self.y / s } }
    fn mul(self, s: f32) -> V2 { V2 { x: self.x * s, y: self.y * s } }
    fn normalized(self) -> V2 {
        let l = self.length_squared();
        if l == 0.0 { V2::default() } else { self.div(l.sqrt()) }
    }
}

#[derive(Clone, Copy, Default)]
struct V3 { x: f32, y: f32, z: f32 }

const UP: V3 = V3 { x: 0.0, y: 1.0, z: 0.0 };
const ZERO: V3 = V3 { x: 0.0, y: 0.0, z: 0.0 };

impl Add for V3 { type Output = V3; fn add(self, o: V3) -> V3 { V3 { x: self.x + o.x, y: self.y + o.y, z: self.z + o.z } } }
impl Sub for V3 { type Output = V3; fn sub(self, o: V3) -> V3 { V3 { x: self.x - o.x, y: self.y - o.y, z: self.z - o.z } } }
impl Neg for V3 { type Output = V3; fn neg(self) -> V3 { V3 { x: -self.x, y: -self.y, z: -self.z } } }
impl Mul<f32> for V3 { type Output = V3; fn mul(self, s: f32) -> V3 { V3 { x: self.x * s, y: self.y * s, z: self.z * s } } }

impl V3 {
    fn div(self, s: f32) -> V3 { V3 { x: self.x / s, y: self.y / s, z: self.z / s } }
    fn dot(self, o: V3) -> f32 { self.x * o.x + self.y * o.y + self.z * o.z }
    fn cross(self, o: V3) -> V3 {
        V3 { x: self.y * o.z - self.z * o.y, y: self.z * o.x - self.x * o.z, z: self.x * o.y - self.y * o.x }
    }
    fn length_squared(self) -> f32 { self.dot(self) }
    fn length(self) -> f32 { self.length_squared().sqrt() }
    fn normalized(self) -> V3 {
        let l = self.length_squared();
        if l == 0.0 { ZERO } else { self.div(l.sqrt()) }
    }
    fn flat(self) -> V2 { V2 { x: self.x, y: self.z } }
}

// --- DetMath ----------------------------------------------------------------

const fn b(v: u64) -> f64 { f64::from_bits(v) }

fn k_sin(r: f64) -> f64 {
    let z = r * r;
    let v = z * r;
    r + v * (-b(0x3FC5555555555549) + z * (b(0x3F8111111110F8A6) + z * (-b(0x3F2A01A019C161D5)
        + z * (b(0x3EC71DE357B1FE7D) + z * (-b(0x3E5AE5E68A2B9CEB) + z * b(0x3DE5D93A5ACFD57C))))))
}

fn k_cos(r: f64) -> f64 {
    let z = r * r;
    let hz = 0.5 * z;
    let w = 1.0 - hz;
    let p = z * (b(0x3FA555555555554C) + z * (-b(0x3F56C16C16C15177) + z * (b(0x3EFA01A019CB1590)
        + z * (-b(0x3E927E4F809C52AD) + z * (b(0x3E21EE9EBDB4B1C4) + z * -b(0x3DA8FAE9BE8838D4))))));
    w + (((1.0 - w) - hz) + z * p)
}

fn reduce(x: f64) -> (f64, i64) {
    let n = (x * b(0x3FE45F306DC9C883) + 0.5).floor();
    ((x - n * b(0x3FF921FB54400000)) - n * b(0x3DD0B4611A626331), n as i64 & 3)
}

fn det_sin(x: f64) -> f64 {
    match reduce(x) { (r, 0) => k_sin(r), (r, 1) => k_cos(r), (r, 2) => -k_sin(r), (r, _) => -k_cos(r) }
}

fn det_cos(x: f64) -> f64 {
    match reduce(x) { (r, 0) => k_cos(r), (r, 1) => -k_sin(r), (r, 2) => -k_cos(r), (r, _) => k_sin(r) }
}

const ATAN_HI: [f64; 4] = [b(0x3FDDAC670561BB4F), b(0x3FE921FB54442D18), b(0x3FEF730BD281F69B), b(0x3FF921FB54442D18)];
const ATAN_LO: [f64; 4] = [b(0x3C7A2B7F222F65E2), b(0x3C81A62633145C07), b(0x3C7007887AF0CBBD), b(0x3C91A62633145C07)];

fn det_atan(x: f64) -> f64 {
    let a = x.abs();
    let (ax, id) = if a >= 39.0 / 16.0 { (-1.0 / a, Some(3)) }
        else if a >= 19.0 / 16.0 { ((a - 1.5) / (1.0 + 1.5 * a), Some(2)) }
        else if a >= 11.0 / 16.0 { ((a - 1.0) / (a + 1.0), Some(1)) }
        else if a >= 7.0 / 16.0 { ((2.0 * a - 1.0) / (2.0 + a), Some(0)) }
        else { (a, None) };
    let z = ax * ax;
    let w = z * z;
    let s1 = z * (b(0x3FD555555555550D) + w * (b(0x3FC24924920083FF) + w * (b(0x3FB745CDC54C206E)
        + w * (b(0x3FB10D66A0D03D51) + w * (b(0x3FA97B4B24760DEB) + w * b(0x3F90AD3AE322DA11))))));
    let s2 = w * (-b(0x3FC999999998EBC4) + w * (-b(0x3FBC71C6FE231671) + w * (-b(0x3FB3B0F2AF749A6D)
        + w * (-b(0x3FADDE2D52DEFD9A) + w * -b(0x3FA2B4442C6A6C2F)))));
    let res = match id {
        None => ax - ax * (s1 + s2),
        Some(i) => { let i: usize = i; ATAN_HI[i] - ((ax * (s1 + s2) - ATAN_LO[i]) - ax) }
    };
    if x < 0.0 { -res } else { res }
}

fn det_atan2(y: f64, x: f64) -> f64 {
    let (ax, ay) = (x.abs(), y.abs());
    if ax == 0.0 && ay == 0.0 { return 0.0; }
    let mut a = if ay <= ax { det_atan(ay / ax) } else { PI / 2.0 - det_atan(ax / ay) };
    if x < 0.0 { a = PI - a; }
    if y < 0.0 { -a } else { a }
}

fn deg_to_rad(d: f64) -> f64 { d * (PI / 180.0) }

fn flat_angle(a: V2, c: V2) -> f64 {
    if a.length_squared() == 0.0 || c.length_squared() == 0.0 { return 0.0; }
    det_atan2((a.x * c.y - a.y * c.x) as f64, (a.x * c.x + a.y * c.y) as f64).abs()
}

/// Godot's wrapf.
fn wrapf(v: f64, lo: f64, hi: f64) -> f64 {
    let range = hi - lo;
    let r = v - range * ((v - lo) / range).floor();
    let tol = (CMP_EPSILON * r.abs()).max(CMP_EPSILON);
    if r == hi || (r - hi).abs() < tol { lo } else { r }
}

/// Godot's Geometry3D closest points between segments (Eberly), then the
/// distance between the two points.
fn segment_distance(p0: V3, p1: V3, q0: V3, q1: V3) -> f32 {
    let (p, q, r) = (p1 - p0, q1 - q0, p0 - q0);
    let (a, bb, c, d, e) = (p.dot(p), p.dot(q), q.dot(q), p.dot(r), q.dot(r));
    let unit = |n: f32| if n <= 0.0 { 0.0 } else if n >= a { 1.0 } else { n / a };
    let det = a * c - bb * bb;
    let (s, t): (f32, f32) = if det as f64 > CMP_EPSILON {
        let (bte, ctd) = (bb * e, c * d);
        if bte <= ctd {
            if e <= 0.0 {
                (if -d >= a { 1.0 } else if -d > 0.0 { -d / a } else { 0.0 }, 0.0)
            } else if e < c {
                (0.0, e / c)
            } else {
                (if bb - d >= a { 1.0 } else if bb - d > 0.0 { (bb - d) / a } else { 0.0 }, 1.0)
            }
        } else if bte - ctd >= det {
            if bb + e <= 0.0 { (unit(-d), 0.0) }
            else if bb + e < c { (1.0, (bb + e) / c) }
            else { (unit(bb - d), 1.0) }
        } else {
            let (ate, btd) = (a * e, bb * d);
            if ate <= btd { (unit(-d), 0.0) }
            else if ate - btd >= det { (unit(bb - d), 1.0) }
            else { ((bte - ctd) / det, (ate - btd) / det) }
        }
    } else if e <= 0.0 {
        (unit(-d), 0.0)
    } else if e >= c {
        (unit(bb - d), 1.0)
    } else {
        (0.0, e / c)
    };
    let ps = p0 * (1.0 - s) + p1 * s;
    let qt = q0 * (1.0 - t) + q1 * t;
    (qt - ps).length()
}

// --- State ------------------------------------------------------------------

/// Plain ints, not enums: a snapshot is raw bytes copied over this struct.
mod st {
    pub const IDLE: i32 = 0;
    pub const WALK: i32 = 1;
    pub const DASH: i32 = 2;
    pub const JUMP: i32 = 3;
    pub const ATTACK: i32 = 4;
    pub const DODGE: i32 = 5;
    pub const GUARD: i32 = 6;
    pub const GUARD_STUN: i32 = 7;
    pub const HITSTUN: i32 = 8;
    pub const KNOCKDOWN: i32 = 9;
    pub const WAKEUP: i32 = 10;
}
const D_FORWARD: i32 = 1;
const D_BACK: i32 = 2;
const D_LEFT: i32 = 3;
const D_RIGHT: i32 = 4;
// InputFrame.Btn bit numbers.
const LIGHT: usize = 0;
const HEAVY: usize = 1;
const JUMP_BTN: usize = 3;
const GUARD_BTN: usize = 4;
const DASH_BTN: usize = 8;

#[repr(C)]
#[derive(Clone, Copy, Default)]
struct Fighter {
    pos: V3, vel: V3,
    yaw: f64, health: f64,
    slot: i32, team: i32, state: i32, state_frame: i32, state_len: i32, hitstop: i32, driven: i32,
    mv: i32, move_serial: i32, move_connected: i32, move_hit: i32,
    dodge_dir: i32, dodge_buf_dir: i32, dodge_buf_frames: i32, invuln: i32, land_frame: i32,
    since_hit_landed: i32, dash_cooldown: i32, retarget_timer: i32, combo_hits_taken: i32,
    last_attacker: i32, last_victim: i32, contact_id: i32, contacted: i32, target: i32,
    buffer: [i32; BUFFER_SIZE], held_frames: [i32; BUFFER_SIZE],
    move_x: i32, move_y: i32, held: i32,
}

impl Fighter {
    fn fwd(&self) -> V3 { V3 { x: -det_sin(self.yaw) as f32, y: 0.0, z: -det_cos(self.yaw) as f32 } }
    fn right(&self) -> V3 { V3 { x: det_cos(self.yaw) as f32, y: 0.0, z: -det_sin(self.yaw) as f32 } }
    fn to_world2(&self, v: V2) -> V3 { self.right() * v.x + self.fwd() * v.y }
    fn to_world3(&self, v: V3) -> V3 { self.right() * v.x + UP * v.y + self.fwd() * v.z }
    fn stick(&self) -> V2 { V2 { x: self.move_x as f32, y: self.move_y as f32 }.div(127.0) }
    fn airborne(&self) -> bool { self.pos.y > 0.0 || self.vel.y > 0.0 }
    fn guard_held(&self) -> bool { self.held & (1 << GUARD_BTN) != 0 }
    fn consume(&mut self, bit: usize) -> bool {
        let had = self.buffer[bit] > 0;
        if had { self.buffer[bit] = 0; }
        had
    }
    fn set_ground_velocity(&mut self, v: V3) {
        self.vel.x = v.x;
        self.vel.z = v.z;
        self.driven = 1;
    }
}

#[derive(Clone, Copy)]
struct Hitbox { attacker: usize, mv: Move, hit_id: i32, a: V3, b: V3, origin: V3, forward: V3, right: V3 }

impl Hitbox {
    fn world_knockback(&self) -> V3 {
        self.right * self.mv.kx as f32 + UP * self.mv.ky as f32 + self.forward * self.mv.kz as f32
    }
}

pub struct World {
    t: Tuning,
    moves: Vec<Move>,
    count: usize,
    events: i32,
    f: [Fighter; MAX_FIGHTERS],
}

impl World {
    fn enter(&mut self, i: usize, s: i32) {
        let f = &mut self.f[i];
        let prev = f.state;
        f.state = s;
        f.state_frame = 0;
        if prev == st::DASH && s != st::DASH { f.dash_cooldown = self.t.dash_cooldown_frames as i32; }
        if prev != s || s == st::ATTACK || s == st::HITSTUN { self.events += 1; }
    }

    fn set_health(&mut self, i: usize, v: f64) {
        self.f[i].health = v.clamp(0.0, self.t.max_health);
        self.events += 1;
    }

    fn face_target(&mut self, i: usize, max_step: f64) {
        let target = self.f[i].target;
        if target < 0 { return; }
        let mut to = self.f[target as usize].pos - self.f[i].pos;
        to.y = 0.0;
        if (to.length_squared() as f64) < 0.0001 { return; }
        let f = &mut self.f[i];
        let diff = wrapf(det_atan2(-to.x as f64, -to.z as f64) - f.yaw, -PI, PI);
        f.yaw = wrapf(f.yaw + diff.clamp(-max_step, max_step), -PI, PI);
    }

    fn turn_step(&self) -> f64 { deg_to_rad(self.t.turn_speed_deg) / self.t.tick_rate }

    fn feed_input(&mut self, i: usize, input: &[i32]) {
        let keep = self.t.input_buffer_frames as i32 + 1;
        let f = &mut self.f[i];
        let held = input[2];
        let pressed = held & !f.held;
        f.move_x = input[0];
        f.move_y = input[1];
        f.held = held;
        for k in 0..BUFFER_SIZE {
            if pressed & (1 << k) != 0 { f.buffer[k] = keep; }
            f.held_frames[k] = if held & (1 << k) != 0 { f.held_frames[k] + 1 } else { 0 };
        }
        if input[3] != 0 {
            f.dodge_buf_dir = input[3];
            f.dodge_buf_frames = keep;
        }
    }

    fn pick_auto(&self, me: &Fighter, current: i32, intent: V3) -> i32 {
        let t = &self.t;
        let ahead = me.fwd().flat();
        let has_intent = intent.x != 0.0 || intent.y != 0.0 || intent.z != 0.0;
        let (mut best, mut best_score, mut current_score) = (-1, f64::NEG_INFINITY, f64::NEG_INFINITY);
        for c in &self.f[..self.count] {
            if c.team == me.team || c.state == st::KNOCKDOWN { continue; }
            let d = (c.pos - me.pos).flat();
            let dist = d.length() as f64;
            let cost = t.distance_weight * dist + t.far_weight * (dist - t.far_range).max(0.0);
            let mut s = -t.angle_weight * flat_angle(ahead, d) - cost;
            if has_intent { s -= t.intent_weight * flat_angle(intent.flat(), d); }
            if dist <= t.close_range { s += t.close_bonus; }
            if c.target == me.slot && c.state == st::ATTACK { s += t.attacking_bonus; }
            if c.slot == me.last_victim && me.since_hit_landed as f64 <= t.engaged_frames { s += t.engaged_bonus; }
            if c.slot == current { current_score = s; }
            // Slots ascend, so a tie keeps the lower one.
            if s > best_score { best = c.slot; best_score = s; }
        }
        if best != current && current_score > f64::NEG_INFINITY && best_score < current_score + t.hysteresis_margin {
            return current;
        }
        best
    }

    fn tick_targeting(&mut self, i: usize) {
        let f = &mut self.f[i];
        if f.retarget_timer > 0 { f.retarget_timer -= 1; }
        if f.state == st::DODGE || f.dodge_buf_frames > 0 || f.buffer[HEAVY] > 0 { return; }
        if f.target < 0 || (f.retarget_timer == 0 && f.state != st::ATTACK) {
            f.retarget_timer = self.t.retarget_check_frames as i32;
            let me = *f;
            let m = me.stick();
            let intent = if (m.length() as f64) < self.t.intent_stick_threshold { ZERO } else { me.to_world2(m.normalized()) };
            let pick = self.pick_auto(&me, me.target, intent);
            if pick >= 0 { self.f[i].target = pick; }
        }
    }

    fn try_dodge(&mut self, i: usize) -> bool {
        let f = &mut self.f[i];
        if f.dodge_buf_frames <= 0 || f.dodge_buf_dir == 0 { return false; }
        f.dodge_dir = f.dodge_buf_dir;
        f.dodge_buf_frames = 0;
        f.dodge_buf_dir = 0;
        f.vel.x = 0.0;
        f.vel.z = 0.0;
        self.enter(i, st::DODGE);
        self.events += 1;
        true
    }

    fn start_move(&mut self, i: usize, index: i32) {
        let f = &mut self.f[i];
        f.mv = index;
        f.move_serial += 1;
        f.move_connected = 0;
        f.move_hit = 0;
        self.enter(i, st::ATTACK);
    }

    fn try_actions(&mut self, i: usize, allow_guard: bool) -> bool {
        if self.try_dodge(i) { return true; }
        if self.f[i].consume(HEAVY) {
            self.start_move(i, self.moves.len() as i32 - 1);
            return true;
        }
        if self.f[i].consume(LIGHT) {
            self.start_move(i, 0);
            return true;
        }
        if self.f[i].consume(JUMP_BTN) {
            self.enter(i, st::JUMP);
            let f = &mut self.f[i];
            f.vel = f.to_world2(f.stick()) * self.t.walk_speed as f32;
            f.vel.y = self.t.jump_velocity as f32;
            f.pos.y = (f.pos.y as f64).max(0.001) as f32;
            return true;
        }
        if self.f[i].dash_cooldown == 0 && self.f[i].consume(DASH_BTN) {
            self.enter(i, st::DASH);
            return true;
        }
        if allow_guard && self.f[i].guard_held() {
            self.enter(i, st::GUARD);
            return true;
        }
        false
    }

    fn tick_neutral(&mut self, i: usize) {
        self.face_target(i, self.turn_step());
        if self.try_actions(i, true) { return; }
        let m = self.f[i].stick();
        let eps = CMP_EPSILON as f32;
        if m.x.abs() < eps && m.y.abs() < eps {
            if self.f[i].state != st::IDLE { self.enter(i, st::IDLE); }
            return;
        }
        if self.f[i].state != st::WALK { self.enter(i, st::WALK); }
        let v = self.f[i].to_world2(m) * self.t.walk_speed as f32;
        self.f[i].set_ground_velocity(v);
    }

    fn dash_speed_at(&self, frame: i32) -> f64 {
        let t = &self.t;
        let fr = frame as f64;
        let lag_from = t.dash_startup_frames + t.dash_frames;
        if frame <= 0 { 0.0 }
        else if fr <= t.dash_startup_frames { t.dash_speed * fr / t.dash_startup_frames }
        else if fr <= lag_from { t.dash_speed }
        else if fr > lag_from + t.dash_end_lag_frames { 0.0 }
        else { t.dash_speed * (lag_from + t.dash_end_lag_frames - fr) / t.dash_end_lag_frames }
    }

    fn tick_dash(&mut self, i: usize) {
        self.face_target(i, self.turn_step());
        if self.try_dodge(i) { return; }
        let frame = self.f[i].state_frame;
        if frame as f64 > self.t.dash_startup_frames + self.t.dash_frames + self.t.dash_end_lag_frames {
            self.enter(i, st::IDLE);
            return;
        }
        let v = self.f[i].fwd() * self.dash_speed_at(frame) as f32;
        self.f[i].set_ground_velocity(v);
    }

    fn lunge_arrived(&self, f: &Fighter, m: &Move) -> bool {
        if f.move_connected != 0 { return true; }
        if f.target < 0 { return false; }
        let mut d = self.f[f.target as usize].pos - (f.pos + f.to_world3(offset(m)));
        d.y = 0.0;
        d.length() as f64 <= self.t.body_radius + self.t.lunge_stop_reach
    }

    fn tick_attack(&mut self, i: usize) {
        let mv = self.f[i].mv;
        let m = self.moves[mv as usize];
        let fr = self.f[i].state_frame as f64;
        let track = if m.track_frames < 0.0 { m.startup - self.t.attack_track_lock_frames } else { m.track_frames };
        if fr <= track {
            self.face_target(i, deg_to_rad(self.t.attack_track_turn_deg) / self.t.tick_rate);
        }
        if fr >= m.lunge_start && fr < m.lunge_start + m.lunge_frames {
            let f = self.f[i];
            let v = if self.lunge_arrived(&f, &m) { ZERO } else { f.fwd() * m.lunge_speed as f32 };
            self.f[i].set_ground_velocity(v);
        }
        if fr >= m.cancel_start && fr <= m.cancel_end && (self.f[i].move_hit != 0 || m.cancel_requires_hit == 0.0)
            && mv + 1 < self.moves.len() as i32 - 1 && self.f[i].consume(LIGHT) {
            self.start_move(i, mv + 1);
            return;
        }
        let total = m.startup + m.active + m.recovery;
        if fr >= total - self.t.dodge_cancel_recovery_frames && self.try_dodge(i) { return; }
        if fr >= total { self.enter(i, st::IDLE); }
    }

    fn sway_step(&mut self, i: usize, step: f64, to_right: bool) {
        let sgn = if to_right { 1.0 } else { -1.0 };
        let f = self.f[i];
        if f.target < 0 {
            self.f[i].pos = f.pos + f.right() * (step * sgn) as f32;
            return;
        }
        let c = self.f[f.target as usize].pos;
        let mut off = f.pos - c;
        off.y = 0.0;
        let r = off.length() as f64;
        if r < 0.1 { return; }
        let angle = sgn * step / r;
        let (co, si) = (det_cos(angle), det_sin(angle));
        let (ox, oz) = (off.x as f64, off.z as f64);
        let (rx, rz) = ((co * ox + si * oz) as f32, (co * oz - si * ox) as f32);
        self.f[i].pos = V3 { x: (c.x as f64 + rx as f64) as f32, y: f.pos.y, z: (c.z as f64 + rz as f64) as f32 };
        self.face_target(i, PI);
    }

    fn tick_dodge(&mut self, i: usize) {
        let t = self.t;
        let dir = self.f[i].dodge_dir;
        let fr = self.f[i].state_frame as f64;
        let (total, v) = match dir {
            D_LEFT | D_RIGHT => {
                if fr <= t.sway_move_frames { self.sway_step(i, t.sway_distance / t.sway_move_frames, dir == D_RIGHT); }
                (t.sway_total_frames, ZERO)
            }
            D_BACK => {
                let speed = t.backflip_distance / (t.backflip_move_frames / t.tick_rate);
                (t.backflip_total_frames, if fr <= t.backflip_move_frames { -self.f[i].fwd() * speed as f32 } else { ZERO })
            }
            _ => (t.duck_total_frames, ZERO),
        };
        self.f[i].set_ground_velocity(v);
        if fr >= total { self.enter(i, st::IDLE); }
    }

    fn dodge_invulnerable(&self, f: &Fighter) -> bool {
        let last = match f.dodge_dir {
            D_LEFT | D_RIGHT => self.t.sway_invuln_frames,
            D_BACK => self.t.backflip_invuln_frames,
            _ => self.t.duck_invuln_frames,
        };
        let fr = f.state_frame as f64;
        f.state == st::DODGE && fr >= self.t.dodge_invuln_start && fr <= last
    }

    fn tick_knockdown(&mut self, i: usize) {
        let f = &mut self.f[i];
        if f.land_frame < 0 && !f.airborne() { f.land_frame = f.state_frame; }
        if f.land_frame >= 0 && (f.state_frame - f.land_frame) as f64 >= self.t.knockdown_frames {
            self.enter(i, st::WAKEUP);
            self.f[i].invuln = self.t.wakeup_invuln_frames as i32;
            self.events += 1;
        }
    }

    fn apply_motion(&mut self, i: usize) {
        let t = &self.t;
        let dt = 1.0 / t.tick_rate;
        let f = &mut self.f[i];
        let was_air = f.airborne();
        if was_air {
            let falling_down = f.state == st::KNOCKDOWN && f.vel.y < 0.0;
            let g = if falling_down { t.knockdown_fall_gravity } else { t.gravity };
            f.vel.y = (f.vel.y as f64 - g * dt) as f32;
        } else if f.driven == 0 {
            // Vector2.move_toward(ZERO, friction)
            let delta = (t.ground_friction * dt) as f32;
            let vd = V2 { x: 0.0 - f.vel.x, y: 0.0 - f.vel.z };
            let len = vd.length();
            if len <= delta || len < CMP_EPSILON as f32 {
                f.vel.x = 0.0;
                f.vel.z = 0.0;
            } else {
                let s = vd.div(len).mul(delta);
                f.vel.x += s.x;
                f.vel.z += s.y;
            }
        }
        f.pos = f.pos + f.vel * dt as f32;
        if f.pos.y <= 0.0 {
            f.pos.y = 0.0;
            if f.vel.y < 0.0 { f.vel.y = 0.0; }
            if was_air {
                self.events += 1;
                if f.state == st::JUMP {
                    self.enter(i, st::IDLE);
                } else if f.state == st::KNOCKDOWN {
                    f.vel.x *= 0.5;
                    f.vel.z *= 0.5;
                }
            }
        }
    }

    fn sim_tick(&mut self, i: usize) {
        let f = &mut self.f[i];
        f.state_frame += 1;
        f.driven = 0;
        if f.dash_cooldown > 0 { f.dash_cooldown -= 1; }
        if f.invuln > 0 { f.invuln -= 1; }
        if f.since_hit_landed < NEVER { f.since_hit_landed += 1; }
        self.tick_targeting(i);
        let f = self.f[i];
        match f.state {
            st::IDLE | st::WALK => self.tick_neutral(i),
            st::DASH => self.tick_dash(i),
            st::JUMP => self.face_target(i, self.turn_step()),
            st::ATTACK => self.tick_attack(i),
            st::DODGE => self.tick_dodge(i),
            st::GUARD => {
                self.face_target(i, self.turn_step());
                if !f.guard_held() { self.enter(i, st::IDLE); } else { self.try_actions(i, false); }
            }
            st::GUARD_STUN if f.state_frame >= f.state_len =>
                self.enter(i, if f.guard_held() { st::GUARD } else { st::IDLE }),
            st::HITSTUN if f.state_frame >= f.state_len && !f.airborne() => self.enter(i, st::IDLE),
            st::KNOCKDOWN => self.tick_knockdown(i),
            st::WAKEUP => {
                self.face_target(i, self.turn_step());
                if f.state_frame as f64 >= self.t.wakeup_frames { self.enter(i, st::IDLE); }
            }
            _ => {}
        }
        self.apply_motion(i);
        let f = &mut self.f[i];
        for v in &mut f.buffer { *v -= (*v > 0) as i32; }
        if f.dodge_buf_frames > 0 { f.dodge_buf_frames -= 1; }
    }

    fn separate(&mut self) {
        for i in 0..self.count {
            for j in i + 1..self.count {
                let (a, c) = (self.f[i].pos, self.f[j].pos);
                if (a.y as f64 - c.y as f64).abs() >= self.t.body_height { continue; }
                let mut d = c - a;
                d.y = 0.0;
                let min_d = self.t.body_radius + self.t.body_radius;
                let dist = d.length() as f64;
                if dist >= min_d { continue; }
                let n = if dist > 0.0001 { d.div(dist as f32) } else { V3 { x: 1.0, y: 0.0, z: 0.0 } };
                let push = n * ((min_d - dist) * 0.5) as f32;
                self.f[i].pos = a - push;
                self.f[j].pos = c + push;
            }
        }
    }

    /// Capsule (a, b, radius), None when the fighter can't be touched.
    fn hurtbox(&self, f: &Fighter) -> Option<(V3, V3, f64)> {
        if f.state == st::KNOCKDOWN && f.land_frame >= 0 { return None; }
        let r = self.t.body_radius;
        let h = if f.state == st::DODGE && f.dodge_dir == D_FORWARD { self.t.duck_height }
            else if f.state == st::KNOCKDOWN { self.t.lying_height }
            else { self.t.body_height };
        let h = h.max(r * 2.0);
        Some((f.pos + UP * r as f32, f.pos + UP * (h - r) as f32, r))
    }

    fn is_facing(&self, f: &Fighter, from: V3) -> bool {
        let mut to = from - f.pos;
        to.y = 0.0;
        if (to.length_squared() as f64) < 0.0001 { return true; }
        let (a, c) = (f.fwd(), to.normalized());
        det_atan2(a.cross(c).length() as f64, a.dot(c) as f64) * (180.0 / PI) <= self.t.guard_half_angle_deg
    }

    /// 0 = no contact, 1 = hit, 2 = blocked.
    fn receive_hit(&mut self, i: usize, hb: &Hitbox) -> i32 {
        let t = self.t;
        let m = &hb.mv;
        self.f[i].last_attacker = hb.attacker as i32;
        let f = self.f[i];
        if f.invuln > 0 || self.dodge_invulnerable(&f) || self.hurtbox(&f).is_none() { return 0; }
        if (f.state == st::GUARD || f.state == st::GUARD_STUN) && self.is_facing(&f, hb.origin) {
            let chip = m.damage * t.guard_chip_ratio;
            self.set_health(i, (f.health - chip).max(f.health.min(t.chip_min_health)));
            let push = hb.world_knockback() * t.guard_pushback_ratio as f32 * t.knockback_taken_mult as f32;
            self.enter(i, st::GUARD_STUN);
            let f = &mut self.f[i];
            f.state_len = m.guard_stun as i32;
            f.vel.x = push.x;
            f.vel.z = push.z;
            self.events += 1;
            return 2;
        }
        if f.state != st::HITSTUN && f.state != st::KNOCKDOWN { self.f[i].combo_hits_taken = 0; }
        let taken = self.f[i].combo_hits_taken;
        let scaled = (taken as f64 - t.combo_scaling_start_hit + 1.0).max(0.0);
        let dmg = m.damage * (1.0 - t.combo_scaling_step * scaled).max(t.combo_scaling_min);
        self.f[i].combo_hits_taken = taken + 1;
        self.set_health(i, f.health - dmg);
        if self.f[i].health <= 0.0 { self.set_health(i, t.max_health); }
        let by = &mut self.f[hb.attacker];
        by.last_victim = f.slot;
        by.since_hit_landed = 0;
        let kb = hb.world_knockback() * t.knockback_taken_mult as f32;
        if m.knockdown != 0.0 || f.state == st::KNOCKDOWN || taken + 1 >= KNOCKDOWN_HITS {
            self.enter(i, st::KNOCKDOWN);
            let f = &mut self.f[i];
            f.land_frame = -1;
            f.vel = V3 {
                x: (kb.x as f64 * t.juggle_knockback_mult) as f32,
                y: (kb.y as f64).max(t.juggle_pop_velocity) as f32,
                z: (kb.z as f64 * t.juggle_knockback_mult) as f32,
            };
            f.pos.y = (f.pos.y as f64).max(0.001) as f32;
        } else {
            self.enter(i, st::HITSTUN);
            let f = &mut self.f[i];
            f.state_len = m.hitstun as i32;
            f.vel = V3 { x: kb.x, y: if f.airborne() { kb.y } else { 0.0 }, z: kb.z };
        }
        self.events += 1;
        1
    }

    fn resolve(&mut self) {
        self.separate();
        let max_r = self.t.arena_radius - self.t.body_radius;
        for f in &mut self.f[..self.count] {
            let h = f.pos.flat();
            if h.length() as f64 > max_r {
                let h = h.normalized().mul(max_r as f32);
                f.pos = V3 { x: h.x, y: f.pos.y, z: h.y };
            }
        }
        // Every contact is found on the pre-resolution state, then applied.
        let mut boxes: [Option<Hitbox>; MAX_FIGHTERS] = [None; MAX_FIGHTERS];
        let mut contacts = [(0u8, 0u8); MAX_FIGHTERS * MAX_FIGHTERS]; // attacker, victim
        let mut n = 0;
        for i in 0..self.count {
            let src = &self.f[i];
            if src.hitstop > 0 || src.state != st::ATTACK { continue; }
            let m = self.moves[src.mv as usize];
            let fr = src.state_frame as f64;
            if fr < m.startup || fr >= m.startup + m.active { continue; }
            let a = src.pos + src.to_world3(offset(&m));
            let forward = src.fwd();
            let hb = Hitbox { attacker: i, mv: m, hit_id: src.move_serial * 256, a, b: a + forward * m.length as f32,
                origin: src.pos, forward, right: src.right() };
            for v in 0..self.count {
                let victim = &self.f[v];
                if victim.team == src.team || (hb.hit_id == src.contact_id && src.contacted >> v & 1 != 0) { continue; }
                if let Some((ha, hbb, r)) = self.hurtbox(victim) {
                    if segment_distance(hb.a, hb.b, ha, hbb) as f64 <= m.radius + r {
                        contacts[n] = (i as u8, v as u8);
                        n += 1;
                    }
                }
            }
            boxes[i] = Some(hb);
        }
        for &(attacker, victim) in &contacts[..n] {
            let v = victim as usize;
            let Some(hb) = &boxes[attacker as usize] else { continue };
            let outcome = self.receive_hit(v, hb);
            if outcome == 0 { continue; }
            let mut stop = hb.mv.hitstop as i32;
            if outcome == 2 { stop = stop.min(self.t.hitstop_light as i32); }
            let by = &mut self.f[hb.attacker];
            if hb.hit_id != by.contact_id {
                by.contact_id = hb.hit_id;
                by.contacted = 0;
            }
            by.contacted |= 1 << v;
            by.move_connected = 1;
            if outcome == 1 { by.move_hit = 1; }
            by.hitstop = by.hitstop.max(stop);
            self.f[v].hitstop = self.f[v].hitstop.max(stop);
        }
    }

    fn step(&mut self, inputs: &[i32]) {
        for i in 0..self.count { self.feed_input(i, &inputs[i * 4..i * 4 + 4]); }
        for i in 0..self.count {
            if self.f[i].hitstop > 0 { self.f[i].hitstop -= 1; } else { self.sim_tick(i); }
        }
        self.resolve();
    }
}

fn offset(m: &Move) -> V3 { V3 { x: m.ox as f32, y: m.oy as f32, z: m.oz as f32 } }

// --- C interface (core.h) ---------------------------------------------------
// The wrapper checks sizes and passes only pointers from rs_create.

#[no_mangle]
pub unsafe extern "C" fn rs_create(t: *const Tuning, moves: *const Move, move_count: i32, fighters: i32, humans: i32) -> *mut World {
    let mut w = Box::new(World {
        t: *t,
        moves: std::slice::from_raw_parts(moves, (move_count as usize).min(MAX_MOVES)).to_vec(),
        count: (fighters as usize).min(MAX_FIGHTERS),
        events: 0,
        f: [Fighter::default(); MAX_FIGHTERS],
    });
    for i in 0..w.count as i32 {
        let max_health = w.t.max_health;
        let f = &mut w.f[i as usize];
        let ours = i < humans;
        f.slot = i;
        f.team = if ours { 0 } else { 1 };
        f.pos = V3 { x: (if ours { i } else { i - humans } as f64 * 1.5) as f32, y: 0.0, z: if ours { 2.0 } else { -2.0 } };
        f.yaw = wrapf(if ours { 0.0 } else { PI }, -PI, PI);
        f.health = max_health;
        f.mv = -1;
        f.land_frame = -1;
        f.last_attacker = -1;
        f.last_victim = -1;
        f.contact_id = -1;
        f.target = -1;
        f.since_hit_landed = NEVER;
    }
    Box::into_raw(w)
}

#[no_mangle]
pub unsafe extern "C" fn rs_destroy(w: *mut World) { drop(Box::from_raw(w)); }

#[no_mangle]
pub unsafe extern "C" fn rs_step(w: *mut World, inputs: *const i32) {
    let w = &mut *w;
    w.step(std::slice::from_raw_parts(inputs, w.count * 4));
}

#[no_mangle]
pub unsafe extern "C" fn rs_state_ptr(w: *mut World) -> *mut u8 { (*w).f.as_mut_ptr().cast() }

#[no_mangle]
pub unsafe extern "C" fn rs_state_size(w: *const World) -> i32 { (std::mem::size_of::<Fighter>() * (*w).count) as i32 }

#[no_mangle]
pub unsafe extern "C" fn rs_digest(w: *const World, out: *mut f64) -> i32 {
    let w = &*w;
    let mut n = 0;
    let mut put = |v: f64| { out.add(n).write(v); n += 1; };
    for f in &w.f[..w.count] {
        for v in [f.pos.x, f.pos.y, f.pos.z, f.vel.x, f.vel.y, f.vel.z] { put(v as f64); }
        put(f.yaw);
        put(f.health);
        for v in [f.state, f.state_frame, f.state_len, f.hitstop, f.driven, f.mv, f.move_serial, f.move_connected,
            f.move_hit, f.dodge_dir, f.dodge_buf_dir, f.dodge_buf_frames, f.invuln, f.land_frame, f.since_hit_landed,
            f.dash_cooldown, f.retarget_timer, f.combo_hits_taken, f.last_attacker, f.last_victim, f.contact_id,
            f.contacted, f.target] { put(v as f64); }
        for k in 0..BUFFER_SIZE {
            put(f.buffer[k] as f64);
            put(f.held_frames[k] as f64);
        }
    }
    n as i32
}

#[no_mangle]
pub unsafe extern "C" fn rs_events(w: *const World) -> i32 { (*w).events }
