# Native-core benchmark extension (tools/native_sim/bench.gd). Use build.sh.
cmake_minimum_required(VERSION 3.17)
project(sim_bench CXX)

set(GODOT_CPP_DIR "" CACHE PATH "godot-cpp checkout (10.x)")
set(RUST_LIB "" CACHE FILEPATH "libsim_core.a from rust/ (empty: C++ only)")
set(GODOTCPP_TARGET "template_release" CACHE STRING "")
set(GODOTCPP_API_VERSION "4.3" CACHE STRING "")
add_subdirectory(${GODOT_CPP_DIR} godot-cpp EXCLUDE_FROM_ALL)

add_library(sim_bench SHARED src/core.cpp src/native_sim.cpp)
# No fused multiply-add, no fast math: every peer must get the same bits.
set_source_files_properties(src/core.cpp PROPERTIES COMPILE_OPTIONS "-O3;-ffp-contract=off;-Wall;-Wextra")
target_link_libraries(sim_bench PRIVATE godot-cpp)
if(RUST_LIB)
    target_compile_definitions(sim_bench PRIVATE WITH_RUST)
    target_link_libraries(sim_bench PRIVATE ${RUST_LIB})
    if(NOT EMSCRIPTEN)
        target_link_libraries(sim_bench PRIVATE pthread dl)
    endif()
endif()
if(EMSCRIPTEN)
    set_target_properties(sim_bench PROPERTIES SUFFIX ".wasm")
endif()
# Same visibility as godot-cpp: an inline function hidden there and exported
# here loses its table slot in a WASM side module, and calls to it trap.
set_target_properties(sim_bench PROPERTIES
    CXX_VISIBILITY_PRESET hidden
    VISIBILITY_INLINES_HIDDEN ON
    CXX_STANDARD 17
    PREFIX "lib"
    OUTPUT_NAME "sim_bench"
    LIBRARY_OUTPUT_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}/bin"
)
