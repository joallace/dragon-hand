// C++ port of the benchmark slice (tools/native_sim/slice_fighter.gd and
// slice_world.gd). GDScript floats are float64 but Vector components are
// float32: every double -> float narrowing below mirrors one there.
#include "core.h"

#include <algorithm>
#include <cmath>
#include <cstring>

namespace {

constexpr double PI = 3.1415926535897932384626433833;
constexpr double CMP_EPSILON = 0.00001;
constexpr int BUFFER_SIZE = 12;
constexpr int NEVER = 1 << 20;
constexpr int KNOCKDOWN_HITS = 5;

struct V2 {
	float x, y;
	float length() const { return std::sqrt(x * x + y * y); }
	float length_squared() const { return x * x + y * y; }
	V2 operator*(double s) const { return { x * float(s), y * float(s) }; }
	V2 operator/(double s) const { return { x / float(s), y / float(s) }; }
	V2 operator+(V2 o) const { return { x + o.x, y + o.y }; }
	V2 operator-(V2 o) const { return { x - o.x, y - o.y }; }
	V2 normalized() const {
		float l = length_squared();
		if (l == 0) {
			return { 0, 0 };
		}
		l = std::sqrt(l);
		return { x / l, y / l };
	}
};

struct V3 {
	float x, y, z;
	float length_squared() const { return x * x + y * y + z * z; }
	float length() const { return std::sqrt(length_squared()); }
	V3 operator*(double s) const { return { x * float(s), y * float(s), z * float(s) }; }
	V3 operator/(double s) const { return { x / float(s), y / float(s), z / float(s) }; }
	V3 operator+(V3 o) const { return { x + o.x, y + o.y, z + o.z }; }
	V3 operator-(V3 o) const { return { x - o.x, y - o.y, z - o.z }; }
	V3 operator-() const { return { -x, -y, -z }; }
	float dot(V3 o) const { return x * o.x + y * o.y + z * o.z; }
	V3 cross(V3 o) const { return { y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x }; }
	V3 normalized() const {
		float l = length_squared();
		if (l == 0) {
			return { 0, 0, 0 };
		}
		l = std::sqrt(l);
		return { x / l, y / l, z / l };
	}
};
constexpr V3 UP = { 0, 1, 0 };
constexpr V3 ZERO = { 0, 0, 0 };

V2 flat(V3 v) {
	return { v.x, v.z };
}

// --- DetMath -----------------------------------------------------------------

double bits(uint64_t b) {
	double d;
	std::memcpy(&d, &b, sizeof d);
	return d;
}

double k_sin(double r) {
	double z = r * r;
	double v = z * r;
	return r + v * (-bits(0x3FC5555555555549) + z * (bits(0x3F8111111110F8A6) + z * (-bits(0x3F2A01A019C161D5) + z * (bits(0x3EC71DE357B1FE7D) + z * (-bits(0x3E5AE5E68A2B9CEB) + z * bits(0x3DE5D93A5ACFD57C))))));
}

double k_cos(double r) {
	double z = r * r;
	double hz = 0.5 * z;
	double w = 1.0 - hz;
	double p = z * (bits(0x3FA555555555554C) + z * (-bits(0x3F56C16C16C15177) + z * (bits(0x3EFA01A019CB1590) + z * (-bits(0x3E927E4F809C52AD) + z * (bits(0x3E21EE9EBDB4B1C4) + z * -bits(0x3DA8FAE9BE8838D4))))));
	return w + (((1.0 - w) - hz) + z * p);
}

double reduce(double x, int &quadrant) {
	double n = std::floor(x * bits(0x3FE45F306DC9C883) + 0.5);
	quadrant = int(int64_t(n) & 3);
	return (x - n * bits(0x3FF921FB54400000)) - n * bits(0x3DD0B4611A626331);
}

double det_sin(double x) {
	int q;
	double r = reduce(x, q);
	switch (q) {
		case 0: return k_sin(r);
		case 1: return k_cos(r);
		case 2: return -k_sin(r);
		default: return -k_cos(r);
	}
}

double det_cos(double x) {
	int q;
	double r = reduce(x, q);
	switch (q) {
		case 0: return k_cos(r);
		case 1: return -k_sin(r);
		case 2: return -k_cos(r);
		default: return k_sin(r);
	}
}

double det_atan(double x) {
	static const double HI[4] = { bits(0x3FDDAC670561BB4F), bits(0x3FE921FB54442D18), bits(0x3FEF730BD281F69B), bits(0x3FF921FB54442D18) };
	static const double LO[4] = { bits(0x3C7A2B7F222F65E2), bits(0x3C81A62633145C07), bits(0x3C7007887AF0CBBD), bits(0x3C91A62633145C07) };
	double ax = std::fabs(x);
	int id = -1;
	if (ax >= 39.0 / 16.0) {
		id = 3;
		ax = -1.0 / ax;
	} else if (ax >= 19.0 / 16.0) {
		id = 2;
		ax = (ax - 1.5) / (1.0 + 1.5 * ax);
	} else if (ax >= 11.0 / 16.0) {
		id = 1;
		ax = (ax - 1.0) / (ax + 1.0);
	} else if (ax >= 7.0 / 16.0) {
		id = 0;
		ax = (2.0 * ax - 1.0) / (2.0 + ax);
	}
	double z = ax * ax;
	double w = z * z;
	double s1 = z * (bits(0x3FD555555555550D) + w * (bits(0x3FC24924920083FF) + w * (bits(0x3FB745CDC54C206E) + w * (bits(0x3FB10D66A0D03D51) + w * (bits(0x3FA97B4B24760DEB) + w * bits(0x3F90AD3AE322DA11))))));
	double s2 = w * (-bits(0x3FC999999998EBC4) + w * (-bits(0x3FBC71C6FE231671) + w * (-bits(0x3FB3B0F2AF749A6D) + w * (-bits(0x3FADDE2D52DEFD9A) + w * -bits(0x3FA2B4442C6A6C2F)))));
	double res = id < 0 ? ax - ax * (s1 + s2) : HI[id] - ((ax * (s1 + s2) - LO[id]) - ax);
	return x < 0.0 ? -res : res;
}

double det_atan2(double y, double x) {
	double ax = std::fabs(x);
	double ay = std::fabs(y);
	if (ax == 0.0 && ay == 0.0) {
		return 0.0;
	}
	double a = ay <= ax ? det_atan(ay / ax) : PI / 2.0 - det_atan(ax / ay);
	if (x < 0.0) {
		a = PI - a;
	}
	return y < 0.0 ? -a : a;
}

double deg_to_rad(double d) {
	return d * (PI / 180.0);
}

double flat_angle(V2 a, V2 b) {
	if (a.length_squared() == 0.0f || b.length_squared() == 0.0f) {
		return 0.0;
	}
	return std::fabs(det_atan2(a.x * b.y - a.y * b.x, a.x * b.x + a.y * b.y));
}

// Godot's wrapf.
double wrapf(double v, double lo, double hi) {
	double range = hi - lo;
	double r = v - range * std::floor((v - lo) / range);
	double tol = std::max(CMP_EPSILON * std::fabs(r), CMP_EPSILON);
	return r == hi || std::fabs(r - hi) < tol ? lo : r;
}

double clampf(double v, double lo, double hi) {
	return v < lo ? lo : (v > hi ? hi : v);
}

// Godot's Geometry3D::get_closest_points_between_segments (Eberly), then the
// distance between the two points.
float segment_distance(V3 p0, V3 p1, V3 q0, V3 q1) {
	V3 p = p1 - p0, q = q1 - q0, r = p0 - q0;
	float a = p.dot(p), b = p.dot(q), c = q.dot(q), d = p.dot(r), e = q.dot(r);
	float s = 0, t = 0;
	auto unit = [a](float n) { return n <= 0.0f ? 0.0f : (n >= a ? 1.0f : n / a); };
	float det = a * c - b * b;
	if (double(det) > CMP_EPSILON) {
		float bte = b * e, ctd = c * d;
		if (bte <= ctd) {
			if (e <= 0.0f) {
				s = -d >= a ? 1.0f : (-d > 0.0f ? -d / a : 0.0f);
			} else if (e < c) {
				t = e / c;
			} else {
				s = b - d >= a ? 1.0f : (b - d > 0.0f ? (b - d) / a : 0.0f);
				t = 1;
			}
		} else {
			s = bte - ctd;
			if (s >= det) {
				if (b + e <= 0.0f) {
					s = unit(-d);
				} else if (b + e < c) {
					s = 1;
					t = (b + e) / c;
				} else {
					s = unit(b - d);
					t = 1;
				}
			} else {
				float ate = a * e, btd = b * d;
				if (ate <= btd) {
					s = unit(-d);
				} else {
					t = ate - btd;
					if (t >= det) {
						s = unit(b - d);
						t = 1;
					} else {
						s /= det;
						t /= det;
					}
				}
			}
		}
	} else if (e <= 0.0f) {
		s = unit(-d);
	} else if (e >= c) {
		s = unit(b - d);
		t = 1;
	} else {
		t = e / c;
	}
	V3 ps = p0 * (1 - s) + p1 * s;
	V3 qt = q0 * (1 - t) + q1 * t;
	return (qt - ps).length();
}

// --- State -------------------------------------------------------------------

enum State { IDLE, WALK, DASH, JUMP, ATTACK, DODGE, GUARD, GUARD_STUN, HITSTUN, KNOCKDOWN, WAKEUP };
enum Dodge { D_NONE, D_FORWARD, D_BACK, D_LEFT, D_RIGHT };
enum Btn { LIGHT = 0, HEAVY = 1, JUMP_BTN = 3, GUARD_BTN = 4, DASH_BTN = 8 }; // bit numbers

struct Fighter {
	V3 pos, vel;
	double yaw, health;
	int32_t slot, team, state, state_frame, state_len, hitstop, driven, move, move_serial, move_connected, move_hit,
			dodge_dir, dodge_buf_dir, dodge_buf_frames, invuln, land_frame, since_hit_landed, dash_cooldown,
			retarget_timer, combo_hits_taken, last_attacker, last_victim, contact_id, contacted, target;
	int32_t buffer[BUFFER_SIZE], held_frames[BUFFER_SIZE];
	int32_t move_x, move_y, held;
};

struct Hitbox {
	int attacker;
	const Move *move;
	int hit_id;
	V3 a, b, origin, forward, right;
	double radius;
	V3 world_knockback() const {
		return right * float(move->kx) + UP * float(move->ky) + forward * float(move->kz);
	}
};

struct Hurtbox {
	bool any;
	V3 a, b;
	double r;
};

struct World {
	Tuning t;
	Move moves[16];
	int move_count, count, events;
	Fighter f[MAX_FIGHTERS];

	void event() { events++; }

	static V3 fwd(const Fighter &f) { return { float(-det_sin(f.yaw)), 0, float(-det_cos(f.yaw)) }; }
	static V3 right(const Fighter &f) { return { float(det_cos(f.yaw)), 0, float(-det_sin(f.yaw)) }; }
	static V3 to_world2(const Fighter &f, V2 v) { return right(f) * v.x + fwd(f) * v.y; }
	static V3 to_world3(const Fighter &f, V3 v) { return right(f) * v.x + UP * v.y + fwd(f) * v.z; }
	static V2 stick(const Fighter &f) { return V2{ float(f.move_x), float(f.move_y) } / 127.0; }
	static bool airborne(const Fighter &f) { return f.pos.y > 0.0f || f.vel.y > 0.0f; }

	static bool consume(Fighter &f, int bit) {
		if (f.buffer[bit] > 0) {
			f.buffer[bit] = 0;
			return true;
		}
		return false;
	}

	static void set_ground_velocity(Fighter &f, V3 v) {
		f.vel.x = v.x;
		f.vel.z = v.z;
		f.driven = 1;
	}

	void enter(Fighter &f, int s) {
		int prev = f.state;
		f.state = s;
		f.state_frame = 0;
		if (prev == DASH && s != DASH) {
			f.dash_cooldown = int(t.dash_cooldown_frames);
		}
		if (prev != s || s == ATTACK || s == HITSTUN) {
			event();
		}
	}

	void set_health(Fighter &f, double v) {
		f.health = clampf(v, 0.0, t.max_health);
		event();
	}

	void face_toward(Fighter &f, int target, double max_step) {
		if (target < 0) {
			return;
		}
		V3 to = this->f[target].pos - f.pos;
		to.y = 0;
		if (double(to.length_squared()) < 0.0001) {
			return;
		}
		double diff = wrapf(det_atan2(-to.x, -to.z) - f.yaw, -PI, PI);
		f.yaw = wrapf(f.yaw + clampf(diff, -max_step, max_step), -PI, PI);
	}
	double turn_step() const { return deg_to_rad(t.turn_speed_deg) / t.tick_rate; }

	void feed_input(Fighter &f, const int32_t *in) {
		int held = in[2];
		int pressed = held & ~f.held;
		f.move_x = in[0];
		f.move_y = in[1];
		f.held = held;
		int keep = int(t.input_buffer_frames) + 1;
		for (int i = 0; i < BUFFER_SIZE; i++) {
			if (pressed & (1 << i)) {
				f.buffer[i] = keep;
			}
			f.held_frames[i] = held & (1 << i) ? f.held_frames[i] + 1 : 0;
		}
		if (in[3] != D_NONE) {
			f.dodge_buf_dir = in[3];
			f.dodge_buf_frames = keep;
		}
	}

	double distance_cost(double dist) const {
		return t.distance_weight * dist + t.far_weight * std::max(dist - t.far_range, 0.0);
	}

	int pick_auto(const Fighter &me, int current, V3 intent) const {
		V2 ahead = flat(fwd(me));
		bool has_intent = intent.x != 0 || intent.y != 0 || intent.z != 0;
		int best = -1;
		double best_score = -INFINITY, current_score = -INFINITY;
		for (int i = 0; i < count; i++) {
			const Fighter &c = f[i];
			if (c.team == me.team || c.state == KNOCKDOWN) {
				continue;
			}
			V2 d = flat(c.pos - me.pos);
			double dist = d.length();
			double s = -t.angle_weight * flat_angle(ahead, d) - distance_cost(dist);
			if (has_intent) {
				s -= t.intent_weight * flat_angle(flat(intent), d);
			}
			if (dist <= t.close_range) {
				s += t.close_bonus;
			}
			if (c.target == me.slot && c.state == ATTACK) {
				s += t.attacking_bonus;
			}
			if (c.slot == me.last_victim && me.since_hit_landed <= t.engaged_frames) {
				s += t.engaged_bonus;
			}
			if (c.slot == current) {
				current_score = s;
			}
			if (s > best_score) { // slots ascend, so a tie keeps the lower one
				best = c.slot;
				best_score = s;
			}
		}
		if (best != current && current_score > -INFINITY && best_score < current_score + t.hysteresis_margin) {
			return current;
		}
		return best;
	}

	void tick_targeting(Fighter &f) {
		if (f.retarget_timer > 0) {
			f.retarget_timer--;
		}
		if (f.state == DODGE || f.dodge_buf_frames > 0 || f.buffer[HEAVY] > 0) {
			return;
		}
		if (f.target < 0 || (f.retarget_timer == 0 && f.state != ATTACK)) {
			f.retarget_timer = int(t.retarget_check_frames);
			V2 m = stick(f);
			V3 intent = double(m.length()) < t.intent_stick_threshold ? ZERO : to_world2(f, m.normalized());
			int pick = pick_auto(f, f.target, intent);
			if (pick >= 0) {
				f.target = pick;
			}
		}
	}

	bool try_dodge(Fighter &f) {
		if (f.dodge_buf_frames <= 0 || f.dodge_buf_dir == D_NONE) {
			return false;
		}
		f.dodge_dir = f.dodge_buf_dir;
		f.dodge_buf_frames = 0;
		f.dodge_buf_dir = D_NONE;
		enter(f, DODGE);
		f.vel.x = 0;
		f.vel.z = 0;
		event();
		return true;
	}

	void start_move(Fighter &f, int index) {
		f.move = index;
		f.move_serial++;
		f.move_connected = 0;
		f.move_hit = 0;
		enter(f, ATTACK);
	}

	bool try_actions(Fighter &f, bool allow_guard) {
		if (try_dodge(f)) {
			return true;
		}
		if (consume(f, HEAVY)) {
			start_move(f, move_count - 1);
			return true;
		}
		if (consume(f, LIGHT)) {
			start_move(f, 0);
			return true;
		}
		if (consume(f, JUMP_BTN)) {
			enter(f, JUMP);
			f.vel = to_world2(f, stick(f)) * t.walk_speed;
			f.vel.y = float(t.jump_velocity);
			f.pos.y = float(std::max(double(f.pos.y), 0.001));
			return true;
		}
		if (f.dash_cooldown == 0 && consume(f, DASH_BTN)) {
			enter(f, DASH);
			return true;
		}
		if (allow_guard && f.held & (1 << GUARD_BTN)) {
			enter(f, GUARD);
			return true;
		}
		return false;
	}

	void tick_neutral(Fighter &f) {
		face_toward(f, f.target, turn_step());
		if (try_actions(f, true)) {
			return;
		}
		V2 m = stick(f);
		if (std::fabs(m.x) < float(CMP_EPSILON) && std::fabs(m.y) < float(CMP_EPSILON)) {
			if (f.state != IDLE) {
				enter(f, IDLE);
			}
			return;
		}
		if (f.state != WALK) {
			enter(f, WALK);
		}
		set_ground_velocity(f, to_world2(f, m) * t.walk_speed);
	}

	double dash_speed_at(int fr) const {
		if (fr <= 0) {
			return 0.0;
		}
		if (fr <= t.dash_startup_frames) {
			return t.dash_speed * fr / t.dash_startup_frames;
		}
		double lag_from = t.dash_startup_frames + t.dash_frames;
		if (fr <= lag_from) {
			return t.dash_speed;
		}
		if (fr > lag_from + t.dash_end_lag_frames) {
			return 0.0;
		}
		return t.dash_speed * (lag_from + t.dash_end_lag_frames - fr) / t.dash_end_lag_frames;
	}

	void tick_dash(Fighter &f) {
		face_toward(f, f.target, turn_step());
		if (try_dodge(f)) {
			return;
		}
		if (f.state_frame > t.dash_startup_frames + t.dash_frames + t.dash_end_lag_frames) {
			enter(f, IDLE);
			return;
		}
		set_ground_velocity(f, fwd(f) * dash_speed_at(f.state_frame));
	}

	static V3 hitbox_offset(const Move &m) { return { float(m.ox), float(m.oy), float(m.oz) }; }

	bool lunge_arrived(const Fighter &f, const Move &m) const {
		if (f.move_connected) {
			return true;
		}
		if (f.target < 0) {
			return false;
		}
		V3 d = this->f[f.target].pos - (f.pos + to_world3(f, hitbox_offset(m)));
		d.y = 0;
		return double(d.length()) <= t.body_radius + t.lunge_stop_reach;
	}

	void tick_attack(Fighter &f) {
		const Move &m = moves[f.move];
		int fr = f.state_frame;
		double track = m.track_frames < 0 ? m.startup - t.attack_track_lock_frames : m.track_frames;
		if (fr <= track) {
			face_toward(f, f.target, deg_to_rad(t.attack_track_turn_deg) / t.tick_rate);
		}
		if (fr >= m.lunge_start && fr < m.lunge_start + m.lunge_frames) {
			set_ground_velocity(f, lunge_arrived(f, m) ? ZERO : fwd(f) * m.lunge_speed);
		}
		if (fr >= m.cancel_start && fr <= m.cancel_end && (f.move_hit || m.cancel_requires_hit == 0.0)) {
			if (f.move + 1 < move_count - 1 && consume(f, LIGHT)) {
				start_move(f, f.move + 1);
				return;
			}
		}
		double total = m.startup + m.active + m.recovery;
		if (fr >= total - t.dodge_cancel_recovery_frames && try_dodge(f)) {
			return;
		}
		if (fr >= total) {
			enter(f, IDLE);
		}
	}

	void sway_step(Fighter &f, double step, bool to_right) {
		double sgn = to_right ? 1.0 : -1.0;
		if (f.target < 0) {
			f.pos = f.pos + right(f) * (step * sgn);
			return;
		}
		V3 c = this->f[f.target].pos;
		V3 off = f.pos - c;
		off.y = 0;
		double r = off.length();
		if (r < 0.1) {
			return;
		}
		double angle = sgn * step / r;
		double co = det_cos(angle), si = det_sin(angle);
		off = { float(co * off.x + si * off.z), off.y, float(co * off.z - si * off.x) };
		f.pos = { float(double(c.x) + double(off.x)), f.pos.y, float(double(c.z) + double(off.z)) };
		face_toward(f, f.target, PI);
	}

	void tick_dodge(Fighter &f) {
		int fr = f.state_frame;
		double total = t.duck_total_frames;
		if (f.dodge_dir == D_LEFT || f.dodge_dir == D_RIGHT) {
			total = t.sway_total_frames;
			if (fr <= t.sway_move_frames) {
				sway_step(f, t.sway_distance / t.sway_move_frames, f.dodge_dir == D_RIGHT);
			}
			set_ground_velocity(f, ZERO);
		} else if (f.dodge_dir == D_BACK) {
			total = t.backflip_total_frames;
			double speed = t.backflip_distance / (t.backflip_move_frames / t.tick_rate);
			set_ground_velocity(f, fr <= t.backflip_move_frames ? -fwd(f) * speed : ZERO);
		} else {
			set_ground_velocity(f, ZERO);
		}
		if (fr >= total) {
			enter(f, IDLE);
		}
	}

	bool dodge_invulnerable(const Fighter &f) const {
		double last = t.duck_invuln_frames;
		if (f.dodge_dir == D_LEFT || f.dodge_dir == D_RIGHT) {
			last = t.sway_invuln_frames;
		} else if (f.dodge_dir == D_BACK) {
			last = t.backflip_invuln_frames;
		}
		return f.state == DODGE && f.state_frame >= t.dodge_invuln_start && f.state_frame <= last;
	}

	void tick_knockdown(Fighter &f) {
		if (f.land_frame < 0 && !airborne(f)) {
			f.land_frame = f.state_frame;
		}
		if (f.land_frame >= 0 && f.state_frame - f.land_frame >= t.knockdown_frames) {
			enter(f, WAKEUP);
			f.invuln = int(t.wakeup_invuln_frames);
			event();
		}
	}

	void apply_motion(Fighter &f) {
		double dt = 1.0 / t.tick_rate;
		bool was_air = airborne(f);
		if (was_air) {
			bool falling_down = f.state == KNOCKDOWN && f.vel.y < 0.0f;
			f.vel.y = float(f.vel.y - (falling_down ? t.knockdown_fall_gravity : t.gravity) * dt);
		} else if (!f.driven) {
			float delta = float(t.ground_friction * dt);
			V2 h = { f.vel.x, f.vel.z };
			V2 vd = V2{ 0, 0 } - h;
			float len = vd.length();
			h = len <= delta || len < float(CMP_EPSILON) ? V2{ 0, 0 } : h + vd / len * delta;
			f.vel.x = h.x;
			f.vel.z = h.y;
		}
		f.pos = f.pos + f.vel * dt;
		if (f.pos.y <= 0.0f) {
			f.pos.y = 0;
			if (f.vel.y < 0.0f) {
				f.vel.y = 0;
			}
			if (was_air) {
				event();
				if (f.state == JUMP) {
					enter(f, IDLE);
				} else if (f.state == KNOCKDOWN) {
					f.vel.x *= 0.5f;
					f.vel.z *= 0.5f;
				}
			}
		}
	}

	void sim_tick(Fighter &f) {
		f.state_frame++;
		f.driven = 0;
		if (f.dash_cooldown > 0) {
			f.dash_cooldown--;
		}
		if (f.invuln > 0) {
			f.invuln--;
		}
		if (f.since_hit_landed < NEVER) {
			f.since_hit_landed++;
		}
		tick_targeting(f);
		bool guard_held = f.held & (1 << GUARD_BTN);
		switch (f.state) {
			case IDLE:
			case WALK: tick_neutral(f); break;
			case DASH: tick_dash(f); break;
			case JUMP: face_toward(f, f.target, turn_step()); break;
			case ATTACK: tick_attack(f); break;
			case DODGE: tick_dodge(f); break;
			case GUARD:
				face_toward(f, f.target, turn_step());
				if (!guard_held) {
					enter(f, IDLE);
				} else {
					try_actions(f, false);
				}
				break;
			case GUARD_STUN:
				if (f.state_frame >= f.state_len) {
					enter(f, guard_held ? GUARD : IDLE);
				}
				break;
			case HITSTUN:
				if (f.state_frame >= f.state_len && !airborne(f)) {
					enter(f, IDLE);
				}
				break;
			case KNOCKDOWN: tick_knockdown(f); break;
			case WAKEUP:
				face_toward(f, f.target, turn_step());
				if (f.state_frame >= t.wakeup_frames) {
					enter(f, IDLE);
				}
				break;
		}
		apply_motion(f);
		for (int &b : f.buffer) {
			b -= b > 0;
		}
		if (f.dodge_buf_frames > 0) {
			f.dodge_buf_frames--;
		}
	}

	void separate() {
		for (int i = 0; i < count; i++) {
			for (int j = i + 1; j < count; j++) {
				Fighter &a = f[i], &b = f[j];
				if (std::fabs(double(a.pos.y) - double(b.pos.y)) >= t.body_height) {
					continue;
				}
				V3 d = b.pos - a.pos;
				d.y = 0;
				double min_d = t.body_radius + t.body_radius;
				double dist = d.length();
				if (dist >= min_d) {
					continue;
				}
				V3 n = dist > 0.0001 ? d / dist : V3{ 1, 0, 0 };
				V3 push = n * ((min_d - dist) * 0.5);
				a.pos = a.pos - push;
				b.pos = b.pos + push;
			}
		}
	}

	Hurtbox hurtbox(const Fighter &f) const {
		if (f.state == KNOCKDOWN && f.land_frame >= 0) {
			return { false, ZERO, ZERO, 0 };
		}
		double h = t.body_height;
		if (f.state == DODGE && f.dodge_dir == D_FORWARD) {
			h = t.duck_height;
		} else if (f.state == KNOCKDOWN) {
			h = t.lying_height;
		}
		double r = t.body_radius;
		h = std::max(h, r * 2.0);
		return { true, f.pos + UP * r, f.pos + UP * (h - r), r };
	}

	bool is_facing(const Fighter &f, V3 from) const {
		V3 to = from - f.pos;
		to.y = 0;
		if (double(to.length_squared()) < 0.0001) {
			return true;
		}
		V3 a = fwd(f), b = to.normalized();
		return det_atan2(a.cross(b).length(), a.dot(b)) * (180.0 / PI) <= t.guard_half_angle_deg;
	}

	int receive_hit(Fighter &f, const Hitbox &hb) {
		f.last_attacker = hb.attacker;
		if (f.invuln > 0 || dodge_invulnerable(f) || !hurtbox(f).any) {
			return 0;
		}
		const Move &m = *hb.move;
		if ((f.state == GUARD || f.state == GUARD_STUN) && is_facing(f, hb.origin)) {
			double chip = m.damage * t.guard_chip_ratio;
			set_health(f, std::max(f.health - chip, std::min(f.health, t.chip_min_health)));
			V3 push = hb.world_knockback() * t.guard_pushback_ratio * t.knockback_taken_mult;
			enter(f, GUARD_STUN);
			f.state_len = int(m.guard_stun);
			f.vel.x = push.x;
			f.vel.z = push.z;
			event();
			return 2;
		}
		if (f.state != HITSTUN && f.state != KNOCKDOWN) {
			f.combo_hits_taken = 0;
		}
		double scaled = std::max(f.combo_hits_taken - t.combo_scaling_start_hit + 1, 0.0);
		double dmg = m.damage * std::max(1.0 - t.combo_scaling_step * scaled, t.combo_scaling_min);
		f.combo_hits_taken++;
		set_health(f, f.health - dmg);
		if (f.health <= 0.0) {
			set_health(f, t.max_health);
		}
		Fighter &by = this->f[hb.attacker];
		by.last_victim = f.slot;
		by.since_hit_landed = 0;
		V3 kb = hb.world_knockback() * t.knockback_taken_mult;
		if (m.knockdown != 0.0 || f.state == KNOCKDOWN || f.combo_hits_taken >= KNOCKDOWN_HITS) {
			enter(f, KNOCKDOWN);
			f.land_frame = -1;
			f.vel = { float(kb.x * t.juggle_knockback_mult), float(std::max(double(kb.y), t.juggle_pop_velocity)),
				float(kb.z * t.juggle_knockback_mult) };
			f.pos.y = float(std::max(double(f.pos.y), 0.001));
		} else {
			enter(f, HITSTUN);
			f.state_len = int(m.hitstun);
			f.vel = { kb.x, airborne(f) ? kb.y : 0.0f, kb.z };
		}
		event();
		return 1;
	}

	void resolve() {
		separate();
		for (int i = 0; i < count; i++) {
			double max_r = t.arena_radius - t.body_radius;
			V2 h = flat(f[i].pos);
			if (double(h.length()) > max_r) {
				h = h.normalized() * max_r;
				f[i].pos = { h.x, f[i].pos.y, h.y };
			}
		}
		Hitbox boxes[MAX_FIGHTERS];
		struct {
			int box, victim;
		} contacts[MAX_FIGHTERS * MAX_FIGHTERS];
		int box_count = 0, contact_count = 0;
		for (int i = 0; i < count; i++) {
			const Fighter &src = f[i];
			if (src.hitstop > 0 || src.state != ATTACK) {
				continue;
			}
			const Move &m = moves[src.move];
			if (src.state_frame < m.startup || src.state_frame >= m.startup + m.active) {
				continue;
			}
			Hitbox &hb = boxes[box_count];
			hb.attacker = i;
			hb.move = &m;
			hb.hit_id = src.move_serial * 256;
			hb.forward = fwd(src);
			hb.right = right(src);
			hb.a = src.pos + to_world3(src, hitbox_offset(m));
			hb.b = hb.a + hb.forward * m.length;
			hb.radius = m.radius;
			hb.origin = src.pos;
			for (int v = 0; v < count; v++) {
				const Fighter &victim = f[v];
				if (victim.team == src.team || (hb.hit_id == src.contact_id && src.contacted >> v & 1)) {
					continue;
				}
				Hurtbox hurt = hurtbox(victim);
				if (hurt.any && double(segment_distance(hb.a, hb.b, hurt.a, hurt.b)) <= hb.radius + hurt.r) {
					contacts[contact_count++] = { box_count, v };
				}
			}
			box_count++;
		}
		for (int i = 0; i < contact_count; i++) {
			const Hitbox &hb = boxes[contacts[i].box];
			Fighter &victim = f[contacts[i].victim];
			Fighter &by = f[hb.attacker];
			int outcome = receive_hit(victim, hb);
			if (outcome == 0) {
				continue;
			}
			if (hb.hit_id != by.contact_id) {
				by.contact_id = hb.hit_id;
				by.contacted = 0;
			}
			by.contacted |= 1 << victim.slot;
			by.move_connected = 1;
			if (outcome == 1) {
				by.move_hit = 1;
			}
			int stop = int(hb.move->hitstop);
			if (outcome == 2) {
				stop = std::min(stop, int(t.hitstop_light));
			}
			by.hitstop = std::max(by.hitstop, stop);
			victim.hitstop = std::max(victim.hitstop, stop);
		}
	}

	void step(const int32_t *inputs) {
		for (int i = 0; i < count; i++) {
			feed_input(f[i], inputs + i * 4);
		}
		for (int i = 0; i < count; i++) {
			if (f[i].hitstop > 0) {
				f[i].hitstop--;
			} else {
				sim_tick(f[i]);
			}
		}
		resolve();
	}
};

} // namespace

extern "C" {

void *cpp_create(const Tuning *t, const Move *moves, int32_t move_count, int32_t fighters, int32_t humans) {
	World *w = new World();
	w->t = *t;
	std::copy(moves, moves + move_count, w->moves);
	w->move_count = move_count;
	w->count = fighters;
	for (int i = 0; i < fighters; i++) {
		Fighter &f = w->f[i];
		f.slot = i;
		f.team = i < humans ? 0 : 1;
		f.pos = { float((i < humans ? i : i - humans) * 1.5), 0, f.team == 0 ? 2.0f : -2.0f };
		f.yaw = wrapf(f.team == 0 ? 0.0 : PI, -PI, PI);
		f.health = t->max_health;
		f.move = f.land_frame = f.last_attacker = f.last_victim = f.contact_id = f.target = -1;
		f.since_hit_landed = NEVER;
	}
	return w;
}

void cpp_destroy(void *w) {
	delete static_cast<World *>(w);
}

void cpp_step(void *w, const int32_t *inputs) {
	static_cast<World *>(w)->step(inputs);
}

void *cpp_state_ptr(void *w) {
	return static_cast<World *>(w)->f;
}

int32_t cpp_state_size(const void *w) {
	return int32_t(sizeof(Fighter)) * static_cast<const World *>(w)->count;
}

int32_t cpp_digest(const void *p, double *out) {
	const World *w = static_cast<const World *>(p);
	double *o = out;
	for (int i = 0; i < w->count; i++) {
		const Fighter &f = w->f[i];
		for (double v : { double(f.pos.x), double(f.pos.y), double(f.pos.z), double(f.vel.x), double(f.vel.y),
					 double(f.vel.z), f.yaw, f.health }) {
			*o++ = v;
		}
		for (int v : { f.state, f.state_frame, f.state_len, f.hitstop, f.driven, f.move, f.move_serial,
					 f.move_connected, f.move_hit, f.dodge_dir, f.dodge_buf_dir, f.dodge_buf_frames, f.invuln,
					 f.land_frame, f.since_hit_landed, f.dash_cooldown, f.retarget_timer, f.combo_hits_taken,
					 f.last_attacker, f.last_victim, f.contact_id, f.contacted, f.target }) {
			*o++ = v;
		}
		for (int b = 0; b < BUFFER_SIZE; b++) {
			*o++ = f.buffer[b];
			*o++ = f.held_frames[b];
		}
	}
	return int32_t(o - out);
}

int32_t cpp_events(const void *w) {
	return static_cast<const World *>(w)->events;
}

} // extern "C"
