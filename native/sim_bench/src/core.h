// C interface both native cores implement (core.cpp as cpp_*, rust/src/lib.rs
// as rs_*), so the GDExtension wrapper and the benchmark treat them alike.
// Behaviour = tools/native_sim/slice_fighter.gd + slice_world.gd, bit for bit.
#pragma once
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Field order = TUNING_KEYS in tools/native_sim/bench.gd; all float64.
typedef struct Tuning {
	double max_health, walk_speed, dash_speed, dash_startup_frames, dash_frames, dash_end_lag_frames,
			dash_cooldown_frames, jump_velocity, gravity, knockdown_fall_gravity, body_radius, body_height,
			duck_height, lying_height, turn_speed_deg, attack_track_turn_deg, attack_track_lock_frames,
			lunge_stop_reach, ground_friction, dodge_invuln_start, duck_total_frames, duck_invuln_frames,
			sway_distance, sway_move_frames, sway_total_frames, sway_invuln_frames, backflip_distance,
			backflip_move_frames, backflip_total_frames, backflip_invuln_frames, dodge_cancel_recovery_frames,
			knockdown_frames, wakeup_frames, wakeup_invuln_frames, guard_half_angle_deg, guard_pushback_ratio,
			guard_chip_ratio, chip_min_health, knockback_taken_mult, combo_scaling_start_hit, combo_scaling_step,
			combo_scaling_min, juggle_knockback_mult, juggle_pop_velocity, hitstop_light;
	// TargetingTuning
	double angle_weight, distance_weight, far_range, far_weight, close_range, close_bonus, attacking_bonus,
			engaged_bonus, engaged_frames, intent_stick_threshold, intent_weight, hysteresis_margin,
			retarget_check_frames;
	// InputTuning, MatchTuning
	double input_buffer_frames, tick_rate, arena_radius;
} Tuning;

// Field order = _move_row() in tools/native_sim/bench.gd.
typedef struct Move {
	double startup, active, recovery, damage, hitstun, guard_stun, kx, ky, kz, knockdown, hitstop, ox, oy, oz,
			radius, length, lunge_speed, lunge_start, lunge_frames, track_frames, cancel_start, cancel_end,
			cancel_requires_hit;
} Move;

// `P` = cpp_ or rs_. The state is one flat block: a snapshot is a memcpy of
// state_size bytes from / to state_ptr.
#define SIM_CORE_API(P) \
	void *P##create(const Tuning *t, const Move *moves, int32_t move_count, int32_t fighters, int32_t humans); \
	void P##destroy(void *w); \
	void P##step(void *w, const int32_t *inputs); /* fighters x (move_x, move_y, held, dodge) */ \
	void *P##state_ptr(void *w); \
	int32_t P##state_size(const void *w); \
	int32_t P##digest(const void *w, double *out); /* returns the count, 55 per fighter */ \
	int32_t P##events(const void *w); /* events emitted since create */

SIM_CORE_API(cpp_)
SIM_CORE_API(rs_)

#define DIGEST_PER_FIGHTER 55
#define MAX_FIGHTERS 16

#ifdef __cplusplus
}
#endif
