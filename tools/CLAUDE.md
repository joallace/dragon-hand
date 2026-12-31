# tools/

Run every tool through `timeout` with the Godot binary from the root
CLAUDE.md (`godot` below).

**Screenshots: `tools/offscreen.sh [-s WxH] [-t secs] [-c] [-m] <tool>
[key=value...]`** runs any tool below marked "needs a window" on the real GPU
in a private virtual KWin: no window on the user's desktop, no hang when one
is covered, own `user://`, no sound or real pads, several at once (each its own `out=`). It prints
the new images (default `builds/shots/<tool>/`) and fails on a script error,
a timeout or no image. `-s 648x1400` = a phone's window, `-c` =
Compatibility (web) renderer, `-m` = one contact sheet (`sheet.png`) to look
at instead of every image. A throwaway scene works too (`tools/offscreen.sh
res://tests/_tmp/shot.tscn`, saving to its `out=`). Linux with KWin only.
If KWin aborts (no image, "X connection broken"), run it with
`KWIN_COMPOSE=Q` (software compositing; the game still draws on the GPU).
Not for timing (`frame_probe`): the virtual screen isn't real pacing.

`tools/boss_fight.tscn`: play straight against the final boss (or
`boss=<general>`) in a window, no minions, no story run: `godot
res://tools/boss_fight.tscn -- [form=1|2|3 char=brawler level=7 pad=0|1]`.

`tools/matchup_sim.tscn`: headless roster balance: CPU vs CPU rounds for every
character pairing, sides swapped. `godot --headless res://tools/matchup_sim.tscn
-- runs=24 levels=2,4,6,7 [seed=1 only=titan]`; a pairing needs ~50 rounds to
get below ~10 points of noise (compare the mirror matches), and the CPU
doesn't play to a character's strengths, so low levels undersell Sprite.
`ids=generals|all|<id>,<id>` picks the fighters (one pair per process runs
in parallel), `boss=1` full boss stats, `mirrors=0`; `boss.<prop>=<n>`,
`<character>.<stat>=<n>`, `cpu.<general>.<prop>=<weak>:<strong>` try a
number without editing data.

`tools/hit_rate_probe.tscn`: can a player land this character's attacks on
the CPU: a scripted attacker (no reads) starts one string / heavy / throw up
close, many times over; share hit, blocked, nothing, perfect dodged, damage
dealt / taken. `godot --headless res://tools/hit_rate_probe.tscn --
chars=titan,brawler [foes= level=7 runs=20 only=string,heavy gap=1.9]`,
~45 s per character. Past ~3 m Y is a ki blast, not a heavy.

`tools/special_damage.tscn`: what each special really does to a standing
victim at 1.3-8 m (multi-hits, holds, rings, knockdowns included, which the
frame data sheet can't add up): `godot --headless
res://tools/special_damage.tscn -- [chars=dragon_zoner,titan moves=1
only=ultimate]`, seconds per character.

`tools/cpu_probe.tscn`: how CPU vs CPU rounds are won, for one pairing per
level: damage share by move, landed / blocked hits, every fighter event per
round, state share, and openings left alone (opponent charging, moves
started at a floored opponent, which has no hurtbox). `godot --headless
res://tools/cpu_probe.tscn -- runs=3 levels=3,7 a=brawler b=titan`; slow
(~2 min per match).

`tools/frame_data_sheet.tscn`: frame data on paper for every move (startup,
active, recovery, advantage on hit / guard / push-off, damage % of health,
push, guard results, cancels), from MoveData + each character's tuning:
`godot --headless res://tools/frame_data_sheet.tscn -- [char=brawler
format=md|csv out=<file>]`; `tests/frame_data_test` holds the advantage
formula to the sim.

`tools/coop_sim.tscn`: headless CPU-only co-op batches (offscreen rule off vs
on; clear rate, hits from outside the view cone, token leaks). Run with
`godot --headless res://tools/coop_sim.tscn -- runs=12 enemies=4
coop.melee_tokens_per_player=1` (any `coop.<prop>=<n>` overrides tuning).
`story=<stage> level=<n> seconds=420` plays that story stage
(`StoryRun.stage_config`: its waves, general, levels) with `humans=` CPU
stand-ins for the party (slow: one run per process, `seed=` apart): clear rate, stage length, when the general came in, health
left; `story.<prop>=<n>` overrides `Tuning.story`; `general=<id>` (e.g. `dragon_bulwark`) swaps in that general for the
drawn one. The stand-in plays crowds worse than a person (bounds, not targets).

`tools/net_bench.tscn`: headless rollback cost bench (`docs/SPEC_online.md` §12).
CPU-only match, then mean/p50/p95/max of `step`, `save_state`, `load_state`,
snapshot `var_to_bytes`+hash and an N-tick rollback, the per-frame budget
estimate vs 8 ms, a determinism check (OK/MISMATCH, non-zero exit on
mismatch) and a `NET_BENCH ...` summary line; then (unless `driver=0`)
the same match through real `RollbackDriver`s over a `LoopbackNetwork`
(one peer per human, `latency= jitter= loss= delay=`), timing each peer's
`advance()` per rollback depth ("Full (driver)" = p95 of full-depth
rollback frames) and a `NET_BENCH_DRIVER ...` line. `godot --headless
res://tools/net_bench.tscn -- humans=2 enemies=6 [mode=coop|versus ticks=1800
warmup=600 rollback=8 seed=7 coop.field_cap=10]`; the field is humans +
enemies, clamped by `coop.field_cap`. Record results in `docs/SPEC_online.md` §12.1.

`tools/native_sim/`: a slice of the sim in GDScript, C++ and Rust, checked bit
for bit and timed (`bench.tscn`, after `native/sim_bench/build.sh`), and
`profile.tscn`, where `step()`, the CPU brains and snapshots spend their time
(net_bench's args; in Chrome `tools/web_tools.sh tool=profile`). bench in Chrome: `native/sim_bench/build.sh web`, then
`tools/native_sim/web_bench.sh`. Results and verdict: `docs/native_sim_bench.md`.

`tools/frame_probe.tscn`: presentation hitch probe on the real match scene
(what a player sees; the headless benches only time the sim). `mode=fight`
(CPU vs CPU: frame spikes tagged with that frame's events, pipeline compiles
after warm-up), `mode=events` (each VFX/SFX suspect fired alone: call cost +
next frame), `mode=bench` (per-call cost of nodes, materials, tweens, audio),
`mode=load` (`tools/load_probe.gd`: main menu, lobby, each character's first
show, the loading curtain by row with each slow frame's shader group, the
first match frames; `arena= chars= shadows=0|1|2 warm=0 coop=1`;
`rematch=N`: then N times results screen -> Rematch through the curtain;
`next=<id>,...`: then a match on each of those stages, a later stage of
the session),
`mode=crowd` (story's waiting fighters: script, draw calls, build cost),
`mode=stages` (script cost of every stage's build parts, `part_ms=`, and
what each stage draws: triangles, biggest meshes, distinct shaders),
`mode=settings` (`tools/settings_probe.gd`: each render setting's frame
cost in a running match, twice over; for phones: `?mode=settings`).
`HEADLESS=1 tools/web_probe.sh mode=load` runs the web build in headless
Chrome on the real GPU (ANGLE GL; it needs an X display even headless:
without one, `ANGLE=vulkan`). Compile times vary a lot run to run: repeat
(3+) before comparing.
Desktop: `godot res://tools/frame_probe.tscn -- mode=fight frames=2400`
(rendered = real pacing; `--headless --fixed-fps 60` = CPU only). Web, where
GDScript is several times slower (WASM, single thread): `tools/web_probe.sh
mode=events` exports the "Web Probe" preset (feature tag `web_probe` makes
the probe the main scene) to `builds/web-probe/`, serves it on
https://localhost:8443 and runs it in Chrome on $DISPLAY; on another device,
open `https://<host>:8443/?mode=fight` and read FRAME_PROBE lines in the
console. Web costs to remember: `Resource.duplicate()` on a material ~0.3 ms,
`Sfx.play` ~0.6-2 ms, a new node/material/tween ~0.02-0.04 ms each, so
per-hit effects are pooled (`VfxManager`, `FxMaterials`). Measured costs,
fixes done and open web/mobile optimizations: `docs/web_performance.md`.

`tools/web_shader_prewarm.py record` rewrites the list of shaders the web
page compiles while it downloads (`addons/web_shader_prewarm`); run it after
changing a shader or the engine (the web export warns when it is stale;
stale is slower, not broken). `... check [mbps=20 prewarm=0 arena=<id>]`
measures a first visit with empty caches; `CHROME=firefox` works.
`story=1` adds story mode's screens to `mode=load`.

`tools/gait_probe.tscn`: headless: how natural the walking legs stay (leg
clearance, knee direction, reach, hovering; worst case and share of bad
frames) over every direction, direction swaps, taps and turning walks:
`godot --headless res://tools/gait_probe.tscn -- char=brawler
[only=steady|swap|tap|turn by=case trace="<case>" anim.<prop>=<n>]` (~5-10 s a
group; run groups in parallel). Compare before / after a gait change.

Animation tools (rules in `gameplay/CLAUDE.md`): `tools/pose_fit.tscn`
(headless: floor offset + hitbox contact per pose; `mode=fit` solves a limb
onto a move's hitbox) and `tools/pose_sheet.tscn` (needs a window: pose
strips as PNG; `track=<StateTracks key> char=<id>` for a taunt / victory /
defeat; `dist=1.4` fits the tall generals; `-- char=titan walk=forward|back|right|left|back_right|... view=side|front
[speed=0.5 turn=240]` draws one walk cycle at (a share of) the character's
walk speed, turning that many deg/s). Check by eye with
`tools/anim_viewer.tscn` (needs a window: pick a character and play its
taunt / victory / defeat / state tracks / walk (each way, slow, start /
stop; switching walks plays the turn; turns in place: `anim="walk:turn
left"`; the dash: `anim=walk:dash`, `frame=` plays it up to that frame) /
moves on its own body and frame
data through the match springs, hitbox shown; keys listed on screen;
`-- char= anim= frame= shot=<png>` for a screenshot, `anim="walk:side
right"`). `tools/dodge_sheet.tscn` (needs a window) has a real fighter in a
match dodge once and writes `<char>_<dodge>_<view>_grid.png` (every
`every` frames) and `_trail.png` (onion skin), and prints per frame the sim's
and the drawn hips' travel, hip height, turn and the lowest point / each
boot's height: `-- dodge=back|left|right|forward char= out=<dir> view=side|front
every=2 frames= smoothing=0|1 from=lying` (window size from `user://video.cfg`: isolate
it with an `XDG_DATA_HOME` of your own). `tools/strike_sheet.tscn` (needs a
window): the same grid for an attack with its lunge, camera alongside, to
see the legs step (`-- case=jabs|heavy|walk|dash char= gap= out=<dir>`;
`case=smash aim=neutral|forward|back|left|right view=side|front`: a held smash;
`case=lasso [miss=1]`: the Grappler's Belt lasso; `case=deflect`: two ki
blasts batted away by a timed guard; `case=throw [move=<id> back=1 phase=1
jump=1]`: a throw or hold with its victim, from a fixed view; `case=move move=<id> view=foe`: any
move, bosses' too, seen over the victim's shoulder).

`tools/vfx_preview.tscn`: effects side by side (needs a window: `-- out=<dir>
cam=side only=aura,blast,beam,charge2,fx,fall [p1=<character id>]`; `p1=dragon_zoner`
shows fire ki and the breath, a general plays in the P1 slot colour).
`pose_sheet` and `anim_viewer` take the story generals too (`char=dragon_clawer`:
the claw slashes). In the WebGL build:
`HEADLESS=0 tools/web_tools.sh tool=vfx` (shots land in
`builds/web-tools/shots`; it runs with `--fixed-fps 60`, as screenshots stall
the browser). `tools/shader_probe.tscn`: one green cell per shader feature
the effects use (red / missing = broken on that renderer); the
`instance uniform` cells fail on web on purpose, the effects don't use them
(`HEADLESS=0 tools/web_tools.sh tool=shader_probe`, or desktop `-- out=<dir>`;
`pad= late=1 hide=1 swap=1 objs=aura,blast,motes`).

`tools/arena_preview.tscn`: screenshots a stage from fixed spots, or a CPU
match on it with `match=1` (needs a window; add `--rendering-method
gl_compatibility` for the web renderer): `godot res://tools/arena_preview.tscn
--resolution 1280x720 -- arena=beach_bar radius=18 out=<dir>`; light checks
(not saved): `shadows=0|1|2 tonemap=<n> sun=<x> ambient=<x>`.
`tools/compat_light_fit.tscn` fits each stage's Compatibility light
correction (ArenaTuning `compat_shadowed` / `compat_unshadowed`) to Forward+:
`godot res://tools/compat_light_fit.tscn --resolution 1280x720 -- mode=ref
out=<dir>`, then the same with `--rendering-method gl_compatibility` and
`mode=fit [only=<id>]` (~4 min for all stages); copy the printed
`COMPAT_FIT` vectors into `data/tuning/arena*.tres` by hand.
`tools/stage_thumbnails.tscn` renders the picker's thumbnails
(`assets/ui/stages/<id>.webp`, from `Arena.preview_shot()`; needs a window):
`-- [only=<id> out=<dir>]`, then `--import`.
`tools/character_portraits.tscn` renders the lobby's character portraits
the same way (`assets/ui/portraits/<id>.webp`, head and shoulders of a
preview FighterVisual, transparent; needs a window): `-- [only=<id>
out=<dir>]`, then `--import`. A new picture (either kind) is imported
lossless, several times its size in the web download: run `godot --headless
--script res://tools/generate_picture_imports.gd`, then `--import` again
(`tests/load_hitches_test` checks). `tools/boss_shot.tscn` renders the final boss's model before he is in the
roster: turnaround, close-ups, his sword, next to the generals (needs a
window): `-- out=<dir> [only=front,lineup]`. `tools/lobby_shot.tscn` screenshots the lobby
(needs a window): `-- out=<dir> [only=versus2,versus4,coop,options]`;
`tools/results_shot.tscn` the results screen per outcome at a few moments
of the victory / defeat animations (needs a window): `-- out=<dir>
[only=versus,ffa,teams,draw,coop,wipe,online_coop at=0.5,1.4,3.5]`;
`tools/story_shot.tscn` a story stage's fighters waiting ringside, a wave
leaping in, the general's entrance and its fixed bar (needs a window):
`-- out=<dir> [arena=beach_bar players=2 general=dragon_warden seed=21
stage=0 only=crowd,wave,entrance,fight]`; `arena=dragon_hq stage=4
only=blade,golden[,kneel] [at=middle]` = the final boss's changes, shots
named by frame, and his last form (on a CPU renderer: `offscreen.sh -c -s
640x360` with `ENGINE_ARGS="--fixed-fps 10"`, one change per run); `only=bench` = the waiting crowd
from its own cameras, through its reactions (`react=cheer,roar,groan,welcome,wave_lost`),
and the seated wave getting up (`steps=9` shots, 0 = none);
`tools/touch_shot.tscn` the touch screen controls and menus by touch, in a
pretend browser (needs a window): a match with a touch player (stick
pushed, a finger slid Guard -> Light), upright deck / overlay, Heavy
reading Blast, the lobby joined by tap (and ready), How to Play, the menu,
the settings: `-- out=<dir>
[only=match,deck,overlay,blast,lobby,lobby_ready,how_to,menu,settings]`;
`canvas=648x1400` renders each screen offscreen on a phone's upright
canvas (true phone heights don't fit the monitor; the window's own size
otherwise, from `user://video.cfg`: isolate it with an `XDG_DATA_HOME` of
your own).
`tools/menu_shot.tscn` the main menu / settings / controls / join online
screens, story's new-run fighter select (`story_select`), the story
world map mid-run (`story`, the globe) and its shop (`story_shop`) and the web controller setup's
views on a made-up pad (`pad_setup_pick|capture|test`; needs a window):
`-- out=<dir> [only=main_menu,settings]` (in a desktop window it can stop
drawing and hang at the capture: use `offscreen.sh`);
`tests/ui_layout_test` checks the fit headless. These three and
`arena_preview` take `pixel=<n>` (the pixel look, UI included, for that run
only: `user://video.cfg` is shared, so pass `pixel=1` for the smooth look).

`tools/generate_story_globe.tscn` (headless, ~15 s) bakes the story globe's
map (`assets/ui/story/globe_map.png`: coast distance, relief, climate) from
`StoryGlobeLand` and its own ridge / climate tables; rerun it, then
`--import`, after changing those or moving a stop of the world map
(`story_map_test` fails on a stale one).

`tools/music_render.tscn`: renders a Strudel song offline to a WAV (`-- song=
res://data/music/demo.strudel seconds=30 out=<file.wav>`, prints peak/RMS/
voices and the slowest scheduling pass; `solo=2,3` / `mute=1` by `$:`
block, `events=<json>` the notes), or plays it through the `Music` autoload
with `live=1` (no `--headless` to hear it); `state=danger:1,health_min:0.2`
renders it in a fixed game state, `story=res://tools/music/match_story.json`
through a scripted match (moments at fixed times as heard, the state pushed
the way `Music` does, take-backs included; `marks=<json>` writes the
moments + a level envelope for the listening page). The tests check
signals, not how it sounds.

`tools/music_moments_probe.tscn`: how often each music moment happens in
CPU vs CPU matches, through the real MatchMusic (fight length, events per
round, share of fight time each cue is on and how often it flips, how
long before the round's end danger comes on): `-- runs=4 level=7
a=brawler b=brawler rounds=2`, a few minutes per run. What a song reacts
to should be rare and big (docs/music_hooks.md).

`tools/music/`: the music pipeline (docs/music/pipeline.md). `pipeline.sh
<song> <take>` renders ours + a rustel reference, runs `analyze.py`
(loudness, bands, key, arc, Essentia moods/styles, spectrogram PNGs),
`harmony.py` (strong-beat clashes), `ABLATE=1` `ablate.py` (mood without
each layer) and `preview.py` (listening page in `builds/music_preview/`).
Python runs in a venv outside the repo (`setup.sh` once, `py` to run).

`tools/replay_hash.tscn`: `-- replay=<file>` plays a replay headless, prints
`<tick> <hash>` per checkpoint, exits 1 on a mismatch (cross-OS determinism
check); `-- record=<file> seed=<n> mode=versus|coop ticks=<n>` records a
CPU-only match.

`tools/music_check.tscn`: the platform's music engine end to end in real
time (loads, bad/hanging songs, halt, the autoload reaching the audio
output); desktop headless, or in a browser via `tools/web_tools.sh
tool=music` (`CHROME=chromium|firefox`).

`tools/pad_probe.tscn`: how the game reads each gamepad (engine guid, name,
pressed buttons, axes; on web the layout source and key from `WebGamepads`,
the controller setup's step), one `PAD_PROBE state` line per change:
`tools/web_tools.sh tool=pads seconds=60 [setup=1]` (`CHROME=chromium` or
`firefox`). `tools/virtual_pad.py <browser log> setup|plain` (python-evdev,
needs write access to /dev/uinput) plays a uinput clone of the 8BitDo
Ultimate 2 over Bluetooth into it: Chromium on Linux numbers it like
Windows does (the reported bug), so it walks the whole setup. Never run it
while headless tests run: they see real pads.

`tools/stage_shots.tscn`: every stage from three fixed views (its
thumbnail spot, the ground from above, the scenery from the ring), to
diff a rendering change: `tools/web_tools.sh tool=stages [only=giza,...]`
in WebGL (SwiftShader, headless, no display; PNGs in
`builds/web-tools/shots`, `SHOTS=<dir>`; deterministic run to run), or
desktop `-- out=<dir>` (needs a window).

`tools/web_tools.sh tool=replay|bench|net_peer|music|vfx|shader_probe|pads|stages ...`
(`DEBUG=1` debug export, `ENGINE_ARGS=` engine flags) runs a tool in the WASM
build in headless Chrome and prints its console lines; `tools/crossplay_e2e.sh`
plays desktop <-> browser WebRTC matches through the real signaling server and
compares confirmed hashes (docs/web_online.md "Cross-play end-to-end check").

Reference-game scripts: `tools/reference/CLAUDE.md`.
