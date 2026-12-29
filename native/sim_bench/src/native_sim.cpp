// GDExtension wrapper: NativeSim runs either native core (core.h) behind the
// same calls, so the benchmark compares languages, not bindings.
#include "core.h"

#include <gdextension_interface.h>
#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_float64_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

#include <cstring>
#include <vector>

using namespace godot;

namespace {
struct Core {
	decltype(&cpp_create) create;
	decltype(&cpp_destroy) destroy;
	decltype(&cpp_step) step;
	decltype(&cpp_state_ptr) state_ptr;
	decltype(&cpp_state_size) state_size;
	decltype(&cpp_digest) digest;
	decltype(&cpp_events) events;
};
#define CORE(P) Core{ P##create, P##destroy, P##step, P##state_ptr, P##state_size, P##digest, P##events }
} // namespace

class NativeSim : public RefCounted {
	GDCLASS(NativeSim, RefCounted)

	Core core{};
	void *world = nullptr;
	int fighters = 0;
	std::vector<uint8_t> ring; // snapshots of the last rollback()

protected:
	static void _bind_methods() {
		ClassDB::bind_static_method("NativeSim", D_METHOD("has_rust"), &NativeSim::has_rust);
		ClassDB::bind_method(D_METHOD("setup", "rust", "tuning", "moves", "fighters", "humans"), &NativeSim::setup);
		ClassDB::bind_method(D_METHOD("step", "stream", "tick"), &NativeSim::step);
		ClassDB::bind_method(D_METHOD("run", "stream", "from", "ticks"), &NativeSim::run);
		ClassDB::bind_method(D_METHOD("rollback", "snapshot", "stream", "from", "ticks"), &NativeSim::rollback);
		ClassDB::bind_method(D_METHOD("save_state"), &NativeSim::save_state);
		ClassDB::bind_method(D_METHOD("load_state", "snapshot"), &NativeSim::load_state);
		ClassDB::bind_method(D_METHOD("view"), &NativeSim::view);
		ClassDB::bind_method(D_METHOD("digest"), &NativeSim::digest);
		ClassDB::bind_method(D_METHOD("events"), &NativeSim::events);
	}

public:
	~NativeSim() {
		if (world) {
			core.destroy(world);
		}
	}

	static bool has_rust() {
#ifdef WITH_RUST
		return true;
#else
		return false;
#endif
	}

	bool setup(bool rust, const PackedFloat64Array &tuning, const PackedFloat64Array &moves, int p_fighters, int humans) {
		ERR_FAIL_COND_V(world, false);
		ERR_FAIL_COND_V(tuning.size() * sizeof(double) != sizeof(Tuning), false);
		const int row = sizeof(Move) / sizeof(double);
		ERR_FAIL_COND_V(moves.size() % row != 0 || moves.size() / row > 16, false);
		ERR_FAIL_COND_V(p_fighters < 1 || p_fighters > MAX_FIGHTERS, false);
		ERR_FAIL_COND_V(rust && !has_rust(), false);
		core = CORE(cpp_);
#ifdef WITH_RUST
		if (rust) {
			core = CORE(rs_);
		}
#endif
		fighters = p_fighters;
		world = core.create(reinterpret_cast<const Tuning *>(tuning.ptr()), reinterpret_cast<const Move *>(moves.ptr()),
				int(moves.size() / row), fighters, humans);
		return true;
	}

	void step(const PackedInt32Array &stream, int64_t tick) { run(stream, tick, 1); }

	void run(const PackedInt32Array &stream, int64_t from, int64_t ticks) {
		ERR_FAIL_COND(!world || from < 0 || (from + ticks) * fighters * 4 > stream.size());
		const int32_t *in = stream.ptr() + from * fighters * 4;
		for (int64_t i = 0; i < ticks; i++, in += fighters * 4) {
			core.step(world, in);
		}
	}

	// What RollbackDriver does on a late input: load, then step + snapshot
	// each tick, all in one call.
	void rollback(const PackedByteArray &snapshot, const PackedInt32Array &stream, int64_t from, int64_t ticks) {
		ERR_FAIL_COND(!world || from < 0 || (from + ticks) * fighters * 4 > stream.size());
		load_state(snapshot);
		const size_t size = core.state_size(world);
		ring.resize(size * ticks);
		const int32_t *in = stream.ptr() + from * fighters * 4;
		for (int64_t i = 0; i < ticks; i++, in += fighters * 4) {
			std::memcpy(ring.data() + i * size, core.state_ptr(world), size);
			core.step(world, in);
		}
	}

	PackedByteArray save_state() const {
		PackedByteArray out;
		ERR_FAIL_COND_V(!world, out);
		out.resize(core.state_size(world));
		std::memcpy(out.ptrw(), core.state_ptr(world), out.size());
		return out;
	}

	void load_state(const PackedByteArray &snapshot) {
		ERR_FAIL_COND(!world || snapshot.size() != core.state_size(world));
		std::memcpy(core.state_ptr(world), snapshot.ptr(), snapshot.size());
	}

	// What presentation would read each frame: x, y, z, yaw, state,
	// state_frame, health per fighter.
	PackedFloat32Array view() const {
		PackedFloat32Array out;
		ERR_FAIL_COND_V(!world, out);
		double d[DIGEST_PER_FIGHTER * MAX_FIGHTERS];
		core.digest(world, d);
		out.resize(fighters * 7);
		float *o = out.ptrw();
		for (int i = 0; i < fighters; i++) {
			const double *f = d + i * DIGEST_PER_FIGHTER;
			for (int k : { 0, 1, 2, 6, 8, 9, 7 }) {
				*o++ = float(f[k]);
			}
		}
		return out;
	}

	PackedFloat64Array digest() const {
		PackedFloat64Array out;
		ERR_FAIL_COND_V(!world, out);
		out.resize(fighters * DIGEST_PER_FIGHTER);
		core.digest(world, out.ptrw());
		return out;
	}

	int events() const { return world ? core.events(world) : 0; }
};

static void initialize(ModuleInitializationLevel level) {
	if (level == MODULE_INITIALIZATION_LEVEL_SCENE) {
		GDREGISTER_CLASS(NativeSim);
	}
}
static void terminate(ModuleInitializationLevel) {}

extern "C" GDExtensionBool GDE_EXPORT sim_bench_init(GDExtensionInterfaceGetProcAddress get_proc,
		GDExtensionClassLibraryPtr library, GDExtensionInitialization *out) {
	GDExtensionBinding::InitObject init(get_proc, library, out);
	init.register_initializer(initialize);
	init.register_terminator(terminate);
	init.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return init.init();
}
