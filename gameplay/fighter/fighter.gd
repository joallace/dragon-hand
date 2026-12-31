class_name Fighter
extends CombatEntity
## A playable fighter: deterministic 60 Hz state machine driven by InputFrames.
##
## PUBLIC CONTRACT (used by MatchDirector, CombatSystem, cameras, HUD) — keep
## these names/signatures stable:
##
##   vars:    slot: int, team: int, target: Fighter (may be null),
##            health: float, ki: float,
##            combo_hits: int, def: CharacterDef, tuning: FighterTuning
##   signals: health_changed(value: float, max_value: float)
##            ki_changed(value: float, max_value: float)
##            combo_changed(hits: int)          # hits landed BY this fighter
##            state_changed(state_name: StringName)
##            event(kind: StringName, data: Dictionary)
##   funcs:   feed_input(frame: InputFrame), sim_tick(tick: int),
##            reset_for_round(xform: Transform3D), set_control_enabled(bool),
##            is_ko() -> bool, health_ratio() -> float,
##            save_state() -> Dictionary, load_state(Dictionary)
##   added:   ki_max() -> float, ki_bars_full() -> int,
##            current_state_name() -> StringName, is_invulnerable() -> bool,
##            is_vanished() -> bool, is_airborne() -> bool,
##            current_move() -> MoveData, current_pose() -> StringName,
##            state_frame() -> int, attack_phase() -> int,
##            dodge_direction() -> int, duck_variant() -> int, tint() -> Color,
##            guard_pose() -> MoveData.Height, in_vanish_battle() -> bool,
##            charge_ratio() -> float, is_charging_strike() -> bool,
##            move_opens_string() -> bool, guard_vanish_window() -> int,
##            frames_since_guard_press() -> int, dodge_kind() -> DodgeKind,
##            lying_frames() -> int, is_guard_crashed() -> bool,
##            hitstop_left() -> int (SimEntity; frames frozen by hit impact),
##            is_targetable() -> bool, best_target() -> Fighter,
##            retarget_auto(), is_target_locked() -> bool,
##            is_downed() -> bool, is_out() -> bool, revive_progress() -> float,
##            bleed_out_ratio() -> float, revive_now(health_ratio: float),
##            times_downed() -> int, bleed_out_limit() -> int,
##            revived_health_ratio() -> float,
##            reviving_slot() -> int, restore(health_ratio: float, ki_amount: float),
##            set_start_health(health_ratio: float) (story stage start),
##            is_gaining_ki() -> bool, is_regenerating_ki() -> bool,
##            charge_lag_left() -> int,
##            can_dash() -> bool, can_air_smash() -> bool,
##            incoming_air_smash() -> Fighter, air_smash_hits_in() -> int,
##            dash_cooldown_left() -> int, dash_phase() -> int,
##            dash_speed_at(f) -> float, dash_distance(frames) -> float,
##            dash_travel_distance() -> float, dash_frames_to_cover(dist) -> int,
##            is_free_roaming() -> bool, soft_target() -> Fighter,
##            aim_target() -> Fighter, walk_direction() -> Vector2,
##            target_hold_frames() -> int
##
## `event` kinds (payload keys; every payload also has "slot" = emitter slot):
##   &"hit"            {attacker_slot, damage, position, heavy, blocked, combo,
##                     guard_result: MoveData.GuardResult or -1 unblocked}
##                     (emitted by the VICTIM)
##   &"perfect_dodge"  {attacker_slot, dodge: StringName, position}
##   &"dodge"          {dodge: StringName, kind: StringName} (dodge started;
##                     kind &"dodge" | &"air_tech" | &"roll")
##   &"guard_break"    {position}                     (guard crash: ki emptied
##                                                     by a ki guard, or a
##                                                     full-charge smash)
##   &"push_off"       {attacker_slot, position, stop: bool} (defender's
##                                                     guard repelled the hit)
##   &"counter_guard"  {attacker_slot, position}      (counter stance caught
##                                                     a hit; counter fires)
##   &"throw"          {target_slot, position}        (grab connected; thrower)
##   &"throw_break"    {attacker_slot, position}      (victim broke the grab)
##   &"taunt"          {}                             (taunt started)
##   &"taunt_done"     {ki}                           (taunt finished, ki paid)
##   &"ground_bounce"  {position}                     (bounced off the floor)
##   &"land"           {position, body: bool}         (came down from the air:
##                                                     on its feet, or body =
##                                                     knocked down / KO'd /
##                                                     downed, lying flat; a
##                                                     slam's bounce is
##                                                     ground_bounce instead)
##   &"dodge_land"     {position}                     (backflip's hop touched
##                                                     down; not airborne in
##                                                     the sim, so no &"land")
##   &"stagger"        {position}                   (perfect-ducked attacker,
##                                                     or stunned by a charge strike)
##   &"charge_start"   {button}                       (held LIGHT/HEAVY -> charge strike)
##   &"charge_release" {ratio, dir}                   (charge strike fires, 0..1;
##                     dir &"neutral"|&"forward"|&"back"|&"left"|&"right")
##   &"teleport"       {target_slot, position}        (offensive vanish start;
##                                                     an air smash hijack
##                                                     adds hijack: true)
##   &"vanish"         {exchange, escape: true, position} (vanish escape/battle)
##   &"vanish_battle_end" {exchanges, winner_slot}  (winner -1 = broken off)
##   &"lock_broken"    {partner_slot, by_slot, kind: &"throw"|&"vanish_battle"}
##                     (a third party hit this fighter mid-throw / mid vanish
##                     battle; both are freed. Emitted by the hit fighter)
##   &"entry"          {position}                     (spawned enemy appearing;
##                                                     ENTERING starts)
##   &"reappear"       {position}                     (end of any vanish)
##   &"ki_blast"       {position}
##   &"super_start"    {kind: &"rush"|&"beam"|&"ultimate"}
##   &"beam"           {position}                     (beam fired)
##   &"ki_swallow"     {position, power}              (this fighter's ki move
##                                                     swallowed a weaker one of
##                                                     ki_power `power`; emitted
##                                                     by CombatSystem)
##   &"ki_clash"       {position, power}              (equal ki blasts cancelled)
##   &"ultimate_start" {freeze_frames}
##   &"clap"           {position, radius}             (a radial guard crusher
##                                                     goes off, hit or not:
##                                                     Bulk's Thunderclap)
##   &"blade_tell"     {position, sway: bool}         (a move only some dodges
##                                                     beat is about to land;
##                                                     sway: a side sway does)
##   &"stand_ground"   {position}                     (one hit too many: he
##                                                     answers it, unmoved)
##   &"not_enough_ki"  {needed, have}
##   &"knockdown"      {position}
##   &"wakeup"         {}                             (also on a quick rise
##                                                     and a get-up strike)
##   &"ko"             {position}
##   &"downed"         {position}                     (co-op: 0 HP while downable)
##   &"out"            {}                             (bled out while downed)
##   &"revive_start"   {reviver_slot}                 (slot = the downed fighter)
##   &"revive_cancel"  {reviver_slot}
##   &"revived"        {reviver_slot}                 (-1 = revive_now)
##   &"frenzy_up"      {frenzy, max}                  (Rend: a clean hit landed)
##   &"frenzy_reset"   {why: &"perfect_dodge"|&"knockdown", position}
##   &"feint"          {position}                     (Twitch: slash -> sway)
##   &"dash_through"   {position, to}                 (Cross-up / Crosswind run)
##   &"ki_torn"        {victim_slot, position}        (Flay tore ki on a hit)
##   &"shield_block"   {attacker_slot, position}      (Aegis: the shield took it)
##   &"ki_reflect"     {attacker_slot, position}      (a ki blast sent back)
##   &"ki_deflect"     {attacker_slot, position, right: bool}
##                     (a ki blast batted away by a timed guard)
##   &"shield_crack"   {cracks, position}
##   &"shield_broken"  {position}                     (the turn follows)
##   &"shield_throw"   {position, ice: bool}
##   &"shield_caught" | &"shield_dropped"  {position}
##   &"shield_planted" {position}                     (Unbound)
##   &"ward_absorb"    {stored, position}
##   &"ward_release"   {stored, position}
##   &"judgement"      {attacker_slot, position}      (the stance was struck)
##   &"frozen"         {position}                     (frost gauge full)
##   &"thaw"           {position}                     (the ice let go)
##   &"ice_shatter"    {position}                     (hit while frozen)
##   &"veil"           {attacker_slot, position}      (Veil: a clean hit found
##                                                     nobody; &"reappear" ends it)
##   &"blink"          {position}                     (gone mid-move; ends with
##                                                     &"reappear")
##   &"cloak_drag"     {target_slot, position}        (Cloak drag: both gone)
##   &"lasso_reel"     {target_slot, position}        (Belt lasso: past the
##                                                     break window, pulling in)
##   &"illusion_pop"   {attacker_slot, position}      (an illusion was hit;
##                                                     emitted by the illusion)
##   &"illusion_fade"  {position}                     (an illusion ran out)
##   &"blade_planted" | &"knuckles"  {position}       (the final boss's first
##                                                     change, Tuning.boss)
##   &"fire_wave" | &"hoard_leap" | &"hoard_dive" | &"hoard_rumble" |
##   &"hoard_burst" | &"hoard_land"  {position}       (his last change; the
##                                                     position is his spot in
##                                                     the ring, BossChange
##                                                     knows where he is drawn)
##
## Strikes (BT3 X / Y): LIGHT chains the rush string (CharacterDef.light_string,
## jab .. ender). HEAVY mid-string is the finisher of that string position
## (each step's `cancel_into`); HEAVY reads the stick when pressed (forward =
## high, neutral = mid, back = low; MoveData.height), so forward = the upper
## hook launcher and back = the sweep at any position, and from neutral too
## (CharacterDef.heavy / heavy_high / heavy_low). Holding LIGHT/HEAVY turns
## the attack into its `charge_move`, which can be released early or held to
## full; a hold-gated move (MoveData.hold_gate: finishers, heavies, ki blast)
## waits before its hit while the button is held, so a held Y charges instead
## of hitting first. A LIGHT charge (smash) released with the stick held swaps
## in a directional smash (MoveData.smash_variants: forward = launch, back =
## ground bounce, left/right = knock sideways). Released under its
## charge_knockdown_ratio a smash is a short charge (BT3): a light stun that
## cancels on hit into X / Y (MoveData.short_*), blocked free by any pose.
##
## Reactions (BT3): plain hits hitstun, MoveData.stagger_frames hits stagger
## (mash-shortened), only `knockdown` moves knock down (charge strikes from
## their charge_knockdown_ratio). Anti-loop by reaction (MoveData.loop_group).
## A knocked-down fighter falls with knockdown_fall_gravity and every juggle
## hit pops them up (God Hand floaty juggle), capped by juggle_max_relaunches.
##
## Guard (BT3 style, no guard meter): hold GUARD; the stick picks the pose
## (forward = high, neutral = mid, back = low; a change settles after
## guard_pose_switch_frames). Each move's MoveData.guard_results says what
## each pose does against it: plain block, ki guard (drains ki; empty =
## guard crash, mashed out), push-off / push-stop (attacker recoils) or
## unblockable. A charge strike guarded in a pose other than its height
## crashes the guard (FighterTuning.charge_breaks_guard); the matching pose
## guards it as usual. Chip can't KO; guard fails from behind. Stick forward +
## LIGHT while guarding = counter stance (catches a string's first hit).
## MoveData.is_unblockable (ultimates, the Emperor's blade) goes through all
## of it: dodge it, some only with the right dodge (MoveData.dodge_answers). An
## ultimate's user tanks weak ki blasts meanwhile (_try_ultimate_armor).
## THROW grabs through any guard; the victim breaks it with a clean GUARD
## press within throw_break_frames while facing the thrower. TAUNT gives ki
## when finished; hits taken while taunting deal more damage.
##
## Budokai Tenkaichi button overloads (the BLAST / SPECIAL / TELEPORT buttons
## still work as optional dedicated shortcuts):
##   - HEAVY outside close_combat_range (from neutral) = ki blast.
##   - CHARGE held + HEAVY = special: neutral = super2, forward = super1,
##     back = ultimate.
##   - GUARD pressed at the right time = teleport / vanish: right after
##     landing a hit (offensive teleport), in hitstun (vanish escape), in a
##     vanish battle's window, or within guard_vanish_window() frames before
##     the hit of a guardable MoveData.z_counterable move lands (BT3
##     Z-counter on smashes and finishers: vanish instead of blocking; string
##     hits are only guarded; a press soon after the previous one never
##     vanishes).
##   - GUARD pressed within guard_deflect_window_frames before a plain ki
##     blast lands = ki deflect: bats it away (see _try_guard_deflect).
##   - Stick back + HEAVY while the aim target is airborne (within
##     air_smash_range; from the ground, a jump, or after a hit in an
##     attack) = air smash: pay air_smash_cost_bars, vanish and reappear on
##     their back, just over their head, riding there through
##     CharacterDef.air_smash's startup, which slams them into a ground
##     bounce. A target reeling from a hit hangs in the air for it; inside a
##     combo it counts toward teleport_max_per_combo and only one lands per
##     combo (no smashing the bounce). A jumper keeps falling. Otherwise
##     back + HEAVY is the sweep / ki blast / jump heavy as usual.
##   - GUARD while an air smash's attacker is over us (BT3's teleport counter
##     duel) = hijack: a clean press after they reappear and before the hit
##     pays air_smash_hijack_cost_bars, and we vanish onto their back and air
##     smash them. They can hijack that back the same way, with no limit but
##     the ki. (Before they reappear GUARD is the vanish escape.)
##   Every other teleport reappears around its anchor (the fighter last hit for an
##   offensive teleport, the vanish battle partner for an escape) where the
##   left stick points (see FighterTuning.teleport_dir_threshold); neutral =
##   behind them.
##
## Jumping (one air action per jump, same overloads as on the ground):
## LIGHT = jump attack, HEAVY = jump heavy (ki blast out of close range),
## BLAST = ki blast, CHARGE + HEAVY / SPECIAL = special. Moves started in the
## air stall for MoveData.air_hang_frames, lunges dive at the target, and
## an air beam aims down at them.
##
## Dodges (right-stick flick) have per-direction timings (duck / sway /
## backflip, see FighterTuning) and chain into each other from their
## chain_from frame, up to dodge_chain_max times (0 = no cap); LIGHT/HEAVY
## pressed during one is queued for its attack_from frame, except HEAVY in a
## duck: the duck kick (CharacterDef.duck_heavy) from duck_heavy_from_frame.
## Knocked down: a flick in the air flips back onto the feet (air tech); on
## the floor a button rises at once and a flick rolls; LIGHT rises into the
## get-up strike (CharacterDef.getup_attack, hits all around).
##
## Ki charge (CHARGE held, BT3 style): a charge_windup_frames wind-up before
## ki fills (CHARGE + HEAVY / SPECIAL specials already work in it), then
## letting go = CHARGE_END, charge_release_lag_frames where only a dodge or a
## guard is possible (a guard let go early resumes the lag). A tap costs
## time and gains nothing.
##
## Forward dash (DASH): startup ramping up (dodge only), travel at full speed
## (LIGHT/HEAVY = dash attack; a press in the startup waits for it), end lag
## braking (dodge only, punishable), then dash_cooldown_frames before DASH
## works again (dash_phase(), can_dash()).
##
## Teams: `target` is always on another team (picked by the MatchDirector),
## but nothing assumes target.target == self: throws, vanish battles, combos
## and teleports track their partner fighter by slot.
##
## Targeting (docs/SPEC_coop_and_teams.md §3.3, selection math in Targeting): each tick, before the
## state acts, a TARGET tap (released before targeting.free_roam_hold_frames;
## the stick is read when it went down; in free roam a tap turns around
## instead) locks a new enemy: with the stick tilted, the one nearest the
## stick's direction (Targeting.pick_directional), else the next one by angle
## among the nearby ones (Targeting.cycle_near; stick left =
## counter-clockwise); the lock holds until that target is KO'd (or changes
## team), or TARGET is tapped again. Unlocked, the target is re-picked by
## Targeting.pick_auto (the tilted stick counts as intent; enemies close
## by, attacking us or just hit by us score higher) when lost and every
## targeting.retarget_check_frames (not mid-attack, and not while the target
## is vanished: it's coming back). No change happens mid dodge (or with a
## dodge flick buffered), with a HEAVY buffered/charging (its stick is
## latched), in a throw, a teleport or a vanish battle: a TARGET tap waits
## for the first allowed tick. InputFrame.target_request (a slot, how
## CpuBrain steers) locks that fighter like a TARGET tap, if it's a
## targetable enemy, with the same deferral. MatchDirector only fills targets at round
## start/spawn and replaces KO'd ones, through the same policy
## (best_target / retarget_auto), so the two never disagree.
##
## Downed (co-op, `downable` only): 0 HP enters DOWNED instead of KO. It
## flies/falls like a KO, then lies intangible and untargetable; health stays
## 0, so is_ko() is true too (team wipe = everyone is_ko). Once landed, the
## bleed-out clock runs (bleed_out_limit() frames -> OUT, which only
## revive_now() undoes); it pauses while a revive is in progress. A standing
## teammate within coop.revive_range tapping TAUNT revives instead of
## taunting (REVIVE state, rooted, NOT invulnerable) for coop.revive_frames;
## TAUNT need not stay held. Being knocked out of the state (any hit/stun),
## out of range, or backing out with a dodge / GUARD press cancels and
## resets the progress. One reviver per downed
## fighter: whoever started first owns it; others in range just taunt. The
## closest downed teammate in range is picked (lowest slot on ties). Revived
## = WAKEUP (its normal invuln) with revived_health_ratio() of max health and
## 0 ki. Escalation (Cuphead-style): times_downed() counts this fighter's
## downs since reset_for_round (the run start; wave breaks keep it), and the
## n-th down picks entry n of coop.bleed_out_frames_by_down /
## revive_health_by_down (the last entry repeats).
##
## Free roam (God Hand controls): a toggle. TARGET held for
## free_roam_hold_frames turns it on (once per hold); holding it that long
## again turns it off (the fighter turns back to its target). Nothing
## auto-faces the target (attacks track only the soft target, below: they
## go where the fighter points); in IDLE/WALK stick x turns at free_roam_turn_speed_deg
## and stick y walks along the facing (backward at
## free_roam_back_speed_ratio), a jump only carries the stick y. A TARGET
## tap is a quick turn instead of a target cycle: 180 degrees clockwise over
## free_roam_quick_turn_frames, rooted, buffered like a button until the
## next IDLE/WALK tick; any action started mid-turn finishes it at once (so
## it comes out facing behind). Targeting keeps running (auto picks favor
## what the fighter faces), and the camera follows the facing (FighterCamera).
## Soft lock (God Hand): the best enemy within targeting.soft_lock_range and
## soft_lock_cone_deg of the facing is the soft target (soft_target(); kept
## through an attack and while inside the wider keep range / cone). An
## attack starting with one turns up to soft_lock_snap_deg toward it at once,
## then tracks it like a lock-on attack tracks `target`; lunges stop at it,
## ki blasts and air beams aim at it. With none, everything goes straight
## where the fighter faces (aim_target() = null). HEAVY counts as "close"
## (no ki blast) when any enemy is within close_combat_range.
##
## Facing convention: the fighter's -Z (Godot forward) points at the target
## while locked on. InputFrame.move +Y = toward target, +X = strafe right.
## With no target, or free roaming, the fighter keeps its facing (stick
## relative to it).
## Fighter-space Vector3 (MoveData offsets): x = right, y = up, z = forward.

signal health_changed(value: float, max_value: float)
signal ki_changed(value: float, max_value: float)
signal combo_changed(hits: int)
signal state_changed(state_name: StringName)
signal event(kind: StringName, data: Dictionary)

enum State {
	IDLE, WALK, DASH, JUMP, ATTACK, DODGE, GUARD, GUARD_STUN, GUARD_BREAK,
	CHARGE, HITSTUN, KNOCKDOWN, WAKEUP, TELEPORT, VANISH_WAIT, KO,
	THROW, THROWN, TAUNT, COUNTER, RECOIL,
	DOWNED, OUT, ENTERING, REVIVE, CHARGE_END,
	PHASE_TURN, VENT, FROZEN, DEFLECT,
}
## AIR_SMASH: reappears on top of an airborne anchor into CharacterDef.air_smash.
## VEIL: the Phantom vanishing out of a clean hit, around whoever swung.
enum TeleportKind { OFFENSE, ESCAPE, AIR_SMASH, VEIL }
## DODGE state flavors: a normal dodge, an air recovery flip, a get-up roll.
enum DodgeKind { DODGE, AIR_TECH, ROLL }

const STATE_NAMES: Array[StringName] = [
	&"idle", &"walk", &"dash", &"jump", &"attack", &"dodge", &"guard",
	&"guard_stun", &"guard_break", &"charge", &"hitstun", &"knockdown",
	&"wakeup", &"teleport", &"vanish_wait", &"ko",
	&"throw", &"thrown", &"taunt", &"counter_guard", &"recoil",
	&"downed", &"out", &"entering", &"revive", &"charge_end",
	&"phase_turn", &"vent", &"frozen", &"deflect",
]
const GUARD_POSE_NAMES: Array[StringName] = [&"guard", &"guard_high", &"guard_low"]
const SMASH_DIR_NAMES: Array[StringName] = [&"forward", &"back", &"left", &"right"]
## Face buttons that mash out of a guard crash / stagger.
## Plate (Bulwark) pieces, indexed like Fighter._plates; hit heights map onto
## them through plate_piece_for().
const PIECE_HELM := 0
const PIECE_BREAST := 1
const PIECE_GREAVES := 2
## Directions a ring blink (MoveData.blink_ring) picks from.
const BLINK_DIRECTIONS := 8
## What a plate did with a hit (`_try_plate`).
enum PlateResult { NONE, HELD, BROKE }
## Where the Warden's shield is (Aegis): on the arm, thrown (OUT), lying on the
## floor, or driven into it for good (Unbound). NONE without the skill.
enum Shield { NONE, HELD, OUT, DROPPED, PLANTED }
const MASH_BUTTONS: Array[int] = [InputFrame.Btn.LIGHT, InputFrame.Btn.HEAVY, InputFrame.Btn.GUARD, InputFrame.Btn.JUMP]
## Iron grip's Belt lasso (Heel turn), on BLAST: no role in CharacterDef.
const LASSO_MOVE := &"dragon_grappler_belt_lasso"
## Holds that start once the throw break window has passed (MoveData.hold_kind).
const LATE_HOLDS: Array[StringName] = [&"cloak", &"lasso"]
## Holds a stick held back at the press still sends behind the thrower.
const BACK_THROW_HOLDS: Array[StringName] = [&"", &"cloak"]
## The Title match's stages: suplex, slam, piledriver.
const TITLE_MATCH_PATHS: Array[StringName] = [ThrowPath.SUPLEX, ThrowPath.WHIP, ThrowPath.PILEDRIVER]
const DODGE_NAMES: Array[StringName] = [&"none", &"duck", &"backflip", &"sway_l", &"sway_r"]
const DODGE_KIND_NAMES: Array[StringName] = [&"dodge", &"air_tech", &"roll"]
## God Hand ducks into one of three low poses (G3 footage: wide-legged drop,
## curl to one side, forward hunch), never the same one twice in a row.
const DUCK_VARIANTS := 3
## Number of InputFrame.Btn bits tracked by the press buffer.
const BUFFER_SIZE := 12
const NEVER := 1 << 20

var slot: int = 0
var team: int = 0
## Set by the director before the fighter enters the tree, from the config
## (alpha 0 = unset). A view of the config, so not part of save_state.
var body_color: Color = Color(0, 0, 0, 0)
## Drawn as the clan's henchman (the body's CPU variant, FighterVisual): a
## co-op enemy that isn't a boss. Set like body_color, presentation only.
var henchman: bool = false
## Who this fighter fights: facing, fighter-space stick, attack tracking,
## lunges, sidesteps, aimed blasts. Null = none (keeps its facing). Picked by
## the MatchDirector; saved by slot.
var target: Fighter
## Co-op: at 0 HP this fighter goes DOWNED (revivable) instead of KO. Set by
## the MatchDirector from the config (team 0 in a co-op run), not saved.
var downable: bool = false
## Multiplier of the character's max health (co-op enemies: the run's enemy
## health setting), floored at Tuning.coop.min_enemy_health when below 1.
## Set by the MatchDirector from the config before the fighter enters the
## tree (applied in _ready), not saved.
var health_scale: float = 1.0
## Story mode: this player's shop build (StoryBuild dict: max health, ki
## bars, armour, passives, moves into roles), from MatchConfig.story. Set by
## the MatchDirector before the fighter enters the tree (applied in _ready:
## private tuning and def copies), not saved. Empty outside story mode.
var story_build: Dictionary = {}
## Co-op wave boss (a story general or the final boss, SPEC_story §10.1):
## always holds one attack token (EncounterDirector), its health isn't
## scaled by the run's enemy health. Set by the MatchDirector from
## CoopRun.is_boss_slot before the fighter enters the tree, not saved (a
## rollback rebuild sets it again).
var boss: bool = false
## Playable dragon general in Balanced mode (MatchConfig.boss_stats = false,
## not a wave boss): scales health, outgoing damage, heavy armour and
## knockback resistance from Tuning.boss in _ready(). Set by MatchDirector
## before entering the tree, not saved (a rollback rebuild sets it again).
var balanced_general: bool = false
## Slot of the phantom this fighter is an illusion of, -1 = a real fighter.
## An illusion copies its phantom's moves (_tick_illusion), never hits, pops in
## one hit and counts for nothing (win checks, waves, tokens, pickups). From
## spawn_init (MatchDirector.spawn_illusion, EntityFactory), not saved.
var illusion_of: int = -1
## Damage taken multiplier (story armour), derived from story_build.
var damage_taken_mult: float = 1.0
## Outgoing damage multiplier (derived from balanced_general in _ready).
var damage_dealt_mult: float = 1.0
## Armor hits removed from move.armor_hits (derived from balanced_general).
var armor_reduction: int = 0
var health: float
var ki: float
var combo_hits: int = 0
var def: CharacterDef
var tuning: FighterTuning

# --- sim state (everything below round-trips through save/load) -------------
var state: State = State.IDLE
var _state_frame: int = 0
## Duration of timed states (stuns, vanish wait); meaning depends on state.
var _state_len: int = 0
var _yaw: float = 0.0
var _vel: Vector3 = Vector3.ZERO
## True when the current state set horizontal velocity this tick (no friction).
var _driven: bool = false
## True when the current state holds the fighter's air motion this tick (no gravity).
var _floating: bool = false
var _move: MoveData
var _move_serial: int = 0
var _move_connected: bool = false
var _move_hit: bool = false
var _spawned: bool = false
var _damage_mult: float = 1.0
var _air_attack_used: bool = false
var _dodge_dir: int = InputFrame.Dodge.NONE
var _dodge_kind: int = DodgeKind.DODGE
## Dodges chained in a row (0 for the first).
var _dodge_chain: int = 0
## Which of the DUCK_VARIANTS low poses the current/last duck uses (visual
## only, but sim state so every peer and replay shows the same one).
var _duck_variant: int = 0
## LIGHT/HEAVY queued during a dodge (0 = none).
var _dodge_queued_btn: int = 0
## Frames since a dodge flick was last pressed, and whether that flick was
## clean (perfect_dodge_rearm_frames after the previous one) so the dodge it
## starts may trigger a perfect dodge.
var _since_dodge_press: int = NEVER
var _dodge_press_armed: bool = false
## Whether the current dodge is armed for a perfect dodge, and whether it has
## already triggered one (at most one perfect dodge per dodge).
var _dodge_perfect_armed: bool = false
var _perfect_dodged: bool = false
var _counter_frames: int = 0
var _invuln_frames: int = 0
## Frame (of the current knockdown/KO state) the fighter landed; -1 airborne.
var _land_frame: int = -1
var _since_hit_landed: int = NEVER
## Frames since GUARD was last pressed, and whether that press was clean
## (the one before it was guard_vanish_rearm_frames earlier) so it may vanish.
var _since_guard_press: int = NEVER
var _guard_press_armed: bool = false
## The same for a ki deflect (guard_deflect_rearm_frames earlier), and the arm
## of the last one (they alternate).
var _deflect_press_armed: bool = false
var _deflect_right: bool = false
## Frames between the last GUARD press and the one before it.
var _guard_press_gap: int = NEVER
## The current move doesn't continue a string that connected (Hitbox.opens_string).
var _move_opens_string: bool = true
## Victim side of the anti-loop rule, for the current combo segment: special
## reactions taken (MoveData.loop_group), relaunches taken, and the last melee
## move activation seen.
var _combo_reactions_taken: Array[StringName] = []
var _combo_relaunches: int = 0
## Hits the current move can still absorb (MoveData.armor_hits).
var _armor_left: int = 0
var _combo_last_melee: int = -1
## Clean hits taken in the current combo from any attacker (drives damage
## scaling, so teammates juggling one victim scale together). Unlike the
## anti-loop segment it isn't reset by a teleport.
var _combo_hits_taken: int = 0
var _teleports_in_combo: int = 0
## An air smash of ours landed in the current combo: no second one until
## the combo ends (set on the hit, after a fresh victim's combo reset).
var _air_smashed_in_combo: bool = false
## Partners by slot (-1 = none), so locks and chases never assume that
## target.target == self: the fighter that last swung at us (our combo's
## attacker, vanish escape anchor), the fighter we last hit (teleport chase),
## our throw partner (thrower or victim) and the teleport reappear anchor.
var _last_attacker_slot: int = -1
var _last_victim_slot: int = -1
var _grab_partner_slot: int = -1
var _tp_anchor_slot: int = -1
var _tp_kind: int = TeleportKind.OFFENSE
## Victim of an air smash: hitstun frames left hanging in the air (no
## gravity, no drift) for the attacker to reappear on top; any new state
## clears it.
var _air_hold_frames: int = 0
## Height hung at meanwhile (a hijacked smasher drops to it first).
var _air_hold_y: float = 0.0
var _vanish_battle: VanishBattle
## Targeting: manual lock from a TARGET tap, frames until the next auto
## check, and a TARGET tap (with its cycle direction) waiting for a tick that
## allows a target change.
var _target_locked: bool = false
var _retarget_timer: int = 0
var _target_press_pending: bool = false
var _target_press_dir: int = 1
## World direction (x, z) of the stick when that TARGET press went down
## (zero = under Targeting's intent_stick_threshold): aims the tap.
var _target_press_aim: Vector2 = Vector2.ZERO
## Free roam soft lock (Targeting.pick_soft): the enemy in front that attacks
## track and shots aim at, -1 = none (they go where the fighter faces).
var _soft_target_slot: int = -1
## Consecutive frames TARGET has been held, capped at free_roam_hold_frames
## (reaching it toggles free roam).
var _target_hold: int = 0
var _free_roam: bool = false
## Free roam quick turn: frames a tap stays buffered, frames of turn left.
var _quick_turn_buf: int = 0
var _quick_turn_left: int = 0
## Downed side: frames spent lying (bleed-out clock), who is reviving us and
## how far along. Reviver side: the downed teammate being revived. _downs:
## times downed since reset_for_round (picks the bleed-out / revive health).
var _downs: int = 0
var _down_frames: int = 0
var _reviver_slot: int = -1
var _revive_done: int = 0
var _revive_target_slot: int = -1
## InputFrame.target_request waiting to be applied (-1 = none): a lock on a
## named fighter (how CpuBrain steers its target).
var _target_request: int = -1
var _buffer: PackedInt32Array = PackedInt32Array()
var _dodge_buf_dir: int = InputFrame.Dodge.NONE
var _dodge_buf_frames: int = 0
## Consecutive frames each InputFrame.Btn bit has been held (charge strikes).
var _held: PackedInt32Array = PackedInt32Array()
## Stick height latched when HEAVY was pressed (survives buffering/hitstop).
var _heavy_height: MoveData.Height = MoveData.Height.MID
## Charge strike: holding at MoveData.charge_frame while `_charge_btn` is held.
var _charging: bool = false
## Held long enough during the active frames: charges once they end.
var _charge_due: bool = false
## Charge frames accumulated (fractional: momentum speeds it up).
var _charge: float = 0.0
var _charge_btn: int = 0
## BT3 momentum, 0..1: landed hits fill it, it drains soon after; it speeds
## up charge strikes (FighterTuning "Momentum").
var _momentum: float = 0.0
## Button that started the current move (MoveData.button, or HEAVY for a ki
## blast fired with HEAVY): the one a hold gate / charge strike watches.
var _move_btn: int = 0
## Ki charge release lag left (CHARGE_END, or GUARD entered from it).
var _charge_lag: int = 0
## Frames until DASH works again after a dash.
var _dash_cooldown: int = 0
## Boss kit state (docs/story_generals_kits.md §5): general phase (0 = opening,
## 1 = mid-fight turn), fixed transition countdown, Furnace heat meter & cooling
## timers, and latched Dragon's furnace sweep height (false = HIGH, true = LOW).
var boss_phase: int = 0
## The def it was built with (forms: CharacterDef.phase_defs swap `def`).
var _base_def: CharacterDef
## Slip (Emperor, Dragon Hand): rings left, frames toward the next one; and
## where his planted greatsword stands (for the visual).
var _slips: int = 0
var _slip_refill: int = 0
var _blade_at: Vector3 = Vector3.ZERO
## Gilded: damage taken towards the stagger that drops him to one knee.
var _gild_damage: float = 0.0
var _phase_frames: int = 0
var _heat: int = 0
var _heat_cool_delay: int = 0
var _heat_cool_tick: int = 0
var _furnace_low: bool = false
## Iron grip (Grappler) state: active hold countdown/ticks/stage/struggles,
## and Heel turn throw chain counter. (A Belt lasso keeps the spot it caught
## its victim at in _leap_to.)
var _hold_remaining: int = 0
var _hold_tick: int = 0
var _hold_stage: int = 0
var _hold_struggles: int = 0
var _throw_chain_count: int = 0
## Plate (Bulwark) state: armour points per piece (PIECE_HELM / PIECE_BREAST /
## PIECE_GREAVES, worn by HIGH / MID / LOW hits), the Shrug cancel window,
## Stripped's attack-speed carry, and Fortress fall's latched leap ends.
var _plates: PackedInt32Array = PackedInt32Array([0, 0, 0])
var _shrug_frames: int = 0
## Stands his ground (Emperor, `heavy_blade`): clean hits taken in this
## beating (below 0 = credit for a dodged cut) and frames until it is forgotten.
var _beaten_hits: int = 0
var _beaten_frames: int = 0
var _speed_carry: float = 0.0
var _leap_from: Vector3 = Vector3.ZERO
var _leap_to: Vector3 = Vector3.ZERO
## Rend (Clawer) state: frenzy points, frames since it last landed a clean
## hit and the cooling tick; extra recovery frames of a whiff (Feral).
var _frenzy: int = 0
var _frenzy_idle: int = 0
var _frenzy_cool_tick: int = 0
var _recovery_extra: int = 0
## Aegis (Warden) state: where the shield is, its cracks, frames until it can
## crack again, and the ki stored by the Absorbing ward being held.
var _shield: int = Shield.NONE
var _shield_cracks: int = 0
var _shield_crack_wait: int = 0
var _ward_stored: int = 0
## Frost on this fighter (any fighter; the Warden's `frost` skill puts it
## there): points, frames until it thaws, the thaw tick, and frames left in
## which no frost sticks (after a freeze).
var _frost: int = 0
var _frost_wait: int = 0
var _frost_tick: int = 0
var _frost_immune: int = 0
## Frames until burning ground (Hazard PATCH, anyone's) can burn it again.
var _burn_wait: int = 0
## Veil (Phantom) state: frames until it can veil again; a blink in progress
## (gone), whether its end (_leap_to) is latched, and the Unmasked extra
## frames left of it; illusions asked for ([pos, yaw, mirror], spawned by the
## MatchDirector at the end of the tick). On an illusion: frames left, and
## whether it is one of Hall of mirrors'.
var _veil_cooldown: int = 0
var _blinking: bool = false
var _blink_latched: bool = false
var _blink_hold: int = 0
var _illusion_queue: Array = []
var _illusion_left: int = 0
var _illusion_mirror: bool = false
## Guard pose (MoveData.Height) and a pending stick pose with its hold time.
var _guard_pose: int = MoveData.Height.MID
var _guard_pose_want: int = MoveData.Height.MID
var _guard_pose_frames: int = 0
## The current GUARD_BREAK is a guard crash (refills ki when it ends).
var _guard_crashed: bool = false
## THROWN: the grab came from the front (breakable). THROW: throw behind.
var _throw_breakable: bool = false
var _throw_back: bool = false
## A ground_bounce hit is pending: bounce up on the next grounded tick.
var _bounce_pending: bool = false
## Quantized stick latched for the teleport reappear point.
var _tp_dir: Vector2i = Vector2i.ZERO
var _input: InputFrame = InputFrame.new()
var _control_enabled := false


func _init() -> void:
	_buffer.resize(BUFFER_SIZE)
	_held.resize(BUFFER_SIZE)


func _ready() -> void:
	if def == null:
		def = CharacterRegistry.load_def(&"brawler")
	_build_stats()
	_base_def = def
	for id in def.phase_defs:
		CharacterRegistry.load_def(id)  # now, not mid-fight (a frame hitch)
	_reset_plates()
	_reset_aegis()
	_reset_slip()
	health = tuning.max_health
	ki = tuning.ki_start


## `tuning` for `def` under this match's flags (balanced, minion health, shop
## build).
func _build_stats() -> void:
	tuning = def.build_tuning(Tuning.fighter)
	if balanced_general:
		var bt := Tuning.boss
		tuning = tuning.duplicate()  # build_tuning may hand back the shared base
		tuning.max_health = roundf(tuning.max_health * bt.balanced_health_scale)
		tuning.knockback_taken_mult = minf(tuning.knockback_taken_mult + bt.balanced_knockback_bonus, 1.0)
		damage_dealt_mult = bt.balanced_damage_scale
		armor_reduction = bt.balanced_armor_reduction
	if health_scale != 1.0:
		tuning = tuning.duplicate()  # build_tuning may hand back the shared base
		tuning.max_health = maxf(tuning.max_health * health_scale, Tuning.coop.min_enemy_health)
	if not story_build.is_empty():
		_apply_story_build()


## The def `boss_phase` calls for: the one it was built with, or a later form
## (the last one past the end). Swaps moves, skills and stats in place; health
## and ki stay as they are. State only depends on boss_phase, so load_state
## (rollback) lands on the right form too.
func _apply_form() -> void:
	if _base_def == null or _base_def.phase_defs.is_empty():
		return
	var want := _form_at(boss_phase)
	if want == def:
		return
	def = want
	_build_stats()


## The def of phase `phase` (the last form past the end); null without forms.
func _form_at(phase: int) -> CharacterDef:
	if _base_def == null or _base_def.phase_defs.is_empty():
		return null
	var forms := _base_def.phase_defs
	return _base_def if phase <= 0 else CharacterRegistry.load_def(forms[mini(phase, forms.size()) - 1])


## A form with a health bar of its own is still to come: this one can't be
## knocked out (CharacterDef.fresh_health).
func _has_fresh_form() -> bool:
	if _base_def == null:
		return false
	for i in range(boss_phase, _base_def.phase_defs.size()):
		if CharacterRegistry.load_def(_base_def.phase_defs[i]).fresh_health:
			return true
	return false


## Story shop build (SPEC_story §7.4): max health x (1 + steps x step), ki
## bars + steps (capped), armour as a damage taken multiplier, bought moves
## into their roles (StoryBuild.loadout_def). Integer steps and tuning,
## so the same numbers on every peer.
func _apply_story_build() -> void:
	var st := Tuning.story
	var b := story_build
	tuning = tuning.duplicate()  # build_tuning may hand back the shared base
	tuning.max_health *= 1.0 + int(b.get("max_health_steps", 0)) * st.max_health_step / 100.0
	tuning.ki_bars = maxi(mini(tuning.ki_bars + int(b.get("ki_bar_steps", 0)), st.max_ki_bars), tuning.ki_bars)
	damage_taken_mult = StoryBuild.armor_percent(int(b.get("armor_steps", 0))) / 100.0
	var lo: Dictionary = b.get("loadout", {})
	if not lo.is_empty():
		def = StoryBuild.loadout_def(def, lo)


func has_passive(id: StringName) -> bool:
	return not story_build.is_empty() and StoryBuild.has_passive(story_build, id)


## A co-op enemy that isn't the stage's boss (story passives single them out).
func _is_minion(f: Fighter) -> bool:
	return director != null and director.coop != null and f.team == CoopRun.ENEMY_TEAM \
			and not director.coop.is_boss_slot(f.slot)


# =============================================================================
# Public API
# =============================================================================

func feed_input(frame: InputFrame) -> void:
	if not _control_enabled:
		frame = InputFrame.new()
	_input = frame
	var keep := Tuning.input.input_buffer_frames + 1
	for i in BUFFER_SIZE:
		if frame.pressed & (1 << i):
			_buffer[i] = keep
		_held[i] = _held[i] + 1 if frame.held & (1 << i) else 0
	if frame.just_pressed(InputFrame.Btn.HEAVY):
		_heavy_height = _height_for_stick(frame.move().y)
	if frame.just_pressed(InputFrame.Btn.GUARD):
		_guard_press_armed = _since_guard_press >= tuning.guard_vanish_rearm_frames
		_deflect_press_armed = _since_guard_press >= tuning.guard_deflect_rearm_frames
		_guard_press_gap = _since_guard_press
		_since_guard_press = 0
	else:
		_since_guard_press = mini(_since_guard_press + 1, NEVER)
	if frame.dodge != InputFrame.Dodge.NONE:
		_dodge_press_armed = _since_dodge_press >= tuning.perfect_dodge_rearm_frames
		_since_dodge_press = 0
		_dodge_buf_dir = frame.dodge
		_dodge_buf_frames = keep
	else:
		_since_dodge_press = mini(_since_dodge_press + 1, NEVER)
	if frame.is_held(InputFrame.Btn.TARGET):
		if frame.just_pressed(InputFrame.Btn.TARGET):
			_target_press_dir = Targeting.cycle_dir(frame.move_x)
			var aim := _stick_intent(frame.move())
			_target_press_aim = Vector2(aim.x, aim.z)
		var need := Tuning.targeting.free_roam_hold_frames
		if _target_hold < need:
			_target_hold += 1
			if _target_hold == need:
				_free_roam = not _free_roam
				_quick_turn_buf = 0
				_quick_turn_left = 0
	else:
		if frame.just_released(InputFrame.Btn.TARGET) and _target_hold < Tuning.targeting.free_roam_hold_frames:
			if _free_roam:
				_quick_turn_buf = keep
			else:
				_target_press_pending = true
		_target_hold = 0
	if _quick_turn_buf > 0:
		_quick_turn_buf -= 1
	if frame.target_request >= 0 and (target == null or frame.target_request != target.slot or not _target_locked):
		_target_request = frame.target_request


func sim_tick(_tick: int) -> void:
	if is_illusion():
		_tick_illusion()
		return
	_state_frame += 1
	_tick_attack_speed()
	_driven = false
	_floating = false
	_tick_timers()
	_tick_ki_regen()
	_check_boss_phase()
	_tick_heat()
	_tick_frenzy()
	_tick_slip()
	_tick_gilded()
	_tick_frost()
	_tick_targeting()
	match state:
		State.IDLE, State.WALK: _tick_neutral()
		State.DASH: _tick_dash()
		State.JUMP: _tick_jump()
		State.ATTACK: _tick_attack()
		State.DODGE: _tick_dodge()
		State.GUARD: _tick_guard()
		State.GUARD_STUN: _tick_guard_stun()
		State.GUARD_BREAK: _tick_guard_break()
		State.CHARGE: _tick_charge()
		State.CHARGE_END: _tick_charge_end()
		State.HITSTUN: _tick_hitstun()
		State.KNOCKDOWN, State.KO, State.OUT: _tick_knockdown()
		State.DOWNED: _tick_downed()
		State.REVIVE: _tick_revive()
		State.WAKEUP: _tick_wakeup()
		State.TELEPORT: _tick_teleport()
		State.VANISH_WAIT: _tick_vanish_wait()
		State.THROW: _tick_throw()
		State.THROWN: _tick_thrown()
		State.TAUNT: _tick_taunt()
		State.COUNTER: _tick_counter()
		State.RECOIL: _tick_recoil()
		State.ENTERING: _tick_entering()
		State.PHASE_TURN: _tick_phase_turn()
		State.VENT: _tick_vent()
		State.FROZEN: _tick_frozen()
		State.DEFLECT: _tick_deflect()
	_apply_motion()
	_age_buffer()


func reset_for_round(xform: Transform3D) -> void:
	global_position = xform.origin
	var fwd := -xform.basis.z
	_set_yaw(DetMath.yaw_of(fwd))
	boss_phase = 0
	_apply_form()
	health = tuning.max_health
	ki = tuning.ki_start
	combo_hits = 0
	hitstop = 0
	_combo_hits_taken = 0
	_vel = Vector3.ZERO
	_move = null
	_move_serial = 0
	_move_connected = false
	_move_hit = false
	_spawned = false
	_damage_mult = 1.0
	_charging = false
	_charge_due = false
	_charge = 0.0
	_momentum = 0.0
	_charge_btn = 0
	_move_btn = 0
	_charge_lag = 0
	_dash_cooldown = 0
	_phase_frames = 0
	_heat = 0
	_heat_cool_delay = 0
	_heat_cool_tick = 0
	_furnace_low = false
	_hold_remaining = 0
	_hold_tick = 0
	_hold_stage = 0
	_hold_struggles = 0
	_throw_chain_count = 0
	_reset_plates()
	_reset_aegis()
	_reset_slip()
	_blade_at = Vector3.ZERO
	_gild_damage = 0.0
	_frost = 0
	_frost_wait = 0
	_frost_tick = 0
	_frost_immune = 0
	_shrug_frames = 0
	_beaten_hits = 0
	_beaten_frames = 0
	_speed_carry = 0.0
	_frenzy = 0
	_frenzy_idle = 0
	_frenzy_cool_tick = 0
	_recovery_extra = 0
	_burn_wait = 0
	_veil_cooldown = 0
	_illusion_queue = []
	_illusion_left = 0
	_illusion_mirror = false
	_leap_from = Vector3.ZERO
	_leap_to = Vector3.ZERO
	_heavy_height = MoveData.Height.MID
	_guard_pose = MoveData.Height.MID
	_guard_pose_want = MoveData.Height.MID
	_guard_pose_frames = 0
	_guard_crashed = false
	_throw_breakable = false
	_throw_back = false
	_bounce_pending = false
	_tp_dir = Vector2i.ZERO
	_tp_kind = TeleportKind.OFFENSE
	_air_hold_frames = 0
	_air_hold_y = 0.0
	_air_attack_used = false
	_dodge_dir = InputFrame.Dodge.NONE
	_dodge_kind = DodgeKind.DODGE
	_dodge_chain = 0
	_duck_variant = 0
	_dodge_queued_btn = 0
	_since_dodge_press = NEVER
	_dodge_press_armed = false
	_dodge_perfect_armed = false
	_perfect_dodged = false
	_counter_frames = 0
	_invuln_frames = 0
	_land_frame = -1
	_since_hit_landed = NEVER
	_since_guard_press = NEVER
	_guard_press_armed = false
	_deflect_press_armed = false
	_deflect_right = false
	_guard_press_gap = NEVER
	_move_opens_string = true
	_clear_combo_segment()
	_teleports_in_combo = 0
	_air_smashed_in_combo = false
	_last_attacker_slot = -1
	_last_victim_slot = -1
	_grab_partner_slot = -1
	_tp_anchor_slot = -1
	_target_locked = false
	_retarget_timer = 0
	_target_press_pending = false
	_target_press_dir = 1
	_target_press_aim = Vector2.ZERO
	_soft_target_slot = -1
	_target_hold = 0
	_quick_turn_buf = 0
	_quick_turn_left = 0
	_downs = 0
	_down_frames = 0
	_reviver_slot = -1
	_revive_done = 0
	_revive_target_slot = -1
	_target_request = -1
	_vanish_battle = null
	clear_contacts()
	_clear_buffer()
	_enter(State.IDLE)
	_dash_cooldown = 0  # _enter(IDLE) out of a DASH restarted it
	health_changed.emit(health, tuning.max_health)
	ki_changed.emit(ki, ki_max())
	combo_changed.emit(combo_hits)


func set_control_enabled(enabled: bool) -> void:
	_control_enabled = enabled
	if not enabled:
		_input = InputFrame.new()
		_clear_buffer()


func is_control_enabled() -> bool:
	return _control_enabled


func is_ko() -> bool:
	return health <= 0.0


func health_ratio() -> float:
	return health / tuning.max_health


func ki_max() -> float:
	return tuning.ki_bar_size * tuning.ki_bars


func ki_bars_full() -> int:
	return floori(ki / tuning.ki_bar_size)


## Guard pose (MoveData.Height) while guarding; MID in the counter stance.
func guard_pose() -> MoveData.Height:
	return (MoveData.Height.MID if state == State.COUNTER else _guard_pose) as MoveData.Height


## In a guard crash (ki emptied by guarding): open to anything, mash out.
func is_guard_crashed() -> bool:
	return state == State.GUARD_BREAK and _guard_crashed


func current_state_name() -> StringName:
	return STATE_NAMES[state]


func is_invulnerable() -> bool:
	if _invuln_frames > 0 or is_vanished() or (director != null and director.in_scene()):
		return true
	match state:
		State.TELEPORT, State.KO, State.DOWNED, State.OUT, State.ENTERING, State.PHASE_TURN:
			return true
		State.DODGE:
			if _dodge_kind == DodgeKind.AIR_TECH:
				return true  # until it lands
			return _state_frame >= tuning.dodge_invuln_start and _state_frame < tuning.dodge_invuln_start \
				+ _per_dodge(tuning.duck_invuln_frames, tuning.sway_invuln_frames, tuning.backflip_invuln_frames)
		State.KNOCKDOWN:
			return _land_frame >= 0  # lying on the ground
	return false


## Gone: a teleport, a blink inside a move, or a Cloak drag (both fighters).
func is_vanished() -> bool:
	match state:
		State.TELEPORT:
			return true
		State.ATTACK:
			return _blinking
		State.THROW:
			return _is_cloaked()
		State.THROWN:
			var thrower := _fighter(_grab_partner_slot)
			return thrower != null and thrower._is_cloaked()
	return false


## Can be picked as a new target (KO'd and vanished fighters can't).
func is_targetable() -> bool:
	return not is_ko() and not is_vanished() and not is_entering()


## Co-op (STUBS, filled in by milestone 3): at 0 HP a team-0 fighter in a
## co-op run is DOWNED (health 0, so is_ko() is also true) until revived or
## it bleeds out to OUT; a spawned enemy is ENTERING (intangible, can't act)
## for its first Tuning.coop.entry_frames.
func is_downed() -> bool:
	return state == State.DOWNED


func is_out() -> bool:
	return state == State.OUT


func is_entering() -> bool:
	return state == State.ENTERING


## Revive progress 0..1 while a teammate revives this downed fighter.
func revive_progress() -> float:
	if state != State.DOWNED or _reviver_slot < 0:
		return 0.0
	return clampf(_revive_done / float(maxi(Tuning.coop.revive_frames, 1)), 0.0, 1.0)


## Bleed-out progress 0..1 while downed (1 = goes OUT).
func bleed_out_ratio() -> float:
	if state == State.OUT:
		return 1.0
	if state != State.DOWNED:
		return 0.0
	return clampf(_down_frames / float(bleed_out_limit()), 0.0, 1.0)


## Times this fighter went down since reset_for_round (the run start).
func times_downed() -> int:
	return _downs


## Frames the current (or next) down may last before bleeding out: shorter
## with every down this run (coop.bleed_out_frames_by_down).
func bleed_out_limit() -> int:
	return Tuning.coop.bleed_out_frames_for(maxi(_downs, 1))


## Health ratio a revive brings this fighter back with: lower with every
## down this run (coop.revive_health_by_down). The run director passes it to
## revive_now on wave breaks too.
func revived_health_ratio() -> float:
	return Tuning.coop.revive_health_for(maxi(_downs, 1))


## Slot of the teammate reviving this downed fighter (-1 = none).
func reviving_slot() -> int:
	return _reviver_slot if state == State.DOWNED else -1


## Bring a DOWNED or OUT fighter back at once (run director: wave breaks).
## Gets up through WAKEUP with `health_ratio` of max health and 0 ki. No-op
## for a fighter that isn't down.
func revive_now(health_ratio: float) -> void:
	if state != State.DOWNED and state != State.OUT:
		return
	_finish_revive(-1, health_ratio)


## Round start of a story stage: health carried from the last stage,
## `health_ratio` of max (kept above 0: 0 HP reads as KO). Call after
## reset_for_round.
func set_start_health(health_ratio: float) -> void:
	_set_health(maxf(tuning.max_health * clampf(health_ratio, 0.0, 1.0), Tuning.coop.min_enemy_health))


## Top up a standing fighter (co-op wave break): `health_ratio` of max health
## and `ki_amount` ki, both capped at their max. No-op while at 0 HP.
func restore(health_ratio: float, ki_amount: float) -> void:
	if is_ko():
		return
	_set_health(minf(health + tuning.max_health * health_ratio, tuning.max_health))
	ki = minf(ki + ki_amount, ki_max())
	ki_changed.emit(ki, ki_max())


## Start the ENTERING state (spawned enemy appearing at the ring edge) for
## `frames`: intangible, untargetable, no body push, can't act (presses made
## meanwhile are dropped); turns toward its target, then IDLE. `leap`: it
## comes from outside the ring (told to presentation only: the sim has it on
## its landing spot at once).
func begin_entry(frames: int, leap := false) -> void:
	_enter(State.ENTERING)
	_state_len = frames
	_vel = Vector3.ZERO
	event.emit(&"entry", {"slot": slot, "position": global_position, "leap": leap})


## How far through ENTERING it is, 0..1 (1 in any other state); `ahead`:
## frames on top (SmoothedVisual's blend).
func entry_progress(ahead := 0.0) -> float:
	if state != State.ENTERING:
		return 1.0
	return clampf((_state_frame + ahead) / maxi(_state_len, 1), 0.0, 1.0)


## Frames its way in takes (0 in any other state).
func entry_length() -> int:
	return _state_len if state == State.ENTERING else 0


func _tick_entering() -> void:
	_set_ground_velocity(Vector3.ZERO)
	_face_target(_turn_step())
	if _state_frame >= _state_len:
		_clear_buffer()
		_enter(State.IDLE)


## Mid-fight turn (SPEC_story §10.1, story_generals_kits.md §2): a general with
## skills hits phase 1 once its health drops to Tuning.story.general_health_drop_at
## (never on a KO, never on a timer). Enters State.PHASE_TURN: unhittable and
## unable to act for Tuning.boss.boss_phase_transition_frames. A broken shield
## (Aegis) brings the turn on whatever the health. The final boss takes his
## next form (CharacterDef.phase_defs) at each of Tuning.story.final_boss_phase_at.
func _check_boss_phase() -> void:
	var at := _next_phase_at()
	if at < 0 or is_ko() or state == State.ENTERING:
		return
	if state == State.PHASE_TURN and not _base_def.phase_defs.is_empty():
		return  # one form at a time, however hard the blow
	var left := clampi(ceili(health_ratio() * StoryStageConfig.FULL_PERMILLE), 0, StoryStageConfig.FULL_PERMILLE)
	# (Held at 1 health for a fresh form: over the threshold on a small bar.)
	var spent := health <= 1.0 and _has_fresh_form()
	if left > at and not spent and not _shield_broken():
		return
	if boss_phase == 0 and _base_def != null and not _base_def.phase_defs.is_empty():
		_place_blade()
	boss_phase += 1
	var fresh := _form_at(boss_phase) != null and _form_at(boss_phase).fresh_health
	_phase_frames = Tuning.boss.boss_phase_transition_frames
	if _changes_form():
		_phase_frames = Tuning.boss.golden_transition_frames if fresh else Tuning.boss.blade_change_frames
		_phase_frames += Tuning.boss.change_grace_frames
	hitstop = 0
	if has_skill(&"plates"):
		_shed_plates()
	if has_skill(&"aegis"):
		_plant_shield()
	if _vanish_battle != null:
		_end_vanish_battle(-1)
	if state == State.THROW:
		_release_throw()
	elif state == State.THROWN:
		var thrower := _fighter(_grab_partner_slot)
		if thrower != null and thrower.state == State.THROW:
			thrower._release_throw()
		_grab_partner_slot = -1
	_end_attacker_combo()
	_vel.x = 0.0
	_vel.z = 0.0
	_clear_buffer()
	_enter(State.PHASE_TURN)
	_state_len = _phase_frames
	_move = null  # (an id of the old form's)
	_apply_form()
	_reset_slip()
	_gild_damage = 0.0
	if fresh:
		_set_health(tuning.max_health)
	event.emit(&"boss_phase_changed", {"slot": slot, "phase": boss_phase, "position": global_position})


## Health (permille of max) at which the next phase starts; -1 = none left.
func _next_phase_at() -> int:
	if _base_def != null and not _base_def.phase_defs.is_empty():
		var steps := Tuning.story.final_boss_phase_at
		return steps[boss_phase] if boss_phase < mini(steps.size(), _base_def.phase_defs.size()) else -1
	return Tuning.story.general_health_drop_at if boss_phase == 0 and has_turn() else -1


# --- Emperor (docs/SPEC_story.md §10.3) ---------------------------------------

## The greatsword leaves his hand: latch where it will stand.
func _place_blade() -> void:
	var o := Tuning.boss.blade_plant_offset
	var fwd := _fwd()
	if target != null:  # he turns to it before he drives the sword in
		var to := Vector3(target.global_position.x - global_position.x, 0.0, target.global_position.z - global_position.z)
		if to.length_squared() > 0.01:
			fwd = to.normalized()
	var p := global_position + fwd.cross(Vector3.UP) * o.x + fwd * o.y
	p.y = 0.0
	var rim := maxf((director.arena_radius if director != null else INF) - Tuning.boss.blade_ring_margin, 0.0)
	_blade_at = p.normalized() * rim if p.length() > rim else p


## Where the planted greatsword stands (phase 1 on), for the visual.
func planted_blade_position() -> Vector3:
	return _blade_at


## The def the fighter was built with, whatever form it is in now.
func base_def() -> CharacterDef:
	return _base_def if _base_def != null else def


## States he can slip a hit from.
const SLIP_FROM: Array[int] = [State.IDLE, State.WALK]
## States a full stagger drops him to one knee from (a bite plays out first).
const KNEEL_FROM: Array[int] = [State.IDLE, State.WALK, State.DASH, State.ATTACK, State.CHARGE, State.CHARGE_END,
	State.TAUNT, State.RECOIL]


func _reset_slip() -> void:
	_slips = Tuning.boss.slip_rings if has_skill(&"slip") else 0
	_slip_refill = 0


## Slip rings left (0 without the skill).
func slips_left() -> int:
	return _slips


## Slip: a light strike finds him swaying aside, for a ring. Only from his
## feet with his hands free: never out of his own attack or a stun, never
## against heavies, charge smashes, ki or throws.
func _try_slip(hb: Hitbox) -> bool:
	if not has_skill(&"slip") or _slips <= 0 or not state in SLIP_FROM or is_airborne() \
			or not hb.is_melee or hb.is_throw or hb.move.is_heavy or hb.move.is_charge_strike() \
			or not hb.move.grants_hit_ki:  # (a super's first hit)
		return false
	_slips -= 1
	_slip_refill = 0
	_clear_buffer()
	_end_attacker_combo()
	_dodge_chain = 0
	_dodge_kind = DodgeKind.DODGE
	_dodge_queued_btn = 0
	_counter_frames = 0
	_dodge_dir = InputFrame.Dodge.LEFT if _slips % 2 == 0 else InputFrame.Dodge.RIGHT
	_enter(State.DODGE)
	# (The strike that missed is still out: the sway's own frames start late.)
	_invuln_frames = maxi(_invuln_frames, tuning.dodge_invuln_start + tuning.sway_invuln_frames)
	event.emit(&"slip", {"slot": slot, "left": _slips, "position": global_position,
		"dodge": DODGE_NAMES[_dodge_dir], "attacker_slot": hb.attacker.slot if hb.attacker else -1})
	return true


func _tick_slip() -> void:
	if not has_skill(&"slip") or _slips <= 0 or _slips >= Tuning.boss.slip_rings:
		return
	_slip_refill += 1
	if _slip_refill >= Tuning.boss.slip_refill_frames:
		_slip_refill = 0
		_slips += 1


## Out of rings: winded, open to anything; the rings are back after it.
func _get_winded() -> void:
	_reset_slip()
	_clear_buffer()
	_vel.x = 0.0
	_vel.z = 0.0
	_stagger(Tuning.boss.slip_winded_frames)
	event.emit(&"winded", {"slot": slot, "position": global_position})


## His target is dodging this cut the right way, where it would have hit.
func _blade_dodged(m: MoveData) -> bool:
	if not has_skill(&"heavy_blade") or m.dodge_answers == 0 or _move_connected or target == null \
			or target.state != State.DODGE or target._dodge_kind != DodgeKind.DODGE \
			or not m.dodged_by(target._dodge_dir):
		return false
	var near := m.hitbox_offset.z - m.hitbox_radius
	return _flat_dist(target) >= near and _flat_dist(target) <= near + m.hitbox_length + 2.0 * m.hitbox_radius \
			+ target.tuning.body_radius + Tuning.boss.stand_ground_dodge_margin


## He missed and must pay for it: the count starts below zero, kept for
## `frames` more than usual.
func _give_ground(frames: int) -> void:
	_beaten_hits = -Tuning.boss.stand_ground_dodge_bonus
	_beaten_frames = Tuning.boss.stand_ground_forget_frames + frames


## Counts a clean plain blow on him (`heavy_blade`; not ki, not a super); true when it is one too many
## (BossTuning.stand_ground_hits) and he is on his feet to answer it.
func _stands_ground(hb: Hitbox) -> bool:
	if not has_skill(&"heavy_blade") or def.close_light == &"" or not hb.is_melee or not hb.move.grants_hit_ki:
		return false
	_beaten_hits += 1
	_beaten_frames = Tuning.boss.stand_ground_forget_frames
	if _beaten_hits < Tuning.boss.stand_ground_hits or is_airborne() or state == State.KNOCKDOWN \
			or state == State.THROWN:
		return false
	_beaten_hits = 0
	_beaten_frames = 0
	return true


## Gilded (the Golden Emperor): nothing makes him flinch, he never guards or
## dodges, never freezes or gets thrown. What he takes (and each blow ducked
## perfectly) fills a stagger instead; full, he drops to one knee
## (GUARD_BREAK), where everything hurts more.
func is_gilded() -> bool:
	return has_skill(&"gilded")


## Down on one knee (Gilded).
func is_kneeling() -> bool:
	return is_gilded() and state == State.GUARD_BREAK


## Share of the stagger filled, 0..1 (Gilded).
func gild_ratio() -> float:
	return clampf(_gild_damage / Tuning.boss.gilded_stagger_damage, 0.0, 1.0) if is_gilded() else 0.0


## A blow landed for `dmg`: he keeps doing what he was doing (but lets go of a
## bitten victim, as every thrower does: a teammate can free it).
func _take_gilded(dmg: float) -> void:
	if state != State.GUARD_BREAK:
		_gild_damage += dmg


## The stagger is full and his feet are on the floor: down he goes.
func _tick_gilded() -> void:
	if not is_gilded() or _gild_damage < Tuning.boss.gilded_stagger_damage or is_airborne() \
			or not state in KNEEL_FROM:
		return
	_gild_damage = 0.0
	_clear_buffer()
	_vel.x = 0.0
	_vel.z = 0.0
	_stagger(Tuning.boss.gilded_kneel_frames)
	event.emit(&"kneel", {"slot": slot, "position": global_position})


func _tick_phase_turn() -> void:
	_set_ground_velocity(Vector3.ZERO)
	_face_target(_turn_step())
	_phase_frames = maxi(_phase_frames - 1, 0)
	if in_form_change():
		if def.fresh_health:
			_tick_golden_change()
		else:
			_tick_blade_change()
	if _phase_frames <= 0:
		_clear_buffer()
		_enter(State.IDLE)


## Has later forms (the final boss): his turns are scenes (SPEC_story §10.3).
func _changes_form() -> bool:
	return _base_def != null and not _base_def.phase_defs.is_empty()


## Taking his next form right now: MatchDirector.in_scene holds everyone else.
func in_form_change() -> bool:
	return state == State.PHASE_TURN and _changes_form() and _phase_frames > Tuning.boss.change_grace_frames


## The scene is over but he stands a moment longer, still untouchable: time to
## fetch the health orb he dropped.
func in_change_grace() -> bool:
	return state == State.PHASE_TURN and _changes_form() and not in_form_change()


## Sword to Dragon Hand: the sword goes into the floor, he walks past it.
func _tick_blade_change() -> void:
	var b := Tuning.boss
	if _state_frame == b.blade_plant_frame:
		event.emit(&"blade_planted", {"slot": slot, "position": _blade_at})
		_shove_everyone(b.blade_shove_speed, b.blade_shove_reach)
	elif _state_frame == b.blade_knuckle_frame:
		event.emit(&"knuckles", {"slot": slot, "position": global_position})
	var walked := _state_frame - b.blade_release_frame
	if walked >= 0 and walked < b.blade_walk_frames and not _lunge_room_taken():
		_set_ground_velocity(_fwd() * b.blade_walk_speed)


## Someone stands right in front of him: he stops short.
func _lunge_room_taken() -> bool:
	return target != null and Vector2(target.global_position.x - global_position.x,
			target.global_position.z - global_position.z).length() < Tuning.boss.blade_plant_offset.length() + 1.0


## Dragon Hand to Golden Emperor. Here he never leaves his spot: the leap into
## the mountain of gold and out of it is drawn (BossChange), like an entry leap.
func _tick_golden_change() -> void:
	var b := Tuning.boss
	var beat := &""
	match _state_frame:
		b.golden_wave_frame:
			beat = &"fire_wave"
			_shove_everyone(b.golden_wave_speed, INF)
		b.golden_leap_frame: beat = &"hoard_leap"
		b.golden_dive_frame: beat = &"hoard_dive"
		b.golden_rumble_frame: beat = &"hoard_rumble"
		b.golden_burst_frame: beat = &"hoard_burst"
		b.golden_land_frame: beat = &"hoard_land"
	if beat != &"":
		event.emit(beat, {"slot": slot, "position": global_position})


## Everyone else within `reach` m slides away from him at `speed`, unhurt.
func _shove_everyone(speed: float, reach: float) -> void:
	if director == null:
		return
	for f in director.fighters:
		if f == self or f._is_down() or f.is_entering():
			continue
		var away := Vector3(f.global_position.x - global_position.x, 0.0, f.global_position.z - global_position.z)
		if away.length() > reach:
			continue
		away = away.normalized() if away.length_squared() > 0.0001 else _fwd()
		f._be_shoved(away * speed)


func _be_shoved(push: Vector3) -> void:
	if state == State.KNOCKDOWN or state == State.WAKEUP or is_airborne():
		_vel.x = push.x
		_vel.z = push.z
		return
	if state == State.THROWN or state == State.THROW:
		return
	_recoil(Tuning.boss.scene_shove_frames, push)


func _add_heat(amount: int) -> void:
	if amount <= 0 or not has_skill(&"furnace"):
		return
	_heat = mini(_heat + amount, heat_max())
	_heat_cool_delay = Tuning.boss.heat_cool_delay_frames
	_heat_cool_tick = 0


func _tick_heat() -> void:
	if not has_skill(&"furnace") or _heat <= 0:
		return
	if state == State.VENT or state == State.PHASE_TURN:
		return
	if state == State.ATTACK and _move != null and _move.heat_gain > 0:
		return
	if _heat_cool_delay > 0:
		_heat_cool_delay -= 1
		return
	_heat_cool_tick += 1
	if _heat_cool_tick >= Tuning.boss.heat_cool_per_frames:
		_heat_cool_tick = 0
		_heat = maxi(_heat - 1, 0)


func _enter_vent() -> void:
	_clear_buffer()
	_vel.x = 0.0
	_vel.z = 0.0
	_enter(State.VENT)
	_state_len = Tuning.boss.stoked_vent_frames if boss_phase >= 1 else Tuning.boss.vent_frames
	event.emit(&"vent_start", {"slot": slot, "position": global_position})


func _tick_vent() -> void:
	_set_ground_velocity(Vector3.ZERO)
	var rem := maxi(_state_len - _state_frame, 0)
	_heat = roundi(float(heat_max()) * float(rem) / float(maxi(_state_len, 1)))
	if _state_frame >= _state_len:
		_heat = 0
		_heat_cool_delay = 0
		_heat_cool_tick = 0
		_enter(State.IDLE)


## True while a TARGET tap's manual lock holds the current target.
func is_target_locked() -> bool:
	return _target_locked


## True while free roam is toggled on (see the header).
func is_free_roaming() -> bool:
	return _free_roam




## Horizontal velocity in fighter space, m/s (x = strafe right, y = forward
## along the facing): which way a walk is going (FighterVisual's stride).
func walk_direction() -> Vector2:
	return Vector2(_vel.dot(_right()), _vel.dot(_fwd()))


## Frames TARGET has been held in a row (0 = not held), capped at
## targeting.free_roam_hold_frames, where free roam toggles (HUD hold ring).
func target_hold_frames() -> int:
	return _target_hold


## Free roam soft target (null when none, or not free roaming).
func soft_target() -> Fighter:
	return _fighter(_soft_target_slot) if _free_roam else null


## Who attacks track and shots aim at: the soft target while free roaming
## (null = straight ahead), else `target`.
func aim_target() -> Fighter:
	return soft_target() if _free_roam else target


## The enemy Targeting.pick_auto would choose from scratch (null if none).
func best_target() -> Fighter:
	if director == null:
		return null
	return _fighter(Targeting.pick_auto(global_position, _fwd(), _target_candidates(), -1, null,
		_stick_intent(_input.move())))


## Auto re-pick now (drops a manual lock, restarts the check timer). Keeps
## the current target when no enemy is targetable.
func retarget_auto() -> void:
	_target_locked = false
	_retarget_timer = Tuning.targeting.retarget_check_frames
	if director == null:
		return
	var keep := -1 if _target_lost() else target.slot
	var intent := _stick_intent(_input.move())
	var pick := _fighter(Targeting.pick_auto(global_position, _fwd(), _target_candidates(), keep, null, intent))
	if pick != null:
		target = pick


func is_airborne() -> bool:
	return global_position.y > 0.0 or _vel.y > 0.0


## Ticks until a fighter falling free (FighterTuning.gravity, as
## _apply_motion steps it) lands; 0 on the ground. For the presentation.
func frames_to_land() -> int:
	if is_illusion():
		# It copies its phantom's height, not the speed: it lands when they do.
		var o := _fighter(illusion_of)
		return o.frames_to_land() if o != null else 0
	if not is_airborne():
		return 0
	var rate := float(Tuning.match_rules.tick_rate)
	var g := maxf(tuning.gravity, 0.001)
	var v := _vel.y - g / rate * 0.5  # gravity is added before the step
	return maxi(ceili((v + sqrt(v * v + 2.0 * g * maxf(global_position.y, 0.0))) / g * rate), 1)


func in_vanish_battle() -> bool:
	return _vanish_battle != null and _vanish_battle.active


## The MoveData being performed (null outside the Attack state).
func current_move() -> MoveData:
	return _move if state == State.ATTACK else null


## Visual pose id: the move's pose in Attack, dodge kind in Dodge, else the
## state name.
func has_skill(skill: StringName) -> bool:
	return def != null and def.has_skill(skill)


func has_turn() -> bool:
	return def != null and not def.skills.is_empty()


func boss_phase_index() -> int:
	return boss_phase


func heat() -> int:
	return _heat


func heat_max() -> int:
	return Tuning.boss.stoked_heat_max if boss_phase >= 1 else Tuning.boss.heat_max


func heat_ratio() -> float:
	if not has_skill(&"furnace"):
		return 0.0
	return clampf(float(_heat) / float(maxi(heat_max(), 1)), 0.0, 1.0)


func is_venting() -> bool:
	return state == State.VENT


func is_furnace_low() -> bool:
	return _furnace_low


func grabbed_victim_slot() -> int:
	return _grab_partner_slot if _grabbed_victim() != null else -1


func hold_kind() -> StringName:
	return _move.hold_kind if state == State.THROW and _move != null else &""


func hold_stage() -> int:
	return _hold_stage


func hold_struggles() -> int:
	return _hold_struggles


func is_holding() -> bool:
	return state == State.THROW and _hold_remaining > 0


func is_held_in_hold() -> bool:
	if state != State.THROWN:
		return false
	var t := _fighter(_grab_partner_slot)
	return t != null and t.is_holding() and t.grabbed_victim_slot() == slot


func throw_chain_count() -> int:
	return _throw_chain_count


## BLAST is the Belt lasso: Heel turn, with the aim target near enough for it.
func can_lasso() -> bool:
	return has_skill(&"iron_grip") and boss_phase >= 1 and def.move(LASSO_MOVE) != null \
			and _in_strike_range(def.move(LASSO_MOVE))


## Belt lasso: how far in the caught victim is, 0 (where it was caught, the
## belt taut) .. 1 (arm's length); -1 = nobody on the belt.
func lasso_reel_ratio() -> float:
	if state != State.THROW or _move == null or _move.hold_kind != &"lasso" or _grabbed_victim() == null:
		return -1.0
	return clampf(float(_hold_tick) / maxi(_move.hold_frames, 1), 0.0, 1.0)


## Plate (Bulwark): the piece a hit of MoveData.Height `h` lands on.
static func plate_piece_for(h: int) -> int:
	match h:
		MoveData.Height.HIGH:
			return PIECE_HELM
		MoveData.Height.LOW:
			return PIECE_GREAVES
	return PIECE_BREAST


## Points left on armour piece `piece` (0 = broken, or no Plate skill).
func plate_points(piece: int) -> int:
	return _plates[piece] if piece >= 0 and piece < _plates.size() else 0


## Full points of a piece for this fighter (0 without the Plate skill).
func plate_max() -> int:
	if not has_skill(&"plates"):
		return 0
	var pts := Tuning.boss.plate_points
	if balanced_general:
		pts = maxi(roundi(pts * Tuning.boss.balanced_plate_points_scale), 1)
	return pts


## Stripped (Bulwark's turn): plates gone, no armour, faster.
func is_stripped() -> bool:
	return has_skill(&"plates") and boss_phase >= 1


## Frames left in which HEAVY cancels into the heavy (Shrug).
func shrug_window() -> int:
	return _shrug_frames


## Rend (Clawer): frenzy points (0 without the skill) and their cap.
func frenzy() -> int:
	return _frenzy


func frenzy_max() -> int:
	return Tuning.boss.frenzy_max if has_skill(&"rend") else 0


func frenzy_ratio() -> float:
	var top := frenzy_max()
	return clampf(float(_frenzy) / float(top), 0.0, 1.0) if top > 0 else 0.0


## Feral (Clawer's turn): frenzy no longer cools, whiffs cost more.
func is_feral() -> bool:
	return has_skill(&"rend") and boss_phase >= 1


## The current move has touched someone (hit or blocked), for the visual.
func move_connected() -> bool:
	return _move_connected and state == State.ATTACK


## Extra recovery frames of the current move (a Feral whiff), for the visual.
func recovery_extra() -> int:
	return _recovery_extra if state == State.ATTACK else 0


## Mid dash-through (Cross-up, Crosswind): bodies don't push it apart.
func is_dashing_through() -> bool:
	if state != State.ATTACK or _move == null or _move.dash_through <= 0.0:
		return false
	return _state_frame >= _move.lunge_start and _state_frame < _move.lunge_start + _move.lunge_frames


## A hollow copy left by a phantom (illusion_of), not a fighter of its own.
func is_illusion() -> bool:
	return illusion_of >= 0


## Unmasked (Phantom's turn): teleports leave illusions, veils cost less,
## reappearing takes longer.
func is_unmasked() -> bool:
	return has_skill(&"veil") and boss_phase >= 1


## Frames until the Phantom can veil again.
func veil_cooldown_left() -> int:
	return _veil_cooldown


func veil_cost() -> float:
	var bt := Tuning.boss
	return (bt.unmasked_veil_cost_bars if is_unmasked() else bt.veil_cost_bars) * tuning.ki_bar_size


## Where a vanished fighter is about to stand (Vector3 on the floor), or null:
## its shadow shows there first. Teleports: only a phantom's; blinks and
## Cloak drags: once the spot is latched.
func reappear_spot() -> Variant:
	if not is_vanished():
		return null
	match state:
		State.TELEPORT:
			if not has_skill(&"veil"):
				return null
			var a := _tp_anchor()
			if _tp_kind == TeleportKind.AIR_SMASH and _can_ride(a):
				return Vector3(a.global_position.x, 0.0, a.global_position.z)
			return _reappear_point()
		State.ATTACK:
			return _leap_to if _blink_latched else null
		State.THROW:
			return _leap_to
	return null


## Walk speed, Stripped's boost and the frost's drag included.
func walk_speed() -> float:
	return tuning.walk_speed * (Tuning.boss.stripped_walk_speed_mult if is_stripped() else 1.0) \
			* (1.0 - Tuning.boss.frost_walk_slow * frost_ratio())


## Aegis (Warden): where its shield is.
func shield_place() -> Shield:
	return _shield as Shield


## The shield is on the arm: it guards and reflects.
func shield_up() -> bool:
	return _shield == Shield.HELD


func shield_cracks() -> int:
	return _shield_cracks


## Unbound (Warden's turn): no shield, faster palms, ice in its place.
func is_unbound() -> bool:
	return has_skill(&"aegis") and boss_phase >= 1


## Ki stored by the Absorbing ward so far (0 outside it).
func ward_stored() -> int:
	return _ward_stored if state == State.ATTACK else 0


## The Absorbing ward is up right now (ki meeting its front is stored).
func is_warding() -> bool:
	return state == State.ATTACK and _move != null and _move.absorbs_ki and _in_shield_window()


## In a stance where a strike only sets off the answer: the counter stance, or
## Judgement.
func in_counter_stance() -> bool:
	return state == State.COUNTER or _in_judgement()


## Frost gauge (0..1), whoever the fighter is.
func frost_ratio() -> float:
	return clampf(float(_frost) / float(maxi(Tuning.boss.frost_max, 1)), 0.0, 1.0)


func frost() -> int:
	return _frost


func is_frozen() -> bool:
	return state == State.FROZEN


## No frost sticks for now (frozen, or just out of the ice).
func is_frost_immune() -> bool:
	return _frost_immune > 0


func armor_left() -> int:
	return _armor_left


func current_pose() -> StringName:
	match state:
		State.ATTACK:
			if _move.pose == &"furnace":
				return &"furnace_low" if _furnace_low else &"furnace_high"
			# A held smash already winds up for the way it would be released.
			var aimed := _aimed_smash(_move) if _charging else -1
			return def.move(_move.smash_variants[aimed]).pose if aimed >= 0 else _move.pose
		State.DODGE:
			return DODGE_NAMES[_dodge_dir]
		State.GUARD:
			return GUARD_POSE_NAMES[_guard_pose]
		State.DEFLECT:
			return &"deflect_r" if _deflect_right else &"deflect_l"
		State.KNOCKDOWN, State.KO, State.DOWNED, State.OUT:
			return &"knockdown" if _land_frame >= 0 else &"launched"
	return STATE_NAMES[state]


func state_frame() -> int:
	return _state_frame


## Charge of the current charge strike, 0..1 (0 when not in one).
func charge_ratio() -> float:
	if state != State.ATTACK or not _move.is_charge_strike():
		return 0.0
	return clampf(_charge / float(_move.charge_max_frames), 0.0, 1.0)


## Momentum gauge, 0..1 (see _momentum).
func momentum() -> float:
	return _momentum


## Charge frames gained per held frame: 1, faster with momentum.
func charge_rate() -> float:
	return lerpf(1.0, tuning.momentum_charge_rate_max, _momentum)


## Ki charge: past the wind-up, ki is filling.
func is_gaining_ki() -> bool:
	return state == State.CHARGE and _state_frame > tuning.charge_windup_frames


## Passive regen applies this frame: below the cap, not charging, not firing a
## ki blast, not being punished (FighterTuning.ki_regen_per_frame). Stateless: ki + state decide.
func is_regenerating_ki() -> bool:
	if tuning.ki_regen_per_frame <= 0.0 or is_ko():
		return false
	if ki >= tuning.ki_regen_cap_bars * tuning.ki_bar_size:
		return false
	match state:
		State.CHARGE, State.HITSTUN, State.KNOCKDOWN, State.KO, State.OUT, \
		State.DOWNED, State.THROWN, State.GUARD_BREAK, State.ENTERING, State.FROZEN:
			return false
		State.ATTACK:
			return _move == null or _move.spawn_kind != &"ki_blast"
	return true


func _tick_ki_regen() -> void:
	if not is_regenerating_ki():
		return
	var cap := minf(tuning.ki_regen_cap_bars * tuning.ki_bar_size, ki_max())
	_add_ki(minf(tuning.ki_regen_per_frame, cap - ki))


## Frames left of the ki charge release lag (0 = none).
func charge_lag_left() -> int:
	return _charge_lag


## Frames until DASH works again (0 = ready).
func dash_cooldown_left() -> int:
	return _dash_cooldown


## DASH would start a dash from neutral now (cooldown over, no release lag).
func can_dash() -> bool:
	return _dash_cooldown == 0 and _charge_lag == 0


## 0 startup, 1 travel (dash attack window), 2 end lag; -1 when not dashing.
func dash_phase() -> int:
	if state != State.DASH:
		return -1
	return dash_phase_for(tuning, _state_frame)


## dash_phase() on dash state frame `f` with tuning `t` (tools, previews).
static func dash_phase_for(t: FighterTuning, f: int) -> int:
	if f <= t.dash_startup_frames:
		return 0
	return 1 if f <= t.dash_startup_frames + t.dash_frames else 2


## Dash speed (m/s) on dash state frame `f` (frame 0 = the entry tick).
func dash_speed_at(f: int) -> float:
	return dash_speed_for(tuning, f)


## dash_speed_at() with tuning `t` (tools, previews).
static func dash_speed_for(t: FighterTuning, f: int) -> float:
	if f <= 0:
		return 0.0
	if f <= t.dash_startup_frames:
		return t.dash_speed * f / float(t.dash_startup_frames)
	var lag_from := t.dash_startup_frames + t.dash_frames
	if f <= lag_from:
		return t.dash_speed
	if f > lag_from + t.dash_end_lag_frames:
		return 0.0
	return t.dash_speed * (lag_from + t.dash_end_lag_frames - f) / float(t.dash_end_lag_frames)


## Ground covered (m) by the first `frames` dash frames.
func dash_distance(frames: int) -> float:
	var d := 0.0
	for f in range(1, frames + 1):
		d += dash_speed_at(f)
	return d / Tuning.match_rules.tick_rate


## Ground covered when the dash attack window closes (its latest start).
func dash_travel_distance() -> float:
	return dash_distance(tuning.dash_startup_frames + tuning.dash_frames)


## Earliest dash frame in the dash attack window by which `dist` is covered
## (the window's last frame if it never is).
func dash_frames_to_cover(dist: float) -> int:
	var last := tuning.dash_startup_frames + tuning.dash_frames
	for f in range(tuning.dash_startup_frames + 1, last + 1):
		if dash_distance(f) >= dist:
			return f
	return last


## True while holding a charge strike at its charge frame.
func is_charging_strike() -> bool:
	return state == State.ATTACK and _charging and _state_frame >= _move.charge_frame


## The current move starts a string (its first hit can be guard-vanished).
func move_opens_string() -> bool:
	return state == State.ATTACK and _move_opens_string


## Frames before a melee hit in which a clean GUARD press vanishes; tightens
## as health drops.
func guard_vanish_window() -> int:
	var r := health_ratio()
	if r < tuning.guard_vanish_critical_ratio:
		return tuning.guard_vanish_window_critical
	if r < tuning.guard_vanish_hurt_ratio:
		return tuning.guard_vanish_window_hurt
	return tuning.guard_vanish_window


func frames_since_guard_press() -> int:
	return _since_guard_press


func dodge_kind() -> DodgeKind:
	return _dodge_kind as DodgeKind


## Frames spent lying on the ground in the current knockdown; -1 otherwise.
func lying_frames() -> int:
	if state != State.KNOCKDOWN or _land_frame < 0:
		return -1
	return _state_frame - _land_frame


## 0 startup, 1 active, 2 recovery; -1 when not attacking.
func attack_phase() -> int:
	if state != State.ATTACK:
		return -1
	if _state_frame < _move.startup:
		return 0
	return 1 if _state_frame < _move.startup + _move.active else 2


func dodge_direction() -> int:
	return _dodge_dir if state == State.DODGE else InputFrame.Dodge.NONE


## Low pose (0..DUCK_VARIANTS-1) of the current or last duck.
func duck_variant() -> int:
	return _duck_variant


func current_move_serial() -> int:
	return _move_serial


## Body color: body_color, or the character's own outside a match.
func tint() -> Color:
	if def != null and def.fresh_health:
		return def.color  # another body: not the colour the match gave the first
	if body_color.a > 0.0:
		return body_color
	return def.color if def else Color.WHITE


# =============================================================================
# Combat interface (called by CombatSystem)
# =============================================================================

func get_active_hitboxes() -> Array[Hitbox]:
	var out: Array[Hitbox] = []
	if is_illusion():
		return out  # never deals damage
	if state == State.THROW and _move != null and _move.hold_kind == &"swing" \
			and _hold_remaining > 0 and _move.spawn_move != null:
		var sm := _move.spawn_move
		var shb := Hitbox.new()
		shb.source = self
		shb.attacker = self
		shb.move = sm
		shb.hit_id = _move_serial * 256 + 1 + (_hold_tick / maxi(Tuning.boss.giant_swing_sweep_interval, 1))
		shb.forward = _fwd()
		shb.right = _right()
		shb.a = global_position + Vector3.UP * 1.0
		shb.b = shb.a
		shb.radius = Tuning.boss.giant_swing_sweep_radius
		shb.origin = global_position
		shb.damage_mult = damage_dealt_mult
		shb.is_melee = false
		shb.radial = true
		shb.hits_allies = true
		shb.single_target = false
		out.append(shb)
		return out
	if state != State.ATTACK or not _move.is_active_frame(_state_frame):
		return out
	var m := _move
	var hb := Hitbox.new()
	hb.source = self
	hb.attacker = self
	hb.move = m
	var sub := 0
	if m.multi_hit_interval > 0:
		sub = (_state_frame - m.startup) / m.multi_hit_interval
	hb.hit_id = _move_serial * 256 + sub
	hb.forward = _fwd()
	hb.right = _right()
	hb.a = global_position + _to_world3(m.hitbox_offset)
	hb.b = hb.a + hb.forward * m.hitbox_length
	hb.radius = m.hitbox_radius
	hb.origin = global_position
	hb.damage_mult = _damage_mult * damage_dealt_mult
	hb.is_throw = m.is_throw
	hb.is_melee = not m.is_throw
	hb.single_target = m.is_throw or m.single_target
	hb.radial = m.radial
	hb.opens_string = _move_opens_string and sub == 0
	hb.z_counterable = m.z_counterable and sub == 0
	hb.stun_frames = m.stagger_frames
	if m.is_charge_strike():
		var t := tuning
		var r := charge_ratio()
		hb.charge = r
		hb.damage_mult *= lerpf(1.0, m.charge_damage_mult, r)
		hb.guard_ki_mult = lerpf(1.0, m.charge_guard_mult, r)
		if r >= t.charge_stun_ratio:
			var k := clampf((r - t.charge_stun_ratio) / maxf(1.0 - t.charge_stun_ratio, 0.0001), 0.0, 1.0)
			hb.stun_frames = maxi(hb.stun_frames, roundi(lerpf(t.charge_stun_frames_min, t.charge_stun_frames_max, k)))
		hb.breaks_wrong_guard = t.charge_breaks_guard and r >= t.charge_break_ratio
		hb.short_charge = m.is_short_charge(r)
		hb.knockdown_ok = not hb.short_charge
	hb.loop_group = m.loop_group if hb.knockdown_ok or not m.knockdown else m.loop_group_weak
	if m.swing_deg != Vector2.ZERO:
		_swing(hb, m)
	out.append(hb)
	return out


## MoveData.swing_deg: `hb` at every angle the weapon passes this frame, no
## more than Tuning.boss.swing_step_deg apart (a fast cut leaves no gaps).
func _swing(hb: Hitbox, m: MoveData) -> void:
	var per_frame := (m.swing_deg.y - m.swing_deg.x) / float(maxi(m.active, 1))
	var from := m.swing_deg.x + per_frame * float(_state_frame - m.startup)
	var steps := maxi(ceili(absf(per_frame) / Tuning.boss.swing_step_deg), 1)
	var hub := global_position + Vector3.UP * m.hitbox_offset.y
	for i in steps + 1:
		var at := DetMath.deg_to_rad(from + per_frame * float(i) / float(steps))
		var way := hb.forward * DetMath.cos(at) + hb.right * DetMath.sin(at)
		var a := hub + way * m.hitbox_offset.z
		var b := a + way * m.hitbox_length
		if i == 0:
			hb.a = a
			hb.b = b
		else:
			hb.fan.append(a)
			hb.fan.append(b)


func on_hitbox_contact(hb: Hitbox, _victim: Fighter, outcome: Contact) -> void:
	super.on_hitbox_contact(hb, _victim, outcome)
	if outcome == Contact.HIT or outcome == Contact.BLOCKED:
		_move_connected = true
	if outcome == Contact.HIT:
		_move_hit = true


## Hurtbox capsule [a: Vector3, b: Vector3, radius: float], or [] when the
## fighter can't be touched at all. Invulnerability is checked later in
## receive_hit() so that perfect dodges can still be detected.
func get_hurtbox() -> Array:
	if is_vanished() or sim_dead or _is_down() or state == State.ENTERING or state == State.PHASE_TURN:
		return []
	if state == State.KNOCKDOWN and _land_frame >= 0:
		return []
	var h := tuning.body_height
	if state == State.DODGE and _dodge_dir == InputFrame.Dodge.FORWARD \
			and (_state_frame >= tuning.perfect_dodge_frames or not _dodge_perfect_armed or _perfect_dodged):
		h = tuning.duck_height
	elif state == State.KNOCKDOWN:
		h = tuning.lying_height
	elif state == State.ATTACK and _move.low_profile:
		h = tuning.duck_height
	var r := tuning.body_radius
	h = maxf(h, r * 2.0)
	var base := global_position
	return [base + Vector3.UP * r, base + Vector3.UP * (h - r), r]


## Apply a hitbox that overlapped this fighter. Returns the Contact outcome.
func receive_hit(hb: Hitbox) -> Contact:
	if is_illusion():
		return _pop_illusion(hb)
	if hb.attacker != null and hb.attacker != self:
		_last_attacker_slot = hb.attacker.slot
	if hb.source == hb.attacker and hb.attacker.state == State.THROWN:
		return Contact.NONE  # grabbed this tick, before its own hit resolved
	# Low grabs (Leg pick) cannot be ducked: forward dodge gives neither
	# perfect dodge nor dodge invulnerability against them (backflip/sway do).
	var low_grab_beats_duck := hb.is_throw and hb.move != null \
			and hb.move.height == MoveData.Height.LOW \
			and state == State.DODGE and _dodge_kind == DodgeKind.DODGE \
			and _dodge_dir == InputFrame.Dodge.FORWARD
	# The wrong dodge for the move (MoveData.dodge_answers) gives neither, too.
	var dodge_beaten := low_grab_beats_duck or (state == State.DODGE and _dodge_kind == DodgeKind.DODGE \
			and hb.move != null and not hb.move.dodged_by(_dodge_dir))
	if not dodge_beaten and state == State.DODGE and _dodge_kind == DodgeKind.DODGE \
			and _state_frame < tuning.perfect_dodge_frames:
		if _perfect_dodged:
			return Contact.NONE
		if _dodge_perfect_armed:
			_perfect_dodged = true
			_on_perfect_dodge(hb)
			return Contact.PERFECT_DODGE
	if (not dodge_beaten and is_invulnerable()) or _invuln_frames > 0 or get_hurtbox().is_empty():
		return Contact.NONE
	# Overlapping fire patches burn as one.
	if hb.source is Hazard and (hb.source as Hazard).shape == Hazard.Shape.PATCH:
		if _burn_wait > 0:
			return Contact.NONE
		_burn_wait = (hb.source as Hazard).hit_interval_frames
	if hb.is_throw:
		if hb.z_counterable and _guard_result_for(hb) >= 0 and _try_guard_vanish(hb):
			return Contact.NONE
		return Contact.THROW if _try_grabbed(hb) else Contact.NONE
	# Before the lock breaks: tanked, it doesn't free a grabbed victim either.
	# (Judgement's stance answers it instead.)
	if not _in_judgement() and _try_ultimate_armor(hb):
		return Contact.BLOCKED
	# Asked before the lock breaks: a third fighter's hit frees it to IDLE first.
	var could_veil := _can_veil()
	_break_lock_by(hb.attacker)
	if state == State.THROW:
		_release_throw()
	if _try_judgement(hb):
		return Contact.BLOCKED
	if _try_shield_ki(hb):
		return Contact.NONE  # stored by the ward, or on its way back
	if _try_guard_deflect(hb):
		return Contact.NONE  # batted away
	if _try_counter_guard(hb):
		return Contact.BLOCKED
	var res := _guard_result_for(hb)
	if res >= 0:
		if _try_guard_vanish(hb):
			return Contact.NONE
		if res != MoveData.GuardResult.UNBLOCKABLE:
			_take_blocked(hb, res)
			return Contact.BLOCKED
	if could_veil and _try_veil(hb):
		return Contact.NONE
	if _try_slip(hb):
		return Contact.NONE
	var plate := _try_plate(hb)
	if plate == PlateResult.HELD:
		return Contact.BLOCKED
	if plate != PlateResult.BROKE and _try_armor(hb):  # the breaking hit lands in full
		return Contact.BLOCKED
	_take_hit(hb)
	return Contact.HIT


# =============================================================================
# States
# =============================================================================

func _enter(s: State) -> void:
	var prev := state
	state = s
	_state_frame = 0
	_air_hold_frames = 0
	_blinking = false
	_blink_latched = false
	_blink_hold = 0
	if s != State.ATTACK:
		_damage_mult = 1.0
		_charging = false
	if s != State.KNOCKDOWN:
		_bounce_pending = false
	if s != State.GUARD_BREAK:
		_guard_crashed = false
	if s != State.DODGE:
		_dodge_perfect_armed = false
		_perfect_dodged = false
	if prev == State.REVIVE and s != State.REVIVE and _revive_target_slot >= 0:
		_stop_reviving()
	if s != State.CHARGE_END and s != State.GUARD:
		_charge_lag = 0
	if prev == State.DASH and s != State.DASH:
		_dash_cooldown = tuning.dash_cooldown_frames
	if prev == State.VENT and s != State.VENT:
		_heat = 0
		_heat_cool_delay = 0
		_heat_cool_tick = 0
	if prev == State.THROW and s != State.THROW:
		_hold_remaining = 0
		_hold_tick = 0
		_hold_stage = 0
		_hold_struggles = 0
		_throw_chain_count = 0
	if prev == State.THROWN and s != State.THROWN and s != State.KNOCKDOWN \
			and s != State.KO and s != State.DOWNED:
		global_position.y = 0.0
	if _quick_turn_left > 0 and s != State.IDLE and s != State.WALK:
		_set_yaw(_yaw - _quick_turn_step() * _quick_turn_left)
		_quick_turn_left = 0
	if prev != s or s == State.ATTACK or s == State.HITSTUN:
		state_changed.emit(STATE_NAMES[s])


func _tick_neutral() -> void:
	if has_skill(&"furnace") and _heat >= heat_max():
		_enter_vent()
		return
	if has_skill(&"slip") and _slips <= 0:
		_get_winded()
		return
	_face_target(_turn_step())
	if _free_roam and _quick_turn_buf > 0 and _quick_turn_left == 0:
		_quick_turn_buf = 0
		_quick_turn_left = tuning.free_roam_quick_turn_frames
	if _try_actions(true):
		return
	var m := _input.move()
	if is_free_roaming():
		_free_roam_walk(m)
		return
	if m.is_zero_approx():
		if state != State.IDLE:
			_enter(State.IDLE)
		return
	if state != State.WALK:
		_enter(State.WALK)
	_set_ground_velocity(_to_world2(m) * walk_speed())


## God Hand tank controls: stick x turns, stick y walks along the facing.
func _free_roam_walk(m: Vector2) -> void:
	if _quick_turn_left > 0:
		_set_yaw(_yaw - _quick_turn_step())
		_quick_turn_left -= 1
		if state != State.IDLE:
			_enter(State.IDLE)
		return
	var turn := DetMath.deg_to_rad(tuning.free_roam_turn_speed_deg) / Tuning.match_rules.tick_rate
	_set_yaw(_yaw - m.x * turn)
	if is_zero_approx(m.y):
		if state != State.IDLE:
			_enter(State.IDLE)
		return
	if state != State.WALK:
		_enter(State.WALK)
	var speed := walk_speed() * (m.y if m.y > 0.0 else m.y * tuning.free_roam_back_speed_ratio)
	_set_ground_velocity(_fwd() * speed)


func _quick_turn_step() -> float:
	return PI / maxi(tuning.free_roam_quick_turn_frames, 1)


## Shared action table for Idle/Walk/Guard. Returns true if a new state began.
## During a ki charge release lag only a dodge is allowed (see _tick_charge_end).
func _try_actions(allow_guard: bool) -> bool:
	if _try_dodge():
		return true
	if _charge_lag > 0:
		return false
	if _try_teleport():
		return true
	if _consume(InputFrame.Btn.THROW):
		if _start_throw():
			return true
	if allow_guard and _consume(InputFrame.Btn.TAUNT):
		if _try_start_revive():
			return true
		_enter(State.TAUNT)
		event.emit(&"taunt", {"slot": slot})
		return true
	if _consume_special():
		if _try_special():
			return true
	if _consume(InputFrame.Btn.BLAST):
		if can_lasso() and _start_move_id(LASSO_MOVE):
			return true
		if _try_ki_blast():
			return true
	if _consume(InputFrame.Btn.HEAVY):
		if _heavy_height == MoveData.Height.LOW and _try_air_smash():
			return true
		var h_id := _heavy_for_stick()
		var h_move := def.move(h_id)
		var ranged_heavy := h_move != null and (h_move.spawn_kind != &"" or h_move.is_throw
				or h_move.leap_height > 0.0 or h_move.dash_through > 0.0 or _in_strike_range(h_move))
		if not ranged_heavy and not _in_close_range() and _try_ki_blast(InputFrame.Btn.HEAVY):
			return true
		return _start_move_id(h_id)
	if _consume(InputFrame.Btn.LIGHT):
		return _start_move_id(_opening_light())
	if _consume(InputFrame.Btn.JUMP):
		_start_jump()
		return true
	if _dash_cooldown == 0 and _consume(InputFrame.Btn.DASH):
		_enter(State.DASH)
		return true
	if _input.is_held(InputFrame.Btn.CHARGE):
		_enter(State.CHARGE)
		return true
	if allow_guard and _input.is_held(InputFrame.Btn.GUARD) and not is_gilded():
		_enter_guard()
		return true
	return false


## Startup (ramping up) -> travel (dash attack window) -> end lag (braking,
## dodge only); see dash_speed_at. Leaving it starts the dash cooldown.
func _tick_dash() -> void:
	_face_target(_turn_step())
	if _try_dodge():
		return
	# LIGHT/HEAVY pressed in the startup stay buffered for the travel.
	if dash_phase() == 1 and (_consume(InputFrame.Btn.LIGHT) or _consume(InputFrame.Btn.HEAVY)):
		if _start_move_id(def.dash_attack):
			return
	if _state_frame > _dash_total_frames():
		_enter(State.IDLE)
		return
	_set_ground_velocity(_fwd() * dash_speed_at(_state_frame))


func _dash_total_frames() -> int:
	return tuning.dash_startup_frames + tuning.dash_frames + tuning.dash_end_lag_frames


func _start_jump() -> void:
	_enter(State.JUMP)
	_air_attack_used = false
	var m := _input.move()
	if is_free_roaming():
		m.x = 0.0
	_vel = _to_world2(m) * walk_speed()
	_vel.y = tuning.jump_velocity
	global_position.y = maxf(global_position.y, 0.001)


func _tick_jump() -> void:
	if _try_hijack_air_smash():
		return
	_face_target(_turn_step())
	if not _air_attack_used and _try_air_action():
		_air_attack_used = true


## Air version of _try_actions' attack overloads. Returns true if a move began.
func _try_air_action() -> bool:
	if _consume_special():
		return _try_special()
	if _consume(InputFrame.Btn.BLAST):
		return _try_ki_blast()
	if _consume(InputFrame.Btn.HEAVY):
		if _heavy_height == MoveData.Height.LOW and _try_air_smash():
			return true
		if not _in_close_range() and _try_ki_blast(InputFrame.Btn.HEAVY):
			return true
		return _start_move_id(def.jump_heavy if def.jump_heavy != &"" else def.jump_attack)
	if _consume(InputFrame.Btn.LIGHT):
		return _start_move_id(def.jump_attack)
	return false


func _tick_attack() -> void:
	var m := _move
	if _charging and _tick_charge_hold(m):
		return
	if _tick_hold_gate(m):
		return
	if _try_shrug_cancel():
		return
	var f := _state_frame
	if m.blink and f >= m.lunge_start and f < m.lunge_start + m.lunge_frames:
		_tick_blink(m, f)
		return
	var track := m.startup - tuning.attack_track_lock_frames if m.track_frames < 0 else m.track_frames
	if f <= track:
		_face_aim(_attack_turn_step())
	var lunging := f >= m.lunge_start and f < m.lunge_start + m.lunge_frames
	var riding := _tp_kind == TeleportKind.AIR_SMASH and m.id == def.air_smash and not _move_hit \
		and f < m.startup + m.active
	if lunging and m.leap_height > 0.0:
		_tick_leap(m, f)
	elif lunging and m.dash_through > 0.0:
		_tick_dash_through(m, f)
	elif riding and _ride_anchor():
		pass
	elif lunging and is_airborne():
		_vel = _dive_velocity(m)
		_driven = true
		_floating = true
	elif lunging:
		_set_ground_velocity(Vector3.ZERO if _lunge_arrived(m) else _fwd() * m.lunge_speed)
	elif is_airborne() and (m.air_hang_frames < 0 or f < m.air_hang_frames):
		_set_ground_velocity(Vector3.ZERO)
		_vel.y = 0.0
		_floating = true
	if m.feint_sway and f >= m.startup:
		_feint_sway()
		return
	if _try_charge_strike(m):
		return
	if f >= m.startup and f < m.startup + m.active and _blade_dodged(m):
		_give_ground(m.total() - f + (Tuning.boss.blade_stuck_frames if m.whiff_punish else 0))
	if f == m.startup + m.active and m.whiff_punish and not _move_connected:
		if is_feral():
			_recovery_extra = roundi(m.recovery * (Tuning.boss.feral_whiff_recovery_mult - 1.0))
		elif has_skill(&"heavy_blade"):
			_recovery_extra = Tuning.boss.blade_stuck_frames
			_give_ground(m.recovery + _recovery_extra)  # (open to anything)
			event.emit(&"blade_stuck", {"slot": slot,
				"position": global_position + _fwd() * (m.hitbox_offset.z + m.hitbox_length)})
	if m.spawn_kind != &"" and not _spawned and f >= m.spawn_frame:
		_spawned = true
		_spawn_from(m)
	elif _spawned and m.spawn_kind == &"hazard_ring" and m.spawn_count > 1 and m.spawn_interval > 0:
		# Avalanche: one more ring per stomp (spawn moves never skip frames).
		var k := f - m.spawn_frame
		if k > 0 and k % m.spawn_interval == 0 and k / m.spawn_interval < m.spawn_count:
			_spawn_ring(m, k / m.spawn_interval)
	if f == m.tell_frame(Tuning.boss.blade_tell_lead_frames):
		event.emit(&"blade_tell", {"slot": slot, "position": global_position,
			"sway": m.dodged_by(InputFrame.Dodge.LEFT)})
	if m.radial and m.heat_gain > 0 and f == m.startup:
		event.emit(&"flame_burst", {"slot": slot, "position": global_position, "radius": m.hitbox_radius})
	if m.radial and m.crushes_guard and f == m.startup:
		event.emit(&"clap", {"slot": slot, "position": global_position, "radius": m.hitbox_radius})
	if _move_hit and m.auto_next_on_hit != &"" and f >= m.startup + m.active:
		_start_move_id(m.auto_next_on_hit)
		return
	if _try_teleport():
		return
	# After a hit: only when it can go (else the press stays for the cancel).
	if _move_hit and _since_hit_landed <= tuning.teleport_hit_window and _heavy_height == MoveData.Height.LOW \
			and _buffered(InputFrame.Btn.HEAVY) and _air_smash_affordable():
		_consume(InputFrame.Btn.HEAVY)
		if _try_air_smash():
			return
	if f >= m.cancel_start and f <= m.cancel_end and (_move_hit or not m.cancel_requires_hit):
		if _try_cancel_into(m):
			return
	var end := m.total() + _recovery_extra
	# (No dodge out of a dash-through's run or a chain still to come: Crosswind.)
	if f >= end - tuning.dodge_cancel_recovery_frames and m.chain_next == &"" and not is_dashing_through() \
			and _try_dodge():
		return
	if f >= end:
		if m.chain_next != &"" and _start_move_id(m.chain_next):
			return
		if has_skill(&"furnace") and _heat >= heat_max():
			_enter_vent()
		else:
			_enter(State.JUMP if is_airborne() else State.IDLE)
		_air_attack_used = true


## Air lunge: along the facing, descending so it touches down at the
## target's feet (never rising: fighters don't fly). With no aim target
## (free roam, nobody in front) it touches down the lunge's own distance ahead.
func _dive_velocity(m: MoveData) -> Vector3:
	var speed := m.lunge_speed
	var reach := speed * m.lunge_frames / Tuning.match_rules.tick_rate
	var at := aim_target()
	if at != null:
		var d := at.global_position - global_position
		d.y = 0.0
		reach = d.length()
	var dir := _fwd() * reach + Vector3.DOWN * global_position.y
	return dir.normalized() * speed if dir.length_squared() > 0.0001 else _fwd() * speed


## MoveData.hold_gate: on the frame the hit (or spawn) would come out, wait
## while the starting button is still held, until it is released (the tapped
## move goes on) or held for charge_hold_frames (it becomes the charge strike).
## Returns true while the tick is consumed.
func _tick_hold_gate(m: MoveData) -> bool:
	if not m.hold_gate or m.charge_move == &"" or _move_btn == 0 or _state_frame != m.startup:
		return false
	var scene := director != null and director.in_scene()  # (no input then: not a release)
	if not _input.is_held(_move_btn) and not scene:
		return false
	_state_frame = m.startup - 1
	if _held[_bit(_move_btn)] >= tuning.charge_hold_frames:
		if _try_charge_strike(m):
			return true
		_state_frame = m.startup  # can't charge (no ki): fire the tapped move
		return false
	_face_aim(_attack_turn_step())
	_set_ground_velocity(Vector3.ZERO)
	_hang_if_airborne(m)
	return true


## A move with an air hang keeps hanging while it waits (hold gate / charge).
func _hang_if_airborne(m: MoveData) -> void:
	if is_airborne() and m.air_hang_frames != 0:
		_vel.y = 0.0
		_floating = true


## Holding the button that started `m` past charge_hold_frames (outside its
## active frames) turns it into its charge strike. A hold that gets there
## during them converts right after, even if released by then (a buffered X
## held briefly mid-combo: a short charge, not a lost input).
func _try_charge_strike(m: MoveData) -> bool:
	var btn := _move_btn
	if m.charge_move == &"" or btn == 0:
		return false
	var held_enough := _held[_bit(btn)] >= tuning.charge_hold_frames
	if m.is_active_frame(_state_frame):
		_charge_due = _charge_due or held_enough
		return false
	if m.spawn_kind != &"" and _spawned:
		return false  # the shot is out: holding on doesn't fire another
	# (Let go since and pressed something else: the newer press wins.)
	var newer := _buffered(InputFrame.Btn.LIGHT) or _buffered(InputFrame.Btn.HEAVY) or _buffered(InputFrame.Btn.BLAST)
	if not held_enough and (not _charge_due or newer):
		return false
	var next := def.move(m.charge_move)
	if next == null:
		return false
	if next.spawn_kind == &"ki_blast":
		if ki < tuning.ki_blast_charge_extra_cost:
			return false  # the plain blast fires (no not_enough_ki: it wasn't asked for)
		_spend_ki(tuning.ki_blast_charge_extra_cost)
	_start_move(next)
	_move_btn = btn
	_charging = true
	_charge_btn = btn
	event.emit(&"charge_start", {"slot": slot, "button": btn})
	return true


## Charging: pinned at charge_frame while the button is held, until full.
## Returns true while still holding (the tick is consumed).
func _tick_charge_hold(m: MoveData) -> bool:
	if _state_frame < m.charge_frame:
		return false
	_face_aim(_attack_turn_step())
	_set_ground_velocity(Vector3.ZERO)
	_hang_if_airborne(m)
	if _try_dodge():
		return true
	if director != null and director.in_scene():  # (no input then: it waits, not a release)
		_state_frame = m.charge_frame
		return true
	if _input.is_held(_charge_btn) and _charge < m.charge_max_frames:
		_charge += charge_rate()
		_state_frame = m.charge_frame
		return true
	_charging = false
	var ratio := charge_ratio()
	var dir := _apply_smash_direction(m)
	event.emit(&"charge_release", {"slot": slot, "ratio": ratio, "dir": dir})
	return false


## The smash variant of `m` the stick points at now: its index in
## smash_variants, -1 = none (neutral).
func _aimed_smash(m: MoveData) -> int:
	var v := _input.move()
	if m.smash_variants.is_empty() or v.length() <= tuning.strike_dir_threshold:
		return -1
	var i := 2 if v.x < 0.0 else 3
	if absf(v.y) >= absf(v.x):
		i = 0 if v.y > 0.0 else 1
	if i >= m.smash_variants.size() or def.move(m.smash_variants[i]) == null:
		return -1
	return i


## On release, swap in the smash variant the stick points at (same timing,
## so the frame and charge carry over). Returns the direction name.
func _apply_smash_direction(m: MoveData) -> StringName:
	var i := _aimed_smash(m)
	if i < 0:
		return &"neutral"
	_move = def.move(m.smash_variants[i])
	return SMASH_DIR_NAMES[i]


## Stick height for a HEAVY: forward = HIGH, back = LOW, else MID.
func _height_for_stick(y: float) -> MoveData.Height:
	if y > tuning.strike_dir_threshold:
		return MoveData.Height.HIGH
	if y < -tuning.strike_dir_threshold:
		return MoveData.Height.LOW
	return MoveData.Height.MID


func _heavy_for_stick() -> StringName:
	match _heavy_height:
		MoveData.Height.HIGH:
			if def.heavy_high != &"":
				return def.heavy_high
		MoveData.Height.LOW:
			if def.heavy_low != &"":
				return def.heavy_low
	return def.heavy


func _try_cancel_into(m: MoveData) -> bool:
	# Before the loop: CHARGE + HEAVY must not be read as a HEAVY cancel.
	if m.special_cancelable and _move_connected and _consume_special():
		return _try_special()
	for btn: int in [InputFrame.Btn.HEAVY, InputFrame.Btn.LIGHT, InputFrame.Btn.BLAST]:
		if not _buffered(btn):
			continue
		var next_id := _pick_cancel(m, btn)
		if next_id == &"":
			continue
		_consume(btn)
		if btn == InputFrame.Btn.BLAST and not def.move(next_id).feint_sway:
			return _try_ki_blast()
		return _start_move_id(next_id)
	return false


## First `cancel_into` move for `btn`; for HEAVY, prefer the one whose
## height matches the stick.
func _pick_cancel(m: MoveData, btn: int) -> StringName:
	var first := &""
	var want: MoveData.Height = _heavy_height if btn == InputFrame.Btn.HEAVY else MoveData.Height.MID
	for next_id in m.cancels_for(m.is_short_charge(charge_ratio())):
		var next := def.move(next_id)
		if next == null or next.button != btn or next.min_frenzy > _frenzy:
			continue
		if next.height == want:
			return next_id
		if first == &"":
			first = next_id
	return first


func _start_move_id(move_id: StringName) -> bool:
	var m := def.move(move_id) if move_id != &"" else null
	if m == null:
		return false
	_start_move(m)
	return true


func _start_move(m: MoveData) -> void:
	var mult := 1.0
	if _counter_frames > 0:
		mult = tuning.perfect_dodge_counter_damage_mult
		_counter_frames = 0
	elif state == State.ATTACK:
		mult = _damage_mult  # keep a counter bonus through auto chains
	var prev_attack := state == State.ATTACK
	_move_opens_string = not (state == State.ATTACK and _move_connected)
	_move = m
	_move_serial += 1
	_move_connected = false
	_move_hit = false
	_spawned = false
	_charging = false
	_charge_due = false
	_charge = 0.0
	_recovery_extra = 0
	_ward_stored = 0
	_move_btn = m.button
	var base_armor := m.armor_hits
	if m.is_throw and has_skill(&"iron_grip") and boss_phase >= 1:
		base_armor += Tuning.boss.heel_turn_grab_armor_bonus
	var own_boss_armor := armor_reduction > 0 and def != null \
			and m.armor_hits <= Tuning.boss.balanced_armor_apply_max \
			and String(m.id).begins_with(String(def.id) + "_")
	_armor_left = maxi(base_armor - armor_reduction, 0) if own_boss_armor else base_armor
	if is_stripped():
		_armor_left = 0  # Stripped: the armour came off with the plates
	if m.spawn_kind == &"beam" and m.spawn_move != null and m.spawn_move.beam_sweep_deg > 0.0:
		var sx := _input.move().x
		if m.spawn_move.sweep_high_only:
			_furnace_low = false
		elif sx > tuning.strike_dir_threshold:
			_furnace_low = false
		elif sx < -tuning.strike_dir_threshold:
			_furnace_low = true
		else:
			_furnace_low = ((director.tick if director else 0) + _move_serial) % 2 == 1
	if m.spawn_kind == &"" and m.heat_gain > 0:
		_add_heat(m.heat_gain)
	_enter(State.ATTACK)
	_damage_mult = mult
	if _free_roam:
		if not prev_attack:
			# Fresh attack: pick from the facing it starts with (a quick turn
			# may have just finished in _enter), not the one before.
			_soft_target_slot = Targeting.pick_soft(global_position, _fwd(), _target_candidates(), -1)
		_face_aim(DetMath.deg_to_rad(Tuning.targeting.soft_lock_snap_deg))


func _dodge_buffered() -> bool:
	return _dodge_buf_frames > 0 and _dodge_buf_dir != InputFrame.Dodge.NONE


func _try_dodge(kind: DodgeKind = DodgeKind.DODGE) -> bool:
	if not _dodge_buffered() or is_gilded():
		return false
	var chained := state == State.DODGE
	_dodge_dir = InputFrame.Dodge.BACK if kind == DodgeKind.AIR_TECH else _dodge_buf_dir
	_dodge_buf_frames = 0
	_dodge_buf_dir = InputFrame.Dodge.NONE
	_enter(State.DODGE)
	_dodge_kind = kind
	_dodge_chain = _dodge_chain + 1 if chained else 0
	_dodge_queued_btn = 0
	_counter_frames = 0
	_dodge_perfect_armed = _dodge_press_armed
	_dodge_press_armed = false
	_perfect_dodged = false
	if _dodge_dir == InputFrame.Dodge.FORWARD:
		_duck_variant = _next_duck_variant()
	_vel.x = 0.0
	_vel.z = 0.0
	if kind == DodgeKind.AIR_TECH:
		_vel.y = tuning.air_tech_lift
	event.emit(&"dodge", {"slot": slot, "dodge": DODGE_NAMES[_dodge_dir], "kind": DODGE_KIND_NAMES[kind]})
	return true


func _tick_dodge() -> void:
	var f := _state_frame
	if _dodge_kind == DodgeKind.AIR_TECH:
		_face_target(_turn_step())
		_set_ground_velocity(-_fwd() * tuning.air_tech_back_speed)
		return  # ends on landing (_on_land)
	var chain_from := _per_dodge(tuning.duck_chain_from_frame, tuning.sway_chain_from_frame,
		tuning.backflip_chain_from_frame)
	if _dodge_kind == DodgeKind.DODGE \
			and (tuning.dodge_chain_max <= 0 or _dodge_chain < tuning.dodge_chain_max) \
			and f >= chain_from and _try_dodge():
		return
	match _dodge_dir:
		InputFrame.Dodge.LEFT, InputFrame.Dodge.RIGHT:
			var sway_frames := maxi(tuning.sway_move_frames, 1)
			if f <= sway_frames:
				_sway_step(tuning.sway_distance / sway_frames, _dodge_dir == InputFrame.Dodge.RIGHT)
			_set_ground_velocity(Vector3.ZERO)
		InputFrame.Dodge.BACK:
			var flip_frames := maxi(tuning.backflip_move_frames, 1)
			var speed := tuning.backflip_distance / (flip_frames / float(Tuning.match_rules.tick_rate))
			_set_ground_velocity(-_fwd() * speed if f <= flip_frames else Vector3.ZERO)
			if f == flip_frames + 1:  # first frame at rest: the hop touched down
				event.emit(&"dodge_land", {"slot": slot, "position": global_position})
		_:
			_set_ground_velocity(Vector3.ZERO)
	if has_skill(&"retreating_breath") and _dodge_kind == DodgeKind.DODGE \
			and _dodge_dir == InputFrame.Dodge.BACK and f >= Tuning.boss.retreat_breath_from_frame \
			and not (has_skill(&"furnace") and _heat >= heat_max()) \
			and def.super2 != &"" and def.move(def.super2) != null and _consume_special():
		if _spend_ki(tuning.super2_cost_bars * tuning.ki_bar_size):
			_start_move_id(def.super2)
			event.emit(&"super_start", {"slot": slot, "kind": &"beam"})
			return
	if _try_dodge_attack(f):
		return
	if f >= _per_dodge(tuning.duck_total_frames, tuning.sway_total_frames, tuning.backflip_total_frames):
		_enter(State.IDLE)


## Steps 1 or 2 variants on (picked by a hash of the tick): looks random,
## never repeats.
func _next_duck_variant() -> int:
	var tick := director.tick if director else 0
	var step := 1 + (((tick * 0x9E3779B1) >> 16) & 1)
	return (_duck_variant + step) % DUCK_VARIANTS


## Pick the duck / sway / backflip value for the current dodge direction.
func _per_dodge(duck: int, sway: int, backflip: int) -> int:
	match _dodge_dir:
		InputFrame.Dodge.FORWARD:
			return duck
		InputFrame.Dodge.BACK:
			return backflip
	return sway


## Queue LIGHT/HEAVY pressed during a dodge; fire it on the direction's
## attack_from frame (HEAVY in a duck: the duck kick from
## duck_heavy_from_frame), or at once in a perfect-dodge counter window.
func _try_dodge_attack(f: int) -> bool:
	for btn: int in [InputFrame.Btn.HEAVY, InputFrame.Btn.LIGHT]:
		if _consume(btn):
			_dodge_queued_btn = btn
			break
	var duck_kick := _dodge_dir == InputFrame.Dodge.FORWARD and _dodge_queued_btn == InputFrame.Btn.HEAVY \
		and def.duck_heavy != &""
	var attack_from := tuning.duck_heavy_from_frame if duck_kick else _per_dodge(tuning.duck_attack_from_frame,
		tuning.sway_attack_from_frame, tuning.backflip_attack_from_frame)
	if _dodge_queued_btn == 0 or (_counter_frames <= 0 and f < attack_from):
		return false
	var btn := _dodge_queued_btn
	_dodge_queued_btn = 0
	if duck_kick:
		return _start_move_id(def.duck_heavy)
	if btn == InputFrame.Btn.HEAVY:
		return _start_move_id(_heavy_for_stick())
	return _start_move_id(_opening_light())


## LIGHT from neutral or out of a dodge: the string, or close_light on a
## target that near.
func _opening_light() -> StringName:
	var close := def.move(def.close_light)
	if close != null and _in_strike_range(close):
		return close.id
	return def.light_string[0] if not def.light_string.is_empty() else &""


## Move `step` meters along an arc around the target (sidestep).
func _sway_step(step: float, to_right: bool) -> void:
	if target == null:
		global_position += _right() * (step if to_right else -step)
		return
	var pivot := target.global_position
	pivot.y = global_position.y
	var rel := global_position - pivot
	var r := maxf(rel.length(), tuning.body_radius)
	var angle := step / r
	var cand := pivot + DetMath.rotate_y(rel, angle)
	if ((cand - global_position).dot(_right()) < 0.0) == to_right:
		cand = pivot + DetMath.rotate_y(rel, -angle)
	global_position = cand


## Start guarding in the pose the stick holds right now.
func _enter_guard() -> void:
	if is_gilded():
		_enter(State.IDLE)
		return
	_enter(State.GUARD)
	_guard_pose = _height_for_stick(_input.move().y)
	_guard_pose_want = _guard_pose
	_guard_pose_frames = 0


## A held guard switches pose once the new stick pose was held long enough.
func _update_guard_pose() -> void:
	var want := _height_for_stick(_input.move().y)
	if want != _guard_pose_want:
		_guard_pose_want = want
		_guard_pose_frames = 0
	if want == _guard_pose:
		_guard_pose_frames = 0
		return
	_guard_pose_frames += 1
	if _guard_pose_frames >= tuning.guard_pose_switch_frames:
		_guard_pose = want
		_guard_pose_frames = 0


func _tick_guard() -> void:
	# Behind the shield it turns slowly: a flanker gets round it.
	_face_target(_turn_step() * (Tuning.boss.shield_turn_mult if shield_up() else 1.0))
	if not _input.is_held(InputFrame.Btn.GUARD):
		_enter(State.CHARGE_END if _charge_lag > 0 else State.IDLE)
		return
	_update_guard_pose()
	if _charge_lag == 0 and def.counter != &"" and _input.move().y > tuning.strike_dir_threshold and _consume(InputFrame.Btn.LIGHT):
		_enter(State.COUNTER)
		return
	if _try_actions(false):
		return
	if shield_up():  # steps forward behind the shield
		_set_ground_velocity(_to_world2(_input.move()) * walk_speed() * Tuning.boss.shield_walk_mult)


func _tick_guard_stun() -> void:
	_update_guard_pose()
	if _try_shield_reversal():
		return
	if _state_frame >= _state_len:
		if _input.is_held(InputFrame.Btn.GUARD):
			_enter(State.GUARD)  # keeps the pose
		else:
			_enter(State.IDLE)


## A clean GUARD press just before a ki blast lands (FighterTuning
## guard_deflect_*) bats it away; the rest of its volley goes with the same
## swat. A success re-arms the press, so a stream of blasts can be answered
## one by one.
func _try_guard_deflect(hb: Hitbox) -> bool:
	if not hb.source is KiBlast or not hb.move.is_deflectable() or shield_up():
		return false
	if state not in [State.GUARD, State.GUARD_STUN, State.DEFLECT] or not _is_facing(hb.origin):
		return false
	var fresh := _deflect_press_armed and _since_guard_press < tuning.guard_deflect_window_frames
	if not fresh and not (state == State.DEFLECT and _state_frame < tuning.guard_deflect_follow_frames):
		return false
	if fresh:
		_since_guard_press = NEVER  # used up: the next press is clean again
		_deflect_right = not _deflect_right
		_add_ki(tuning.ki_gain_on_deflect)
		_enter(State.DEFLECT)
	var d := tuning.guard_deflect_dir
	var side := _right() * (d.x if _deflect_right else -d.x)
	var where := hb.source.global_position
	(hb.source as KiBlast).deflect((side + Vector3.UP * d.y + _fwd() * d.z).normalized() * tuning.guard_deflect_speed,
			tuning.guard_deflect_flight_frames)
	if director:
		director.request_hitstop([self, hb.source], tuning.guard_deflect_hitstop)
	event.emit(&"ki_deflect", {"slot": slot, "attacker_slot": hb.attacker.slot if hb.attacker else -1,
		"position": where, "right": _deflect_right})
	return true


## The swat: still guarding, free to dodge at once and to act from
## guard_deflect_cancel_frame.
func _tick_deflect() -> void:
	_face_target(_turn_step())
	_update_guard_pose()
	if _try_dodge():
		return
	if _state_frame >= tuning.guard_deflect_cancel_frame and _try_actions(false):
		return
	if _state_frame >= tuning.guard_deflect_frames:
		_enter(State.GUARD if _input.is_held(InputFrame.Btn.GUARD) else State.IDLE)


## Guard crash / stagger: mashing face buttons shortens it.
func _tick_guard_break() -> void:
	for btn in MASH_BUTTONS:
		if _consume(btn) and not is_gilded():
			_state_len -= tuning.stun_mash_frames
	if _state_frame >= _state_len:
		if _guard_crashed:
			_add_ki(maxf(tuning.guard_crash_ki_refill - ki, 0.0))
		_end_attacker_combo()
		_enter(State.IDLE)


## Counter stance (stick forward + LIGHT from guard); see _try_counter_guard.
func _tick_counter() -> void:
	_face_target(_turn_step())
	if _state_frame >= tuning.counter_guard_stance_frames:
		if _input.is_held(InputFrame.Btn.GUARD):
			_enter_guard()
		else:
			_enter(State.IDLE)


## Pushed back after a push-off guard, a counter guard or a throw break.
func _recoil(frames: int, push: Vector3) -> void:
	if _is_down():
		return
	_enter(State.RECOIL)
	_state_len = frames
	_vel.x = push.x
	_vel.z = push.z


func _tick_recoil() -> void:
	if _state_frame >= _state_len:
		_enter(State.IDLE)


func _tick_taunt() -> void:
	_face_target(_turn_step())
	if _state_frame >= tuning.taunt_frames:
		_add_ki(tuning.taunt_ki_gain)
		event.emit(&"taunt_done", {"slot": slot, "ki": tuning.taunt_ki_gain})
		_enter(State.IDLE)


# --- Throws -----------------------------------------------------------------

func _start_throw() -> bool:
	_throw_back = _input.move().y < -tuning.throw_back_threshold
	return _start_move_id(def.throw)


## Victim side of a grab connecting. Airborne / already reeling fighters
## can't be grabbed (except anti-air grabs like Bull catch, which ONLY catch
## airborne victims). HIGH grabs whiff over ducking victims; fighters with
## `&"iron_grip"` cannot be thrown and reverse normal throws into their clinch.
func _try_grabbed(hb: Hitbox) -> bool:
	var thrower := hb.attacker
	if thrower == null or thrower.state != State.ATTACK:
		return false
	if is_gilded():  # too big, too heavy (told once, as off a breastplate)
		if thrower._move != null and thrower._state_frame == thrower._move.startup:
			event.emit(&"grab_slip", {"slot": slot, "attacker_slot": thrower.slot, "position": global_position})
		return false
	var anti_air := hb.move != null and hb.move.anti_air_grab
	if anti_air:
		if not is_airborne():
			return false
	elif is_airborne():
		return false
	if hb.move != null and hb.move.height == MoveData.Height.HIGH:
		var ducking := state == State.DODGE and _dodge_kind == DodgeKind.DODGE \
				and _dodge_dir == InputFrame.Dodge.FORWARD
		var low_atk := state == State.ATTACK and _move != null and _move.low_profile
		if ducking or low_atk:
			return false
	match state:
		State.HITSTUN, State.THROW, State.THROWN, State.KO, State.TELEPORT, State.VANISH_WAIT, \
				State.DOWNED, State.OUT:
			return false
		State.KNOCKDOWN:
			if not anti_air or _land_frame >= 0:
				return false
	if has_skill(&"plates") and _plates[PIECE_BREAST] > 0:
		# Plate: a grab slips off the breastplate; the thrower whiffs (told
		# once, on the grab's first active frame: a whiff records no contact).
		if thrower._move != null and thrower._state_frame == thrower._move.startup:
			event.emit(&"grab_slip", {"slot": slot, "attacker_slot": thrower.slot, "position": global_position})
		return false
	if has_skill(&"iron_grip") and not is_airborne() and not thrower.is_gilded():
		if thrower.has_skill(&"iron_grip"):
			event.emit(&"throw_break", {"slot": slot, "attacker_slot": thrower.slot, "position": global_position})
			var away := _fwd() * -tuning.throw_break_push_speed
			_recoil(tuning.throw_break_recoil_frames, away)
			thrower._recoil(tuning.throw_break_recoil_frames, -away)
			return false
		var rev := def.move(def.throw) if def != null and def.throw != &"" else null
		if rev != null:
			event.emit(&"throw_reversed", {"slot": slot, "attacker_slot": thrower.slot, "position": global_position})
			_end_vanish_battle(thrower.slot)
			thrower._end_vanish_battle(slot)
			_move = rev
			_move_serial += 1
			_throw_back = false
			thrower._enter(State.THROWN)
			thrower._grab_partner_slot = slot
			thrower._vel = Vector3.ZERO
			thrower._throw_breakable = true
			_on_grab(thrower)
			if director != null:
				director.request_hitstop([self, thrower], tuning.hitstop_heavy)
			return false
	_end_vanish_battle(thrower.slot)
	_enter(State.THROWN)
	_grab_partner_slot = thrower.slot
	_vel = Vector3.ZERO
	var unbreakable := hb.move != null and hb.move.hold_unbreakable
	_throw_breakable = (not unbreakable) and _is_facing(hb.origin)
	thrower._on_grab(self)
	# A clean GUARD press just before the grab breaks it at once.
	if _throw_breakable and _guard_press_armed and _since_guard_press < tuning.throw_break_frames:
		_break_throw()
	return true


func _on_grab(victim: Fighter) -> void:
	_enter(State.THROW)
	# The stick was read for the plain throw only (_start_throw): a hold, or
	# another grab after a back throw, lets go in front.
	if _move == null or def == null or _move.id != def.throw or _move.hold_kind not in BACK_THROW_HOLDS:
		_throw_back = false
	_grab_partner_slot = victim.slot
	_throw_chain_count = 0
	_hold_tick = 0
	_hold_stage = 0
	_hold_struggles = 0
	if _move != null and _move.hold_kind == &"title_match":
		_hold_remaining = Tuning.boss.title_match_stage_frames
	elif _move != null and _move.hold_frames > 0 and _move.hold_kind not in LATE_HOLDS:
		_hold_remaining = _move.hold_frames
	else:
		_hold_remaining = 0
	if _move != null and _move.hold_kind == &"lasso":
		_leap_to = Vector3(victim.global_position.x, 0.0, victim.global_position.z)
		_face_toward(victim, PI)
	event.emit(&"throw", {"slot": slot, "target_slot": victim.slot, "position": global_position})


func _on_victim_mash(_victim: Fighter) -> void:
	if state != State.THROW or _hold_remaining <= 0 or _move == null:
		return
	_hold_struggles += 1
	if _move.hold_mash_frames > 0 and _move.hold_kind != &"title_match":
		_hold_remaining = maxi(_hold_remaining - _move.hold_mash_frames, 1)


func _tick_thrown() -> void:
	var thrower := _fighter(_grab_partner_slot)
	if thrower == null or thrower.state != State.THROW or thrower._grab_partner_slot != slot:
		_enter(State.IDLE)
		return
	var kind := thrower.hold_kind()
	match kind:
		&"lasso":
			global_position = thrower._lasso_held_at(self)
		&"bite":  # up in the maw in his chest
			var at := Tuning.boss.bite_hold_at
			global_position = thrower._caught_at(self,
					thrower.global_position + thrower._fwd() * at.x + Vector3.UP * at.y)
		&"cloak":
			global_position = thrower._cloak_held_at(self)
		_:
			global_position = thrower._caught_at(self, thrower._held_at(self))
	_vel = Vector3.ZERO
	_driven = true
	_floating = true
	_set_yaw(thrower._yaw + PI)  # (not toward it: carried over its head, that would flip)
	if thrower.is_holding():
		for btn in MASH_BUTTONS:
			if _consume(btn):
				thrower._on_victim_mash(self)
		return
	if _throw_breakable and _state_frame < tuning.throw_break_frames \
			and _guard_press_armed and _since_guard_press < _state_frame:
		_break_throw()


func _break_throw() -> void:
	var thrower := _fighter(_grab_partner_slot)
	if thrower == null:
		_grab_partner_slot = -1
		global_position.y = 0.0
		_enter(State.IDLE)
		return
	_since_guard_press = NEVER  # used up
	global_position.y = 0.0
	event.emit(&"throw_break", {"slot": slot, "attacker_slot": thrower.slot, "position": global_position})
	# Apart, wherever the hold had it (a Title match suplex ends behind).
	_face_toward(thrower, PI)
	var away := _fwd() * -tuning.throw_break_push_speed
	_recoil(tuning.throw_break_recoil_frames, away)
	thrower._recoil(tuning.throw_break_recoil_frames, -away)


## The thrower was hit: drop the victim.
func _release_throw() -> void:
	var victim := _grabbed_victim()
	if victim != null:
		victim.global_position.y = 0.0
		victim._enter(State.IDLE)


## A hit from `by`, who is neither this fighter nor its lock partner, frees
## both fighters of a throw or vanish battle (docs/SPEC_coop_and_teams.md §4.5). This fighter
## then takes the hit normally; the partner returns to neutral.
func _break_lock_by(by: Fighter) -> void:
	if by == null or by == self:
		return
	var kind := &""
	var partner: Fighter = null
	if state == State.THROWN:
		partner = _fighter(_grab_partner_slot)
		if partner != null and partner._grabbed_victim() == self:
			kind = &"throw"
	elif state == State.THROW:
		partner = _grabbed_victim()
		if partner != null:
			kind = &"throw"
	elif in_vanish_battle():
		partner = _vanish_partner()
		kind = &"vanish_battle"
	if kind == &"" or partner == null or by == partner:
		return
	event.emit(&"lock_broken", {"slot": slot, "partner_slot": partner.slot, "by_slot": by.slot, "kind": kind})
	if kind == &"vanish_battle":
		# A partner mid-vanish reappears as usual; one waiting to respond sees
		# the battle over and returns to neutral (_tick_vanish_wait).
		_end_vanish_battle(-1)
		return
	_grab_partner_slot = -1
	partner._grab_partner_slot = -1
	if state == State.THROW:
		partner._enter(State.IDLE)  # the victim slips free
		partner._invuln_frames = maxi(partner._invuln_frames, tuning.lock_break_invuln_frames)
	else:
		partner._enter(State.IDLE)  # the thrower lets go
	_enter(State.IDLE)  # leave the lock before the hit applies


## The fighter this thrower holds, or null.
func _grabbed_victim() -> Fighter:
	var victim := _fighter(_grab_partner_slot)
	if victim != null and victim.state == State.THROWN and victim._grab_partner_slot == slot:
		return victim
	return null


func _tick_throw() -> void:
	if _move != null and _hold_remaining > 0:
		var victim := _grabbed_victim()
		if victim == null:
			_grab_partner_slot = -1
			_enter(State.IDLE)
			return
		_hold_remaining -= 1
		_hold_tick += 1
		var kind := _move.hold_kind
		if kind == &"title_match":
			_set_ground_velocity(Vector3.ZERO)
			if _hold_remaining <= 0:
				if _hold_stage < 2:
					var stage_dmg := Tuning.boss.title_match_suplex_damage if _hold_stage == 0 \
							else Tuning.boss.title_match_slam_damage
					_apply_hold_damage(victim, stage_dmg, &"hold_slam")
					if victim.is_ko() or victim.state != State.THROWN:
						_grab_partner_slot = -1
						_hold_remaining = 0
						_state_frame = _throw_release_frame()
					elif _hold_struggles >= Tuning.boss.title_match_mash_escape:
						victim._break_throw()
					else:
						_hold_stage += 1
						_hold_struggles = 0
						_hold_remaining = Tuning.boss.title_match_stage_frames
				else:
					if _hold_struggles >= Tuning.boss.title_match_mash_escape:
						victim._break_throw()
					else:
						_execute_throw()
						_state_frame = _throw_release_frame()
			return
		if kind == &"lasso":
			_set_ground_velocity(Vector3.ZERO)
			victim.global_position = _lasso_held_at(victim)
			if _hold_remaining <= 0:
				_finish_lasso(victim)
			return
		if kind == &"carry":
			_set_ground_velocity(_fwd() * Tuning.boss.mountain_carry_speed)
			if director != null:
				var rim := director.arena_radius - tuning.body_radius - Tuning.boss.mountain_carry_wall_margin
				var p2 := Vector2(global_position.x, global_position.z)
				if p2.length() >= rim and p2.dot(Vector2(_fwd().x, _fwd().z)) > 0.0:
					_hold_remaining = 0
		elif kind == &"swing":
			_set_ground_velocity(Vector3.ZERO)
			var turn := DetMath.deg_to_rad(Tuning.boss.giant_swing_deg_per_frame)
			_set_yaw(_yaw + turn)
			# Round with it, so _caught_at only has the distance left to close.
			victim.global_position = global_position + DetMath.rotate_y(victim.global_position - global_position, turn)
		elif kind == &"cloak":
			_set_ground_velocity(Vector3.ZERO)
			if _hold_tick == _cloak_hidden_frames():
				global_position = _leap_to
				# Along with it now: a victim that ticked first would show a tick at the old spot.
				victim.global_position = _cloak_held_at(victim)
				event.emit(&"reappear", {"slot": slot, "position": global_position})
		else:
			_set_ground_velocity(Vector3.ZERO)
		if _move.hold_tick_interval > 0 and _move.hold_tick_damage > 0.0 \
				and _hold_tick % _move.hold_tick_interval == 0:
			_apply_hold_damage(victim, _move.hold_tick_damage, &"hold_tick")
			if victim.is_ko() or victim.state != State.THROWN:
				_grab_partner_slot = -1
				_hold_remaining = 0
				_state_frame = _throw_release_frame()
				return
		if _hold_remaining <= 0:
			_execute_throw()
			_state_frame = _throw_release_frame()
		return
	_set_ground_velocity(Vector3.ZERO)
	var f := _state_frame
	var release := _throw_release_frame()
	if f < release and _grabbed_victim() == null:
		_grab_partner_slot = -1
		_enter(State.IDLE)  # victim was knocked out of the grab
		return
	if f == tuning.throw_break_frames and _grabbed_victim() != null:
		if _move != null and _move.hold_kind == &"cloak":
			_start_cloak_drag()
			return
		if _move != null and _move.hold_kind == &"lasso":
			_hold_remaining = _move.hold_frames
			event.emit(&"lasso_reel", {"slot": slot, "target_slot": _grab_partner_slot, "position": global_position})
			return
	if f == release:
		_execute_throw()
	if f >= release + tuning.throw_recovery_frames:
		_enter(State.IDLE)


## Periodic hold tick or Title match stage slam damage while victim remains held.
func _apply_hold_damage(victim: Fighter, raw_dmg: float, ev_kind: StringName) -> void:
	var dmg := raw_dmg * damage_dealt_mult * victim.damage_taken_mult
	var second_wind := victim._try_second_wind(dmg)
	if second_wind:
		dmg = maxf(victim.health - 1.0, 0.0)
	victim._set_health(victim.health - dmg)
	_set_combo(combo_hits + 1)
	_last_victim_slot = victim.slot
	victim._last_attacker_slot = slot
	event.emit(ev_kind, {"slot": slot, "target_slot": victim.slot, "damage": dmg,
		"stage": _hold_stage, "position": victim.global_position})
	if victim.health <= 0.0:
		victim.global_position.y = maxf(victim.global_position.y, 0.0)
		victim._enter_ko(Vector3(0.0, 2.5, 0.0))
	elif second_wind:
		_release_throw()
		_grab_partner_slot = -1
		_hold_remaining = 0
	else:
		victim._check_boss_phase()


## The grab held: the throw's damage and knockback land as a clean hit, sent
## forward, or behind the thrower for a back throw. In Heel turn (phase 1+),
## a chainable grab deals its first slam and chains straight into a second
## Clinch with a fresh break window.
func _execute_throw() -> void:
	var victim := _grabbed_victim()
	if victim == null:
		return
	# Where the heave (or the hold) ends, whichever of the two ticked first.
	if throw_path() != &"":
		victim.global_position = _held_at(victim)
	if _will_chain_throw():
		var first_dmg := _move.damage * Tuning.boss.heel_turn_chain_first_damage_ratio
		_apply_hold_damage(victim, first_dmg, &"hold_slam")
		if victim.is_ko() or victim.state != State.THROWN:
			_grab_partner_slot = -1
			return
		var follow := def.move(def.throw) if def != null and def.throw != &"" else _move
		_throw_chain_count += 1
		_move = follow
		_move_serial += 1
		_state_frame = 0
		victim._state_frame = 0
		victim._throw_breakable = true
		event.emit(&"throw_chain", {"slot": slot, "target_slot": victim.slot,
			"chain": _throw_chain_count, "position": global_position})
		return
	var dir := -_fwd() if _throw_back else _fwd()
	var hb := Hitbox.new()
	hb.source = self
	hb.attacker = self
	hb.move = _move
	hb.hit_id = _move_serial * 256 + 1
	hb.forward = dir
	hb.right = Vector3(-dir.z, 0.0, dir.x)
	hb.origin = global_position
	hb.a = victim.global_position + Vector3.UP * victim.tuning.body_height * 0.5
	hb.b = hb.a
	hb.is_melee = false
	hb.opens_string = false
	hb.damage_mult = damage_dealt_mult
	victim._take_hit(hb)
	on_hitbox_contact(hb, victim, Contact.HIT)
	if _move != null and _move.taunt_after_throw:
		event.emit(&"big_throw_landed", {"slot": slot, "target_slot": victim.slot, "position": global_position})


## State frame a throw lets go on: the break window, then the heave.
func _throw_release_frame() -> int:
	return tuning.throw_break_frames + _heave_frames()


func _heave_frames() -> int:
	return tuning.throw_back_heave_frames if _throw_back else tuning.throw_heave_frames


## Heel turn (phase 1+): this grab goes into a second one when it lands.
func _will_chain_throw() -> bool:
	return has_skill(&"iron_grip") and boss_phase >= 1 and _move != null and _move.can_chain_throw \
			and _throw_chain_count < Tuning.boss.heel_turn_max_chains


## Whether this fighter and `other` are a thrower and the victim it is
## carrying along a ThrowPath.
func in_heave_with(other: Fighter) -> bool:
	if other == null:
		return false
	if state == State.THROWN:
		return other._grabbed_victim() == self and other.throw_path() != &""
	return _grabbed_victim() == other and throw_path() != &""


## The ThrowPath a thrower's victim is on (&"" = held at arm's length, or a
## hold that places it itself). Kept through the recovery: its pose holds.
func throw_path() -> StringName:
	if state != State.THROW or _move == null:
		return &""
	match _move.hold_kind:
		&"":
			if _state_frame < tuning.throw_break_frames:
				return &""
			if _throw_back and not _will_chain_throw():
				return ThrowPath.SUPLEX
			# The Grappler's plain grabs end on the floor (and a chain picks it up).
			return ThrowPath.SLAM if has_skill(&"iron_grip") else ThrowPath.HURL
		&"powerbomb":
			return ThrowPath.POWERBOMB
		&"carry":
			return ThrowPath.CARRY
		&"armlock":
			return ThrowPath.ARMLOCK
		&"swing":
			return ThrowPath.SWING
		&"title_match":
			return TITLE_MATCH_PATHS[clampi(_hold_stage, 0, TITLE_MATCH_PATHS.size() - 1)]
	return &""


## How far along throw_path() it is, 0..1 (1 from the release on).
func throw_progress() -> float:
	if throw_path() == &"" or _grabbed_victim() == null:
		return 1.0
	match _move.hold_kind:
		&"":
			return clampf(float(_state_frame - tuning.throw_break_frames) / _heave_frames(), 0.0, 1.0)
		&"title_match":
			return clampf(1.0 - float(_hold_remaining) / Tuning.boss.title_match_stage_frames, 0.0, 1.0)
		&"carry", &"swing", &"armlock":
			return clampf(float(_hold_tick) / tuning.throw_lift_frames, 0.0, 1.0)
	return clampf(float(_hold_tick) / maxi(_move.hold_frames, 1), 0.0, 1.0)


## The throw's pose time (ThrowTracks): throw_progress() while it holds the
## victim, then 1..2 over the recovery.
func throw_pose_u() -> float:
	if _grabbed_victim() != null:
		return throw_progress()
	return 1.0 + clampf(float(_state_frame - _throw_release_frame()) / maxi(tuning.throw_recovery_frames, 1), 0.0, 1.0)


## This THROWN fighter's place on its thrower's ThrowPath (ThrowPath.sample);
## standing at arm's length when it is on none.
func thrown_sample() -> Vector3:
	var thrower := _fighter(_grab_partner_slot) if state == State.THROWN else null
	return ThrowPath.sample(thrower.throw_path() if thrower != null else &"",
			thrower.throw_progress() if thrower != null else 0.0)


## Where throw_path() has `victim` now.
func _held_at(victim: Fighter) -> Vector3:
	var path := throw_path()
	var at := ThrowPath.sample(path, throw_progress())
	var reach := Tuning.boss.giant_swing_hold_radius if path == ThrowPath.SWING else _throw_hold_distance(victim)
	var tall := Tuning.fighter.body_height * (def.body_scale.y if def != null else 1.0)
	return global_position + _fwd() * (at.x * reach) + Vector3.UP * (maxf(at.y, 0.0) * tall)


## `at`, or on the way there from where `victim` was caught (it arrives
## throw_catch_frames into the grab).
func _caught_at(victim: Fighter, at: Vector3) -> Vector3:
	var left := tuning.throw_catch_frames - _state_frame
	return victim.global_position.lerp(at, 1.0 / left) if left > 1 else at


## Where a Belt lasso holds `victim`: where it was caught while the belt is
## taut (the break window), then along the line to arm's length, slow at first
## and yanked at the end.
func _lasso_held_at(victim: Fighter) -> Vector3:
	var t := maxf(lasso_reel_ratio(), 0.0)
	return _leap_to.lerp(global_position + _fwd() * _throw_hold_distance(victim), t * t)


## Reeled in: the hold's damage, then both are let go at the same time, at
## arm's length and on their feet, so what follows is a guess, not a combo.
func _finish_lasso(victim: Fighter) -> void:
	_apply_hold_damage(victim, _move.damage, &"hold_slam")
	if victim.state != State.THROWN:
		# KO, a phase turn or a Second Wind took it off the belt.
		_grab_partner_slot = -1
		_hold_remaining = 0
		_state_frame = _throw_release_frame()
		return
	victim._grab_partner_slot = -1
	_grab_partner_slot = -1
	# A victim ticking after this fighter already spends a frame of it this tick.
	var late := 1 if director != null and director.fighters.find(victim) > director.fighters.find(self) else 0
	victim._recoil(Tuning.boss.lasso_release_frames + late, Vector3.ZERO)
	_recoil(Tuning.boss.lasso_release_frames, Vector3.ZERO)


## Where a grabbed victim is held: the tuned distance, or far enough for the
## two bodies not to overlap (wide characters).
func _throw_hold_distance(victim: Fighter) -> float:
	return maxf(tuning.throw_hold_distance, tuning.body_radius + victim.tuning.body_radius)


## Wind-up (no ki for charge_windup_frames; specials already work), then
## ki fills while CHARGE is held. Letting go -> CHARGE_END (release lag).
func _tick_charge() -> void:
	_face_target(_turn_step())
	if not _input.is_held(InputFrame.Btn.CHARGE):
		_charge_lag = tuning.charge_release_lag_frames
		_enter(State.CHARGE_END if _charge_lag > 0 else State.IDLE)
		return
	if _consume_special() and _try_special():
		return
	if is_gaining_ki():
		_add_ki(tuning.ki_charge_per_frame)


## Ki charge release lag: rooted; only a dodge or a guard (which resumes the
## lag if let go before it runs out, see _tick_guard).
func _tick_charge_end() -> void:
	_face_target(_turn_step())
	if _charge_lag <= 0:
		_enter(State.IDLE)
		return
	if _try_dodge():
		return
	if _input.is_held(InputFrame.Btn.GUARD):
		_enter_guard()


func _tick_hitstun() -> void:
	if _try_hijack_air_smash() or _try_vanish_escape():
		return
	if _air_hold_frames > 0:
		_air_hold_frames -= 1
		var sink := minf(tuning.air_smash_hijack_drop_speed / Tuning.match_rules.tick_rate,
			maxf(global_position.y - _air_hold_y, 0.0))
		_vel = Vector3(0.0, -sink * Tuning.match_rules.tick_rate, 0.0)
		_driven = true
		_floating = true
	if _state_frame >= _state_len and not is_airborne():
		_end_attacker_combo()
		_enter(State.IDLE)


func _tick_knockdown() -> void:
	if _bounce_pending and not is_airborne():
		_bounce_pending = false
		_vel.y = tuning.ground_bounce_velocity
		global_position.y = maxf(global_position.y, 0.001)
		event.emit(&"ground_bounce", {"slot": slot, "position": global_position})
		return
	if _land_frame < 0 and not is_airborne():
		_land_frame = _state_frame
	if _is_down():
		return
	if _land_frame < 0:
		if _state_frame >= tuning.air_tech_min_frames and _try_dodge(DodgeKind.AIR_TECH):
			_end_attacker_combo()
		return
	var lying := _state_frame - _land_frame
	if lying >= tuning.knockdown_min_frames:
		if _dodge_buffered() and _dodge_buf_dir != InputFrame.Dodge.FORWARD:
			_end_attacker_combo()
			_try_dodge(DodgeKind.ROLL)
			_invuln_frames = tuning.wakeup_invuln_frames
			return
		if _try_getup_attack():
			return
		if _consume_rise():
			_wake_up()
			return
	if lying >= tuning.knockdown_frames:
		_wake_up()


## Quick rise: any action button, or an up flick (duck), while lying.
func _consume_rise() -> bool:
	if _dodge_buffered():  # only FORWARD reaches here
		_dodge_buf_frames = 0
		_dodge_buf_dir = InputFrame.Dodge.NONE
		return true
	var any := false
	for btn: int in [InputFrame.Btn.LIGHT, InputFrame.Btn.HEAVY, InputFrame.Btn.GUARD, InputFrame.Btn.JUMP]:
		any = _consume(btn) or any
	return any


## Get-up strike (God Hand): LIGHT while lying rises straight into
## CharacterDef.getup_attack, invulnerable for getup_attack_invuln_frames.
func _try_getup_attack() -> bool:
	if def.getup_attack == &"" or not _consume(InputFrame.Btn.LIGHT):
		return false
	_end_attacker_combo()
	event.emit(&"wakeup", {"slot": slot})
	_start_move_id(def.getup_attack)
	_invuln_frames = tuning.getup_attack_invuln_frames
	return true


func _wake_up() -> void:
	_end_attacker_combo()
	_enter(State.WAKEUP)
	_invuln_frames = tuning.wakeup_invuln_frames
	event.emit(&"wakeup", {"slot": slot})


func _tick_wakeup() -> void:
	_face_target(_turn_step())
	if _input.is_held(InputFrame.Btn.GUARD):
		_enter_guard()  # get-ups can guard at once
		return
	if _state_frame >= tuning.wakeup_frames:
		_enter(State.IDLE)


# --- Teleport / vanish ------------------------------------------------------

## Offensive vanish: right after landing a hit, reappear behind the victim.
func _try_teleport() -> bool:
	var victim := _fighter(_last_victim_slot)
	if not _teleport_buffered() or victim == null:
		return false
	if not victim._is_teleport_target() or _since_hit_landed > tuning.teleport_hit_window:
		return false
	if _teleports_in_combo >= tuning.teleport_max_per_combo:
		return false
	_consume_teleport()
	if not _spend_ki(tuning.teleport_cost_bars * tuning.ki_bar_size):
		return false
	_teleports_in_combo += 1
	victim._hold_for_teleport(_teleport_len() + tuning.teleport_followup_window)
	event.emit(&"teleport", {"slot": slot, "target_slot": victim.slot, "position": global_position})
	_tp_anchor_slot = victim.slot
	_enter_teleport(TeleportKind.OFFENSE)
	return true


## Reeling from a hit: hitstun, a hit stagger (finishers, ender; not a guard
## crash) or airborne in a knockdown.
func _is_teleport_target() -> bool:
	if state == State.GUARD_BREAK:
		return not _guard_crashed
	return state == State.HITSTUN or (state == State.KNOCKDOWN and _land_frame < 0)


## Victim side of an offensive teleport: freeze in hitstun long enough for
## the attacker to reappear and link a follow-up.
func _hold_for_teleport(frames: int) -> void:
	if is_kneeling():
		_clear_combo_segment()
		return  # he stays down far longer than this
	if state != State.HITSTUN:
		_enter(State.HITSTUN)
		_state_len = 0
	_state_len = maxi(_state_len, _state_frame + frames)
	_vel = Vector3.ZERO
	_clear_combo_segment()  # the follow-up may reuse the string


## Air smash (stick back + HEAVY, the caller consumed it): vanish and
## reappear on top of the airborne aim target into CharacterDef.air_smash.
## A target reeling from a hit hangs in the air for it (and the teleport
## counts toward teleport_max_per_combo); a free one (a jump) keeps moving.
## False (nothing happens) without a target, in a capped combo or short of
## ki (&"not_enough_ki").
func _try_air_smash() -> bool:
	var victim := _air_smash_target()
	if victim == null:
		return false
	var reeling := victim._is_teleport_target()
	if reeling and _air_smash_spent_in_combo():
		return false
	if not _spend_ki(tuning.air_smash_cost_bars * tuning.ki_bar_size):
		return false
	_teleports_in_combo += 1
	if reeling:
		_hold_for_air_smash(victim)
	event.emit(&"teleport", {"slot": slot, "target_slot": victim.slot, "position": global_position})
	_tp_anchor_slot = victim.slot
	_enter_teleport(TeleportKind.AIR_SMASH)
	return true


## `victim` hangs in the air (at height `at_y` if lower) until our air smash
## comes down on it.
func _hold_for_air_smash(victim: Fighter, at_y: float = INF) -> void:
	var smash := def.move(def.air_smash)
	victim._hold_in_air(_teleport_len() + smash.startup + smash.active, at_y)


## The enemy whose air smash is on its way to us (vanished, or over us and
## yet to hit), or null; of several, one already over us, the soonest to hit.
## Read-only (CpuBrain).
func incoming_air_smash() -> Fighter:
	if director == null:
		return null
	var best: Fighter = null
	for f in director.fighters:
		if f.team == team or f._tp_kind != TeleportKind.AIR_SMASH or f._tp_anchor_slot != slot or f.is_illusion():
			continue
		if f.state != State.TELEPORT and not f._is_air_smashing():
			continue
		if best == null or (f.state == State.ATTACK and best.state == State.TELEPORT) \
				or (f.state == best.state and f.air_smash_hits_in() < best.air_smash_hits_in()):
			best = f
	return best


## Frames until our air smash (teleport included) can hit.
func air_smash_hits_in() -> int:
	var startup := def.move(def.air_smash).startup
	return startup - _state_frame + (_teleport_len() if state == State.TELEPORT else 0)


## In the air smash itself (over the anchor), before it connects or whiffs.
func _is_air_smashing() -> bool:
	return state == State.ATTACK and _move.id == def.air_smash and not _move_connected \
			and _state_frame < _move.startup + _move.active


## GUARD pressed cleanly (not mashed) since the attacker of an air smash on us
## reappeared, within air_smash_hijack_window of its hit: pay, vanish and
## air smash them instead. They hang in the air as our victim, so they can
## hijack it back.
func _try_hijack_air_smash() -> bool:
	if not _buffered(InputFrame.Btn.GUARD) or _guard_press_gap < tuning.air_smash_hijack_rearm_frames \
			or def.move(def.air_smash) == null:
		return false
	var by := incoming_air_smash()
	if by == null or by.state != State.ATTACK:
		return false
	# Fighters tick in slot order: count from the smash as it stood before this
	# tick, so the window is the same whoever goes first.
	var ticked := int(by.slot < slot)
	if _since_guard_press > by._state_frame - ticked \
			or by.air_smash_hits_in() + ticked + _since_guard_press > tuning.air_smash_hijack_window:
		return false
	_consume(InputFrame.Btn.GUARD)
	if not _spend_ki(tuning.air_smash_hijack_cost_bars * tuning.ki_bar_size):
		return false
	_since_guard_press = NEVER  # used up: the answer to their hijack is clean again
	# Both combos are over: theirs on us, and whatever we had going before.
	if _in_combo_state():
		_end_attacker_combo()  # (a jumper's last attacker may be busy with someone else)
	by._drop_combo()
	_drop_combo()
	_teleports_in_combo = 1
	by._combo_hits_taken = 0
	by._last_attacker_slot = slot
	if by.is_gilded():
		by._enter(State.JUMP)  # nothing makes him reel: his smash is off, he just drops
		by._air_attack_used = true
	else:
		_hold_for_air_smash(by, global_position.y)  # drops into our place: a duel doesn't climb
	event.emit(&"teleport", {"slot": slot, "target_slot": by.slot, "position": global_position, "hijack": true})
	_tp_anchor_slot = by.slot
	_enter_teleport(TeleportKind.AIR_SMASH)
	return true


## Stick back + HEAVY would air smash now, where the state takes HEAVY (idle,
## walk, guard, a jump's air action, an attack right after one of its hits):
## the aim target is airborne within air_smash_range, this combo still has
## its air smash and a teleport, and the ki is there. Read-only (CpuBrain).
func can_air_smash() -> bool:
	return _air_smash_affordable()


## _try_air_smash would go through (target, combo cap, ki), checked quietly.
func _air_smash_affordable() -> bool:
	var victim := _air_smash_target()
	if victim == null:
		return false
	if victim._is_teleport_target() and _air_smash_spent_in_combo():
		return false
	return ki + 0.0001 >= tuning.air_smash_cost_bars * tuning.ki_bar_size


## Inside a combo: one air smash landed already, or the teleports are used up.
func _air_smash_spent_in_combo() -> bool:
	return _air_smashed_in_combo or _teleports_in_combo >= tuning.teleport_max_per_combo


## The aim target, if an air smash can reach it: airborne, targetable, not
## held in a throw, and within air_smash_range on the ground plane.
func _air_smash_target() -> Fighter:
	if def.air_smash == &"" or def.move(def.air_smash) == null:
		return null
	var at := aim_target()
	if at == null or not at.is_targetable() or not at.is_airborne() or at._is_down() \
			or at.state == State.THROWN:
		return null
	var d := at.global_position - global_position
	d.y = 0.0
	return at if d.length() <= tuning.air_smash_range else null


## Victim side of an air smash: the teleport hold, hanging in the air (or
## dropping to height `at_y` and hanging there).
func _hold_in_air(frames: int, at_y: float = INF) -> void:
	_hold_for_teleport(frames)
	_air_hold_frames = frames
	_air_hold_y = minf(at_y, global_position.y)


## Defensive vanish (from hitstun): starts a vanish battle.
func _try_vanish_escape() -> bool:
	var attacker := _fighter(_last_attacker_slot)
	if not _teleport_buffered() or attacker == null:
		return false
	_consume_teleport()
	return _start_vanish_battle(attacker)


## Guard pressed just before the first hit of a melee string: vanish instead
## of blocking. Mashing GUARD doesn't count (see _guard_press_armed).
func _try_guard_vanish(hb: Hitbox) -> bool:
	if state == State.COUNTER or (not hb.is_melee and not hb.is_throw) or not hb.z_counterable or hb.attacker == null:
		return false
	if state == State.ATTACK:
		return false  # behind the shield in a move (Aegis): it blocks, no vanish
	if not _guard_press_armed or _since_guard_press >= guard_vanish_window():
		return false
	if ki < VanishBattle.cost_from(tuning, tuning.guard_vanish_cost_bars, 0):
		return false  # just block; no not_enough_ki nag on every guard
	_consume_teleport()
	if not _start_vanish_battle(hb.attacker, tuning.guard_vanish_cost_bars):
		return false
	_since_guard_press = NEVER  # used up: the next press is clean again
	return true


## Pay the opening cost and vanish behind `partner` (who hit us), who must
## respond.
func _start_vanish_battle(partner: Fighter, opening_bars: float = -1.0) -> bool:
	if opening_bars < 0.0:
		opening_bars = tuning.vanish_escape_cost_bars
	if not _spend_ki(VanishBattle.cost_from(tuning, opening_bars, 0)):
		return false
	var b := VanishBattle.new()
	b.base_bars = opening_bars
	b.serial = (director.tick if director else 0) * 4 + slot
	b.vanisher_slot = partner.slot
	b.responder_slot = slot
	_vanish_battle = b
	partner._vanish_battle = b
	_end_attacker_combo()
	_do_vanish_exchange(0)
	return true


## Responder answering a vanish within the window.
func _try_vanish_respond() -> bool:
	if not _consume_teleport():
		return false
	var e := _vanish_battle.exchange + 1
	if not _spend_ki(_vanish_battle.cost(tuning, e)):
		return false
	_do_vanish_exchange(e)
	return true


func _do_vanish_exchange(exchange: int) -> void:
	var b := _vanish_battle
	var partner := _vanish_partner()
	b.exchange = exchange
	b.vanisher_slot = slot
	b.responder_slot = partner.slot
	event.emit(&"vanish", {"slot": slot, "exchange": exchange, "escape": true, "position": global_position})
	_tp_anchor_slot = partner.slot
	_enter_teleport(TeleportKind.ESCAPE)
	# (A slower reappearance gives the partner that much longer to answer it.)
	partner._enter_vanish_wait(VanishBattle.window_for(tuning, exchange) \
			+ maxi(_teleport_len() - partner.tuning.teleport_frames, 0))


## The other fighter of our vanish battle (whichever slot isn't ours).
func _vanish_partner() -> Fighter:
	if _vanish_battle == null:
		return null
	var b := _vanish_battle
	return _fighter(b.responder_slot if b.vanisher_slot == slot else b.vanisher_slot)


func _vanish_partner_slot() -> int:
	var p := _vanish_partner()
	return p.slot if p else -1


func _enter_vanish_wait(window: int) -> void:
	if state == State.TELEPORT:
		_reappear()
	_enter(State.VANISH_WAIT)
	_state_len = tuning.teleport_frames + window
	_vel = Vector3(0.0, minf(_vel.y, 0.0), 0.0)


func _tick_vanish_wait() -> void:
	if _vanish_battle == null or not _vanish_battle.active:
		_enter(State.IDLE)
		return
	if _state_frame >= tuning.teleport_frames:
		_face_toward(_vanish_partner(), _turn_step())
		if _teleport_buffered() and _try_vanish_respond():
			return
	if _state_frame >= _state_len:
		_end_vanish_battle(_vanish_partner_slot())
		_enter(State.IDLE)


func _end_vanish_battle(winner_slot: int) -> void:
	var b := _vanish_battle
	if b == null:
		return
	if b.active:
		b.active = false
		event.emit(&"vanish_battle_end", {"slot": slot, "exchanges": b.exchange + 1, "winner_slot": winner_slot})
	var partner := _fighter(b.responder_slot if b.vanisher_slot == slot else b.vanisher_slot)
	_vanish_battle = null
	if partner and partner._vanish_battle == b:
		partner._vanish_battle = null


func _enter_teleport(kind: TeleportKind) -> void:
	_tp_kind = kind
	_tp_dir = Vector2i(_input.move_x, _input.move_y)
	_enter(State.TELEPORT)
	_vel = Vector3.ZERO
	_leave_illusions(_fighter(_tp_anchor_slot), signf(_tp_dir.x))


## Frames a teleport lasts: Unmasked, reappearing takes longer.
func _teleport_len() -> int:
	return tuning.teleport_frames + _unmasked_extra()


func _tick_teleport() -> void:
	if _input.move().length() > tuning.teleport_dir_threshold:
		_tp_dir = Vector2i(_input.move_x, _input.move_y)  # steer while vanished
	_set_ground_velocity(Vector3.ZERO)
	_vel.y = 0.0
	if _state_frame >= _teleport_len():
		if _tp_kind == TeleportKind.AIR_SMASH and _reappear_above():
			return
		_reappear()
		_enter(State.IDLE)


## Air smash reappear: on top of the anchor, straight into the smash.
## False when the anchor is gone or down (plain reappear instead).
func _reappear_above() -> bool:
	if not _ride_anchor(true):
		return false
	event.emit(&"reappear", {"slot": slot, "position": global_position})
	_start_move_id(def.air_smash)
	return true


## An air smash can come down on `anchor`.
static func _can_ride(anchor: Fighter) -> bool:
	return anchor != null and anchor.is_targetable() and not anchor._is_down()


## Keep on the air smash anchor's back (feet air_smash_clearance over its
## head, air_smash_back behind it, facing it): on reappearing (`appear`:
## behind its facing) and through the smash's startup and active frames on
## the side we're on (a jumper turning to face us doesn't swing us round),
## so it comes down on a target still moving. False when the anchor is gone
## or down.
func _ride_anchor(appear: bool = false) -> bool:
	var anchor := _fighter(_tp_anchor_slot)
	if not _can_ride(anchor):
		return false
	var away := -anchor._fwd()
	if not appear:
		var rel := global_position - anchor.global_position
		rel.y = 0.0
		if rel.length_squared() > 0.0001:
			away = rel.normalized()
	global_position = anchor.global_position + away * tuning.air_smash_back \
		+ Vector3.UP * (anchor.tuning.body_height + tuning.air_smash_clearance)
	_face_toward(anchor, PI)
	_vel = Vector3.ZERO
	_driven = true
	_floating = true
	return true


## Reappear around the anchor (the fighter we chased, or our vanish battle
## partner; else our target) where the latched stick points (from the
## teleporter's view), or behind their back with a neutral stick; facing them.
func _reappear() -> void:
	global_position = _reappear_point()
	_face_toward(_tp_anchor(), PI)
	event.emit(&"reappear", {"slot": slot, "position": global_position})


func _tp_anchor() -> Fighter:
	var anchor := _fighter(_tp_anchor_slot)
	return anchor if anchor != null else target


## Where _reappear would put the fighter now (it follows a moving anchor and
## the steering stick).
func _reappear_point() -> Vector3:
	var anchor := _tp_anchor()
	if anchor == null:
		return global_position
	var p := anchor.global_position + _reappear_dir(anchor) * tuning.teleport_behind_distance
	p.y = 0.0
	return p


func _reappear_dir(anchor: Fighter) -> Vector3:
	var v := Vector2(_tp_dir) / float(InputFrame.MOVE_SCALE)
	if v.length() <= tuning.teleport_dir_threshold:
		return -anchor._fwd()
	var f := anchor.global_position - global_position
	f.y = 0.0
	f = f.normalized() if f.length_squared() > 0.0001 else _fwd()
	var r := Vector3(-f.z, 0.0, f.x)
	return (r * v.x + f * v.y).normalized()


# --- Specials ---------------------------------------------------------------

func _try_special() -> bool:
	var y := _input.move().y
	var t := tuning
	var move_id := def.super2
	var cost := t.super2_cost_bars
	var kind := &"beam"
	if y > t.special_dir_threshold:
		move_id = def.super1
		cost = t.super1_cost_bars
		kind = &"rush"
	elif y < -t.special_dir_threshold:
		move_id = def.ultimate
		cost = t.ultimate_cost_bars
		kind = &"ultimate"
	var sm := def.move(move_id)
	if sm == null or sm.min_frenzy > _frenzy or not can_use_shield_move(sm):
		return false
	if not _spend_ki(cost * t.ki_bar_size):
		return false
	_start_move_id(move_id)
	event.emit(&"super_start", {"slot": slot, "kind": kind})
	if kind == &"ultimate":
		event.emit(&"ultimate_start", {"slot": slot, "freeze_frames": t.ultimate_freeze_frames})
		if director:
			director.request_world_freeze(t.ultimate_freeze_frames)
	return true


## `btn`: the button that fired it (HEAVY out of close range), which a held
## charge then watches.
func _try_ki_blast(btn: int = InputFrame.Btn.BLAST) -> bool:
	if def.move(def.ki_blast) == null or not _spend_ki(tuning.ki_blast_cost):
		return false
	if not _start_move_id(def.ki_blast):
		return false
	_move_btn = btn
	return true


func _spawn_from(m: MoveData) -> void:
	if m.heat_gain > 0:
		_add_heat(m.heat_gain)
	if director == null or m.spawn_move == null:
		return
	match m.spawn_kind:
		&"ki_blast":
			var from := global_position + _to_world3(m.spawn_move.hitbox_offset)
			var at := aim_target()
			var lob := m.spawn_move.projectile_gravity > 0.0
			var aim_at: Vector3
			if lob:
				aim_at = Vector3(at.global_position.x, 0.0, at.global_position.z) if at \
						else global_position + _fwd() * Tuning.boss.lob_default_range
			else:
				aim_at = at.global_position + Vector3.UP * m.spawn_move.hitbox_offset.y if at else from + _fwd()
			var count := maxi(m.spawn_count, 1)
			var base_vec := aim_at - from
			for i in count:
				var blast := KiBlast.new()
				director.spawn_entity(blast)
				var target_pt := aim_at
				if count > 1 and m.spawn_spread_deg > 0.0:
					var offset_deg := (float(i) - float(count - 1) * 0.5) * m.spawn_spread_deg
					target_pt = from + DetMath.rotate_y(base_vec, DetMath.deg_to_rad(offset_deg))
				blast.launch(self, m.spawn_move, from, target_pt)
			event.emit(&"ki_blast", {"slot": slot, "position": from})
		&"beam":
			var beam := Beam.new()
			director.spawn_entity(beam)
			beam.fire(self, m.spawn_move, _move_serial, _beam_aim(m.spawn_move), _furnace_low)
			event.emit(&"beam", {"slot": slot, "position": global_position})
		&"hazard_line":
			var bt := Tuning.boss
			for i in bt.ground_breath_patch_count:
				var pos := global_position + _fwd() * (bt.ground_breath_patch_start + float(i) * bt.ground_breath_patch_step)
				Hazard.spawn_fire_patch(director, self, m.spawn_move, pos, false)
			event.emit(&"beam", {"slot": slot, "position": global_position})
		&"hazard_ring":
			_spawn_ring(m, 0)
		&"hazard_crack":
			# (Off a blade: from its point, past anyone hugging him.)
			var out := m.hitbox_offset.z + m.hitbox_length if m.hitbox_length > 0.0 else Tuning.boss.crack_start
			var from := global_position + _fwd() * out
			Hazard.spawn_crack(director, self, m.spawn_move, from, _fwd())
			event.emit(&"stomp", {"slot": slot, "position": global_position, "big": true})
		&"shield_throw":
			_throw_shield(m)
		&"ward_beam":
			_release_ward(m)
		&"frost_ring":
			Hazard.spawn_ring(director, self, m.spawn_move, global_position, Tuning.boss.judgement_ring_scale)
			event.emit(&"stomp", {"slot": slot, "position": global_position, "big": false})


# =============================================================================
# Aegis (Warden, docs/story_generals_kits.md §4.4)
# =============================================================================

func _reset_aegis() -> void:
	_shield = Shield.HELD if has_skill(&"aegis") else Shield.NONE
	_shield_cracks = 0
	_shield_crack_wait = 0
	_ward_stored = 0


func _shield_broken() -> bool:
	return has_skill(&"aegis") and _shield_cracks >= Tuning.boss.shield_cracks_to_break


## In the current move's shield window (Shield charge, Absorbing ward).
func _in_shield_window() -> bool:
	return _move != null and _state_frame >= _move.shield_from and _state_frame < _move.shield_until


## The raised shield (or the ward) stands between this fighter and `hb`: any
## height, shield_half_angle_deg to each side of the front.
func _shield_covers(hb: Hitbox) -> bool:
	var raised := false
	match state:
		State.GUARD, State.GUARD_STUN:
			raised = shield_up()
		State.ATTACK:
			raised = is_warding() or (shield_up() and _in_shield_window())
	return raised and _is_within(hb.origin, Tuning.boss.shield_half_angle_deg)


## What cracks the shield: a full-charge smash, a smash at the wrong height, a
## guard crusher, or a super (melee, or a beam).
func _cracks_shield(hb: Hitbox) -> bool:
	if hb.source is Beam:
		return true
	if not hb.is_melee:
		return false
	return hb.charge >= Tuning.boss.shield_crack_charge_ratio or hb.move.crushes_guard \
			or (hb.breaks_wrong_guard and guard_pose() != hb.move.height) or not hb.move.grants_hit_ki


## Ki meeting the shield: the ward stores blasts and beams, the guarding shield
## sends blasts back (a beam it takes, and cracks). True = the hit is dealt with.
func _try_shield_ki(hb: Hitbox) -> bool:
	if not (hb.source is KiBlast or hb.source is Beam) or hb.source.sim_dead or not _shield_covers(hb):
		return false
	if hb.move.is_unblockable:
		return false  # an ultimate goes through shield and ward
	var bt := Tuning.boss
	var where := global_position + _fwd() * tuning.body_radius + Vector3.UP * tuning.body_height * 0.6
	var from := hb.attacker.slot if hb.attacker != null else -1
	if is_warding():
		_ward_stored = mini(_ward_stored + (bt.ward_beam_value if hb.source is Beam else bt.ward_blast_value),
				bt.ward_max_stored)
		hb.source.sim_dead = true
		event.emit(&"ward_absorb", {"slot": slot, "stored": _ward_stored, "position": where})
		return true
	if hb.source is KiBlast:
		(hb.source as KiBlast).reflect(self)
		event.emit(&"ki_reflect", {"slot": slot, "attacker_slot": from, "position": where})
		return true
	return false


## The shield took a hit in place of the usual guard: strings are pushed off,
## nothing drains ki or crashes it, and whoever struck it gets a chill. A move
## behind it (Shield charge, the ward) goes on unless the hit cracked it.
func _take_shielded(hb: Hitbox, res: int) -> void:
	var m := hb.move
	var chip := m.damage * hb.damage_mult * tuning.guard_chip_ratio * damage_taken_mult
	_set_health(maxf(health - chip, minf(health, tuning.chip_min_health)))  # chip can't KO
	var cracked := shield_up() and _cracks_shield(hb) and _shield_crack_wait == 0
	if hb.is_melee and hb.attacker != null and not cracked:
		hb.attacker._recoil(tuning.push_off_recoil_frames,
				hb.forward_at(global_position) * -tuning.push_off_recoil_speed)
		event.emit(&"push_off", {"slot": slot, "attacker_slot": hb.attacker.slot,
			"position": global_position, "stop": false})
		if has_skill(&"frost"):
			hb.attacker._add_frost(Tuning.boss.frost_on_shield)
	if state != State.ATTACK or cracked:
		_enter(State.GUARD_STUN)
		_state_len = m.guard_stun
		var push := hb.world_knockback(global_position) * tuning.guard_pushback_ratio \
				* tuning.knockback_taken_mult * tuning.ki_guard_push_ratio
		_vel.x = push.x
		_vel.z = push.z
	_emit_hit(hb, chip, true, res)
	event.emit(&"shield_block", {"slot": slot, "attacker_slot": hb.attacker.slot if hb.attacker else -1,
		"position": global_position})
	if cracked:
		_crack_shield()


func _crack_shield() -> void:
	_shield_cracks += 1
	_shield_crack_wait = Tuning.boss.shield_crack_cooldown_frames
	var where := global_position + _fwd() * tuning.body_radius + Vector3.UP * tuning.body_height * 0.6
	event.emit(&"shield_crack", {"slot": slot, "cracks": _shield_cracks, "position": where})
	if _shield_broken():
		event.emit(&"shield_broken", {"slot": slot, "position": where})
		_check_boss_phase()


## Shield bash out of guard stun: HEAVY, once the stun is far enough along.
func _try_shield_reversal() -> bool:
	if not shield_up() or _state_frame < Tuning.boss.shield_bash_from_frame \
			or not _buffered(InputFrame.Btn.HEAVY):
		return false
	var m := def.move(def.heavy)
	if m == null or not m.guard_cancel:
		return false
	_consume(InputFrame.Btn.HEAVY)
	_start_move(m)
	return true


## A shield move needs the shield in hand; Unbound makes its own out of ice.
func can_use_shield_move(m: MoveData) -> bool:
	return not m.needs_shield or not has_skill(&"aegis") or shield_up() or is_unbound()


## Shield throw: the shield itself, or a disc of ice once Unbound.
func _throw_shield(m: MoveData) -> void:
	var at := aim_target()
	var aim := at.global_position if at != null \
			else global_position + _fwd() * Tuning.boss.shield_throw_range
	var ice := not shield_up()
	var disc := WardenShield.new()
	director.spawn_entity(disc)
	disc.launch(self, m.spawn_move, aim, ice)
	if not ice:
		_shield = Shield.OUT
	event.emit(&"shield_throw", {"slot": slot, "position": global_position, "ice": ice})


## This fighter's live WardenShields.
func _shield_bodies() -> Array[WardenShield]:
	var out: Array[WardenShield] = []
	if director == null:
		return out
	for e in director.entities:
		var ws := e as WardenShield
		if ws != null and not ws.sim_dead and ws.caster == self:
			out.append(ws)
	return out


## Hit (or out of reach) while the shield flies: it falls where it is.
func drop_shield() -> void:
	for ws in _shield_bodies():
		if not ws.is_flying():
			continue
		ws.drop()
		if not ws.ice:
			_shield = Shield.DROPPED
			event.emit(&"shield_dropped", {"slot": slot, "position": ws.global_position})


## The shield is back on the arm; false when nobody is there to take it.
func catch_shield() -> bool:
	if _is_down() or is_unbound() or state == State.THROWN:
		return false
	_shield = Shield.HELD
	event.emit(&"shield_caught", {"slot": slot, "position": global_position})
	return true


## Free to bend down for the shield it is standing over.
func can_pick_up_shield() -> bool:
	return state in [State.IDLE, State.WALK, State.GUARD, State.DASH] and _shield == Shield.DROPPED


## Floor position of the dropped shield (its own when there is none).
func dropped_shield_position() -> Vector3:
	for ws in _shield_bodies():
		if ws.mode == WardenShield.Mode.DROPPED:
			return ws.global_position
	return global_position


## Unbound: the shield goes into the floor, from the arm or where it lies.
func _plant_shield() -> void:
	var where := _inside_ring(global_position - _right() * Tuning.boss.unbound_plant_offset)
	if _shield == Shield.HELD and director != null:
		var body := WardenShield.new()
		director.spawn_entity(body)
		body.plant_at(self, where)
	for ws in _shield_bodies():
		if not ws.ice:
			ws.plant()
			where = ws.global_position
	_shield = Shield.PLANTED
	event.emit(&"shield_planted", {"slot": slot, "position": where})


## Absorbing ward's end: a beam as strong as what it took in, or a weak wave.
func _release_ward(m: MoveData) -> void:
	if _ward_stored <= 0:
		var wave := m.weak_spawn_move
		if wave == null:
			return
		var from := global_position + _to_world3(wave.hitbox_offset)
		var blast := KiBlast.new()
		director.spawn_entity(blast)
		blast.launch(self, wave, from, from + _fwd())
	else:
		var beam := Beam.new()
		director.spawn_entity(beam)
		beam.fire(self, m.spawn_move, _move_serial, _beam_aim(m.spawn_move), false,
				1.0 + Tuning.boss.ward_power_per_stored * (_ward_stored - 1))
		event.emit(&"beam", {"slot": slot, "position": global_position})
	event.emit(&"ward_release", {"slot": slot, "stored": _ward_stored, "position": global_position})


func _in_judgement() -> bool:
	return state == State.ATTACK and _move != null and _move.stance_move != &"" \
			and _state_frame >= _move.stance_from and _state_frame < _move.startup


## Judgement: any strike or ki (from any side; grabs go through) sets off the
## retaliation at whoever sent it.
func _try_judgement(hb: Hitbox) -> bool:
	if not _in_judgement() or hb.attacker == null or hb.attacker == self:
		return false
	var by := hb.attacker
	var bt := Tuning.boss
	if hb.source is KiBlast or hb.source is Beam:
		hb.source.sim_dead = true
	elif hb.is_melee:
		by._recoil(bt.judgement_recoil_frames, Vector3.ZERO)
	event.emit(&"judgement", {"slot": slot, "attacker_slot": by.slot, "position": global_position})
	if by.team != team:
		target = by
	_face_toward(by, PI)
	_start_move_id(_move.stance_move)
	_invuln_frames = maxi(_invuln_frames, bt.judgement_invuln_frames)
	if director != null:
		director.request_world_freeze(tuning.counter_guard_freeze_frames)
	return true


# =============================================================================
# Frost (Warden's cold, on anyone it fights; story_generals_kits.md §4.4)
# =============================================================================

## Chill this fighter by `points`. A guarded chill stops one point short of
## the cap, so guarding never freezes.
func _add_frost(points: int, guarded: bool = false) -> void:
	if points <= 0 or _frost_immune > 0 or is_ko():
		return
	var cap := Tuning.boss.frost_max
	_frost = maxi(mini(_frost + points, cap - 1), _frost) if guarded else mini(_frost + points, cap)
	_frost_wait = Tuning.boss.frost_thaw_delay_frames
	_frost_tick = 0


## At the cap, a fighter reeling on its feet (a flinch, a stagger, a push-off)
## freezes. Otherwise the frost thaws, slowly by itself, fast while charging ki.
func _tick_frost() -> void:
	if _frost_immune > 0:
		_frost_immune -= 1
	if _frost <= 0 or is_ko():
		return
	var bt := Tuning.boss
	if _frost >= bt.frost_max and not is_airborne() and not is_gilded() \
			and state in [State.HITSTUN, State.GUARD_BREAK, State.RECOIL]:
		_freeze()
		return
	if state == State.CHARGE and is_gaining_ki():
		_frost = maxi(_frost - bt.frost_charge_thaw, 0)
		return
	if _frost_wait > 0:
		_frost_wait -= 1
		return
	_frost_tick += 1
	if _frost_tick >= bt.frost_thaw_per_frames:
		_frost_tick = 0
		_frost -= 1


func _freeze() -> void:
	var bt := Tuning.boss
	if not _in_combo_state():  # froze off the shield: no combo behind it
		_clear_combo_segment()
		_combo_hits_taken = 0
	_frost = 0
	_frost_wait = 0
	_frost_tick = 0
	_frost_immune = bt.frozen_frames + bt.frozen_immune_frames
	_vel = Vector3.ZERO
	_clear_buffer()
	_enter(State.FROZEN)
	_state_len = bt.frozen_frames
	event.emit(&"frozen", {"slot": slot, "position": global_position})


## Held in the ice; mashing breaks it early.
func _tick_frozen() -> void:
	_set_ground_velocity(Vector3.ZERO)
	for btn in MASH_BUTTONS:
		if _consume(btn):
			_state_len -= Tuning.boss.frozen_mash_frames
	if _state_frame >= _state_len:
		_end_attacker_combo()
		_enter(State.IDLE)
		event.emit(&"thaw", {"slot": slot, "position": global_position})


# =============================================================================
# Plate (Bulwark, docs/story_generals_kits.md §4.6)
# =============================================================================

func _reset_plates() -> void:
	var pts := plate_max()
	_plates = PackedInt32Array([pts, pts, pts])


## A hit at a plated height: a share of its damage gets through, it doesn't
## flinch, and it wears the piece (light < heavy < charged smash; projectiles
## only chip). The hit that breaks a piece lands in full (BROKE: armour
## doesn't take it either). Not while juggled or crashed. Reported like a
## block (the attacker gets no combo).
func _try_plate(hb: Hitbox) -> PlateResult:
	if not has_skill(&"plates") or hb.move == null or hb.is_throw:
		return PlateResult.NONE
	if state == State.KNOCKDOWN or state == State.GUARD_BREAK:
		return PlateResult.NONE
	var piece := plate_piece_for(hb.move.height)
	if _plates[piece] <= 0:
		return PlateResult.NONE
	var bt := Tuning.boss
	var ki_shot := not hb.is_melee and (hb.source is KiBlast or hb.source is Beam)
	var wear := bt.plate_wear_light
	if ki_shot:
		wear = bt.plate_wear_ki
	elif hb.charge > 0.0:
		wear = maxi(roundi(bt.plate_wear_charge * hb.charge), bt.plate_wear_heavy)
	elif hb.move.is_heavy:
		wear = bt.plate_wear_heavy
	_plates[piece] = maxi(_plates[piece] - wear, 0)
	if _plates[piece] == 0:
		_break_plate(piece)
		return PlateResult.BROKE
	var ratio := bt.plate_ki_damage_ratio if ki_shot else bt.plate_damage_ratio
	var dmg := hb.move.damage * hb.damage_mult * ratio * damage_taken_mult
	_set_health(maxf(health - dmg, minf(health, tuning.chip_min_health)))  # plates can't KO
	if hb.is_melee:  # shrug off a blow, not a ki shot from across the arena
		_shrug_frames = bt.shrug_cancel_frames
	if hb.source is Beam:
		var push := hb.forward_at(global_position) * bt.plate_beam_push
		_vel.x = push.x
		_vel.z = push.z
	_emit_hit(hb, dmg, true, MoveData.GuardResult.PLAIN)
	event.emit(&"plate_hit", {"slot": slot, "piece": piece, "points": _plates[piece],
		"attacker_slot": hb.attacker.slot if hb.attacker else -1,
		"position": global_position + Vector3.UP * _plate_height(piece)})
	_check_boss_phase()
	return PlateResult.HELD


func _break_plate(piece: int) -> void:
	_plates[piece] = 0
	event.emit(&"plate_broken", {"slot": slot, "piece": piece,
		"position": global_position + Vector3.UP * _plate_height(piece)})


## Stripped (the turn): whatever plates are left come off at once.
func _shed_plates() -> void:
	var any := false
	for piece in _plates.size():
		if _plates[piece] > 0:
			_break_plate(piece)
			any = true
	_shrug_frames = 0
	event.emit(&"plates_shed", {"slot": slot, "position": global_position, "any": any})


## Height (m) of a piece on this body, for effects.
func _plate_height(piece: int) -> float:
	var bt := Tuning.boss
	match piece:
		PIECE_HELM:
			return tuning.body_height * bt.plate_fx_height_helm
		PIECE_GREAVES:
			return tuning.body_height * bt.plate_fx_height_greaves
	return tuning.body_height * bt.plate_fx_height_breast


## Shrug: right after a plate absorbed a hit, HEAVY cancels the current move
## into the heavy (Hammer fist), armour and all.
func _try_shrug_cancel() -> bool:
	if _shrug_frames <= 0 or def.heavy == &"":
		return false
	# Not out of the heavy itself, a super, a spawn or the leap (a plated
	# hit mid-Fortress fall must not drop it into a Hammer fist).
	if _move != null and (_move.id in [def.heavy, def.super1, def.super2, def.ultimate]
			or _move.spawn_kind != &"" or _move.leap_height > 0.0):
		return false
	if not _consume(InputFrame.Btn.HEAVY):
		return false
	_shrug_frames = 0
	if not _start_move_id(def.heavy):
		return false
	event.emit(&"shrug_cancel", {"slot": slot, "position": global_position})
	return true


## Faster attacks (an extra frame now and then): Stripped runs startups and
## recoveries faster, Unbound (Aegis) those of its light string, Frenzy
## (Rend) startups only, by its points. The active
## frames, spawns, leaps, dash-throughs, throws and charges keep time.
func _tick_attack_speed() -> void:
	if state != State.ATTACK or _move == null or _charging:
		return
	var stripped := is_stripped()
	var palms := is_unbound() and _move.id in def.light_string
	if not stripped and not palms and _frenzy <= 0:
		return
	var m := _move
	if m.spawn_kind != &"" or m.leap_height > 0.0 or m.dash_through > 0.0 or m.is_throw or m.hold_gate:
		return
	var f := _state_frame
	var in_startup := f + 1 < m.startup
	if not (in_startup or ((stripped or palms) and f > m.startup + m.active)):
		return
	var speed := 1.0 + Tuning.boss.frenzy_startup_speed_per_point * _frenzy
	if stripped:
		speed = Tuning.boss.stripped_attack_speed
	elif palms:
		speed = Tuning.boss.unbound_attack_speed
	_speed_carry += speed - 1.0
	if _speed_carry >= 1.0:
		_speed_carry -= 1.0
		_state_frame += 1


## Leap (Fortress fall, Quake drop): from lunge_start, an arc of lunge_frames
## onto the spot the target stood on at take-off (at most _leap_reach away,
## inside the ring). Started in mid-air, the arc sets out from there.
func _tick_leap(m: MoveData, f: int) -> void:
	if f == m.lunge_start:
		_latch_leap(m)
	var t := float(f - m.lunge_start + 1) / float(maxi(m.lunge_frames, 1))
	var p := _leap_from.lerp(_leap_to, t)
	p.y += 4.0 * m.leap_height * t * (1.0 - t)
	global_position = p
	_vel = Vector3.ZERO
	_driven = true
	_floating = true


func _latch_leap(m: MoveData) -> void:
	var reach := _leap_reach(m)
	_leap_from = global_position
	var at := aim_target()
	var to := at.global_position if at != null else global_position + _fwd() * reach
	var hop := Vector3(to.x - _leap_from.x, 0.0, to.z - _leap_from.z)
	if hop.length() > reach:
		hop = hop.normalized() * reach
	_leap_to = _inside_ring(_leap_from + hop)
	event.emit(&"leap_target", {"slot": slot, "position": _leap_to, "frames": m.lunge_frames})


## Farthest a leap / dash-through may go (MoveData.leap_range, else Fortress
## fall's).
static func _leap_reach(m: MoveData) -> float:
	return m.leap_range if m.leap_range > 0.0 else Tuning.boss.fortress_fall_max_range


## `p` (on the floor) pulled inside the arena ring.
func _inside_ring(p: Vector3) -> Vector3:
	if director == null:
		return p
	var rim := maxf(director.arena_radius - tuning.body_radius, 0.0)
	var flat := Vector2(p.x, p.z)
	if flat.length() > rim:
		flat = flat.normalized() * rim
	return Vector3(flat.x, 0.0, flat.y)


## Ring `i` of a stomp move: the last of several (Avalanche) and a leap's
## landing (Fortress fall) are bigger, the get-up stomp's (Quake rise) short.
func _spawn_ring(m: MoveData, i: int) -> void:
	var bt := Tuning.boss
	var scale := 1.0
	if m.ring_scale > 0.0:
		scale = m.ring_scale
	elif (m.spawn_count > 1 and i == m.spawn_count - 1) or m.leap_height > 0.0:
		scale = bt.avalanche_last_ring_scale
	elif def != null and m.id == def.getup_attack:
		scale = bt.quake_ring_scale
	Hazard.spawn_ring(director, self, m.spawn_move, global_position, scale)
	event.emit(&"stomp", {"slot": slot, "position": global_position, "big": scale > 1.0})


# =============================================================================
# Rend (Clawer, docs/story_generals_kits.md §4.3)
# =============================================================================

func _add_frenzy(points: int) -> void:
	var top := frenzy_max()
	_frenzy_idle = 0
	_frenzy_cool_tick = 0
	if points <= 0 or top <= 0 or _frenzy >= top:
		return
	_frenzy = mini(_frenzy + points, top)
	event.emit(&"frenzy_up", {"slot": slot, "frenzy": _frenzy, "max": top})


func _reset_frenzy(why: StringName) -> void:
	_frenzy_idle = 0
	_frenzy_cool_tick = 0
	if _frenzy <= 0:
		return
	_frenzy = 0
	event.emit(&"frenzy_reset", {"slot": slot, "why": why, "position": global_position + Vector3.UP})


## Frenzy cools after frenzy_cool_delay_frames without a clean hit (not while
## Feral), and is gone the moment it is knocked down.
func _tick_frenzy() -> void:
	if _frenzy <= 0:
		return
	if state == State.KNOCKDOWN or state == State.KO:
		_reset_frenzy(&"knockdown")
		return
	if is_feral() or state == State.PHASE_TURN:
		return
	var bt := Tuning.boss
	if _frenzy_idle < bt.frenzy_cool_delay_frames:
		_frenzy_idle += 1
		return
	_frenzy_cool_tick += 1
	if _frenzy_cool_tick >= bt.frenzy_cool_per_frames:
		_frenzy_cool_tick = 0
		_frenzy -= 1


## Thin skin: a perfect dodge on one of its strikes resets its frenzy and
## leaves it reeling (longer than a perfect duck leaves anyone).
func _on_rend_dodged(hb: Hitbox) -> void:
	_reset_frenzy(&"perfect_dodge")
	if hb.is_melee:
		_stagger(maxi(Tuning.boss.rend_perfect_dodge_stagger_frames, tuning.perfect_duck_stagger_frames))


## Twitch: the slash's wind-up turns into a side sway (stick side, else the
## other side from last time): no hitbox ever came out.
func _feint_sway() -> void:
	var sx := _input.move().x
	var right := _move_serial % 2 == 0
	if sx > tuning.strike_dir_threshold:
		right = true
	elif sx < -tuning.strike_dir_threshold:
		right = false
	event.emit(&"feint", {"slot": slot, "position": global_position})
	_dodge_buf_dir = InputFrame.Dodge.RIGHT if right else InputFrame.Dodge.LEFT
	_dodge_buf_frames = 1
	_dodge_press_armed = false
	_try_dodge()


## Dash-through (Cross-up, Crosswind): from lunge_start, a run along the floor
## through the target's spot to `dash_through` past it, then a snap round to
## face it (the slash comes from behind).
func _tick_dash_through(m: MoveData, f: int) -> void:
	if f == m.lunge_start:
		_latch_dash_through(m)
	var t := float(f - m.lunge_start + 1) / float(maxi(m.lunge_frames, 1))
	var p := _leap_from.lerp(_leap_to, t)
	global_position = Vector3(p.x, global_position.y, p.z)
	_vel = Vector3.ZERO
	_driven = true
	if f == m.lunge_start + m.lunge_frames - 1:
		_face_aim(PI)


func _latch_dash_through(m: MoveData) -> void:
	_leap_from = Vector3(global_position.x, 0.0, global_position.z)
	_leap_to = _past_target(_leap_reach(m), m.dash_through)
	event.emit(&"dash_through", {"slot": slot, "position": _leap_from, "to": _leap_to})


## Spot `past` m behind the aim target as seen from _leap_from, at most
## `reach` m away, inside the ring; straight ahead with no target.
func _past_target(reach: float, past: float) -> Vector3:
	var at := aim_target()
	var dir := _fwd()
	var end := _leap_from + dir * reach
	if at != null:
		var spot := Vector3(at.global_position.x, 0.0, at.global_position.z)
		var to := spot - _leap_from
		if to.length() > 0.01:
			dir = to.normalized()
			end = _leap_from + dir * minf(to.length() + past, reach)
			if _inside_ring(end).distance_to(end) > 0.01:
				# Target by the rim: past it at 45 degrees to the side the ring
				# leaves room on, so the run still goes by it.
				var side := Vector3(-dir.z, 0.0, dir.x)
				var best := end
				var best_out := INF
				for s: float in [1.0, -1.0]:
					var e := spot + (dir + side * s).normalized() * past
					var out := _inside_ring(e).distance_to(e)
					if out < best_out:
						best_out = out
						best = e
				end = best
	return _inside_ring(end)


# =============================================================================
# Veil (Phantom, docs/story_generals_kits.md §4.5)
# =============================================================================

## States it can't vanish out of a hit from: its own attacks and throws (the
## whiff is the punish), a ki charge and its lag (dry, it is open), and
## anything that already has it helpless.
const NO_VEIL: Array[int] = [State.ATTACK, State.THROW, State.THROWN, State.CHARGE, State.CHARGE_END,
	State.GUARD_BREAK, State.RECOIL, State.KNOCKDOWN, State.VANISH_WAIT, State.TAUNT, State.REVIVE,
	State.FROZEN]


## It has the skill, off cooldown, in a state it can veil from (ki aside).
func _can_veil() -> bool:
	return has_skill(&"veil") and _veil_cooldown <= 0 and state not in NO_VEIL and not in_vanish_battle()


## Veil: the clean hit `hb` about to land finds nobody; it vanishes and comes
## back around the attacker like a vanish escape. Costs veil_cost() ki, then
## a cooldown; without the ki the hit simply lands. (Throws never ask.)
func _try_veil(hb: Hitbox) -> bool:
	if not _can_veil():
		return false
	var cost := veil_cost()
	if ki <= 0.0 or ki + 0.0001 < cost:
		return false
	_add_ki(-cost)
	_veil_cooldown = Tuning.boss.veil_cooldown_frames
	_end_attacker_combo()
	_clear_buffer()
	event.emit(&"veil", {"slot": slot, "attacker_slot": hb.attacker.slot if hb.attacker else -1,
		"position": global_position})
	_tp_anchor_slot = hb.attacker.slot if hb.attacker else -1
	_enter_teleport(TeleportKind.VEIL)
	return true


## Extra frames an Unmasked phantom takes to reappear.
func _unmasked_extra() -> int:
	return Tuning.boss.unmasked_reappear_extra_frames if is_unmasked() else 0


## A small seeded pick, 0 .. n - 1 (same on every peer: match seed, tick,
## slot).
func _seeded(n: int) -> int:
	var rng := RandomNumberGenerator.new()
	var match_seed := director.config.rng_seed if director != null and director.config != null else 0
	rng.seed = hash([match_seed, director.tick if director != null else 0, slot])
	return rng.randi_range(0, maxi(n - 1, 0))


## Blink (MoveData.blink), one tick of the lunge frames: gone, then standing
## at the latched spot facing the target on the last of them. Unmasked it
## takes longer (the move's clock waits).
func _tick_blink(m: MoveData, f: int) -> void:
	_vel = Vector3.ZERO
	_driven = true
	_floating = true
	if not _blinking:
		_blinking = true
		_blink_hold = _unmasked_extra()
		event.emit(&"blink", {"slot": slot, "position": global_position})
		if m.mirrors <= 0:  # (Hall of mirrors brings its own)
			_leave_illusions(aim_target(), 0.0)
	var left := m.lunge_start + m.lunge_frames - 1 - f + _blink_hold
	if not _blink_latched and (m.blink_latch <= 0 or left <= m.blink_latch):
		_blink_latched = true
		_latch_blink(m)
	if _blink_hold > 0:
		_blink_hold -= 1
		_state_frame -= 1
		return
	if left > 0:
		return
	_blinking = false
	global_position = _leap_to
	_face_aim(PI)
	event.emit(&"reappear", {"slot": slot, "position": global_position})
	for i in m.mirrors:
		# _leap_from is the ring's centre: the others stand evenly round it.
		var spot := _inside_ring(_leap_from + DetMath.rotate_y(_leap_to - _leap_from, TAU * (i + 1) / (m.mirrors + 1)))
		_queue_illusion(spot, DetMath.yaw_of(_leap_from - spot), true)


func _latch_blink(m: MoveData) -> void:
	_leap_from = Vector3(global_position.x, 0.0, global_position.z)
	if m.blink_ring <= 0.0:
		_leap_to = _past_target(_leap_reach(m), m.blink_through)
		return
	var at := aim_target()
	if at != null:
		_leap_from = Vector3(at.global_position.x, 0.0, at.global_position.z)
	# A seeded direction the ring has room in (all of them, away from the rim).
	var k := _seeded(BLINK_DIRECTIONS)
	for i in BLINK_DIRECTIONS:
		var a := TAU * ((k + i) % BLINK_DIRECTIONS) / BLINK_DIRECTIONS
		var p := _leap_from + Vector3(DetMath.sin(a), 0.0, DetMath.cos(a)) * m.blink_ring
		_leap_to = _inside_ring(p)
		if _leap_to.distance_to(p) < 0.01:
			return


## Cloak drag: the break window is over, so both are gone, to come out
## cloak_drag_distance away (behind for a back throw) with the victim held up
## in the air; _tick_throw drops it as the hold ends.
func _start_cloak_drag() -> void:
	var dir := -_fwd() if _throw_back else _fwd()
	_throw_back = false
	_leap_to = _inside_ring(global_position + dir * Tuning.boss.cloak_drag_distance)
	_hold_tick = 0
	_hold_remaining = maxi(_move.hold_frames, Tuning.boss.cloak_hidden_frames + 1) + _unmasked_extra()
	event.emit(&"cloak_drag", {"slot": slot, "target_slot": _grab_partner_slot, "position": global_position})
	_leave_illusions(_grabbed_victim(), 0.0)


## Where a Cloak drag holds `victim`: at arm's length, up high once it goes.
func _cloak_held_at(victim: Fighter) -> Vector3:
	return global_position + _fwd() * _throw_hold_distance(victim) \
			+ (Vector3.UP * Tuning.boss.cloak_drop_height if is_holding() else Vector3.ZERO)


func _cloak_hidden_frames() -> int:
	return Tuning.boss.cloak_hidden_frames + _unmasked_extra()


## Gone in a Cloak drag (this fighter is the thrower).
func _is_cloaked() -> bool:
	return state == State.THROW and _move != null and _move.hold_kind == &"cloak" and _hold_remaining > 0 \
			and _hold_tick < _cloak_hidden_frames()


# --- Illusions ----------------------------------------------------------------

## A teleport while Unmasked leaves illusions: one where it stood, the next
## ones round `around` on the side it isn't heading for (`heading`: -1 left,
## 1 right, 0 = seeded).
func _leave_illusions(around: Fighter, heading: float) -> void:
	if not is_unmasked():
		return
	var bt := Tuning.boss
	var here := Vector3(global_position.x, 0.0, global_position.z)
	var side := -heading if heading != 0.0 else (1.0 if _seeded(2) == 0 else -1.0)
	for i in bt.unmasked_illusions:
		var spot := here
		var yaw := _yaw
		if i > 0 and around != null and around != self:
			var c := Vector3(around.global_position.x, 0.0, around.global_position.z)
			spot = _inside_ring(c + DetMath.rotate_y(here - c, DetMath.deg_to_rad(bt.illusion_fan_deg * i * side)))
			yaw = DetMath.yaw_of(c - spot)
		elif i > 0:
			spot = _inside_ring(here + _right() * (bt.illusion_side_distance * i * side))
		_queue_illusion(spot, yaw, false)


func _queue_illusion(at: Vector3, yaw: float, mirror: bool) -> void:
	_illusion_queue.append([at, yaw, mirror])


## The illusions asked for since the last call (MatchDirector, end of tick).
func take_illusion_queue() -> Array:
	var q := _illusion_queue
	_illusion_queue = []
	return q


## MatchDirector.spawn_illusion: stand this illusion up at `at`.
func begin_illusion(at: Vector3, yaw: float, mirror: bool) -> void:
	reset_for_round(Transform3D(DetMath.yaw_basis(yaw), at))
	_illusion_left = Tuning.boss.illusion_lifetime_frames
	_illusion_mirror = mirror
	_invuln_frames = Tuning.boss.illusion_solid_frames
	_copy_phantom(_fighter(illusion_of))


## The phantom this fighter is locked on left `fresh` illusions: the lock ends
## up on one of them or stays (a seeded pick), so it doesn't give the real
## one away. Not while the target can't change hands.
func be_fooled_by(fresh: Array[Fighter]) -> void:
	if fresh.is_empty() or not _can_retarget():
		return
	var k := _seeded(fresh.size() + 1)
	if k < fresh.size():
		target = fresh[k]


## States of the phantom an illusion plays along with; in any other one
## (gone, reeling, holding someone) it just stands there.
const MIRRORED: Array[int] = [State.IDLE, State.WALK, State.DASH, State.JUMP, State.ATTACK, State.DODGE,
	State.GUARD, State.CHARGE, State.CHARGE_END, State.TAUNT, State.PHASE_TURN]


## An illusion's whole tick: do what the phantom does, from where it stands,
## at the phantom's own target. Its phantom ticks first (it joined later).
func _tick_illusion() -> void:
	_illusion_left -= 1
	_invuln_frames = maxi(_invuln_frames - 1, 0)
	var o := _fighter(illusion_of)
	var dancing := o != null and o.state == State.ATTACK and o._move != null and o._move.keeps_mirrors
	if o == null or o.is_ko() or _illusion_left <= 0 or (_illusion_mirror and not dancing):
		sim_dead = true  # the director removes it
		event.emit(&"illusion_fade", {"slot": slot, "position": global_position})
		return
	var frozen := state == o.state and _state_frame == o._state_frame and _move_serial == o._move_serial
	_copy_phantom(o)
	_vel = Vector3.ZERO
	if state != o.state:
		_face_toward(target, _turn_step())
		return
	if state != State.DODGE:
		_face_toward(target, _turn_step())
	if frozen:
		return  # hitstop: hold the pose
	_vel = _to_world2(o.walk_direction())
	global_position = _inside_ring(global_position + _vel / Tuning.match_rules.tick_rate)
	global_position.y = o.global_position.y


func _copy_phantom(o: Fighter) -> void:
	if o == null:
		return
	# Looks: the same bars over its head, the same phase, the same frost tint.
	health = o.health
	ki = o.ki
	_frost = o._frost
	boss_phase = o.boss_phase
	if o.target != null and not o.target.is_ko():
		target = o.target
	var plays := o.state in MIRRORED and not o._blinking
	var was := state
	var was_serial := _move_serial
	state = o.state if plays else State.IDLE
	_state_frame = o._state_frame if plays else (_state_frame + 1 if was == State.IDLE else 0)
	_move = o._move if plays else null
	_move_serial = o._move_serial
	if not plays:
		global_position.y = 0.0
	_dodge_dir = o._dodge_dir
	_dodge_kind = o._dodge_kind
	_duck_variant = o._duck_variant
	_guard_pose = o._guard_pose
	_charging = o._charging and plays
	_charge_due = o._charge_due and plays
	_charge = o._charge
	_recovery_extra = o._recovery_extra
	if state != was or (state == State.ATTACK and _move_serial != was_serial):
		state_changed.emit(STATE_NAMES[state])


## Anything that hits an illusion pops it: the swing is wasted (it counts as
## blocked: no combo, no cancels on hit) and the phantom gets a little ki.
func _pop_illusion(hb: Hitbox) -> Contact:
	if sim_dead or _invuln_frames > 0 or (hb.attacker != null and hb.attacker.slot == illusion_of):
		return Contact.NONE
	sim_dead = true  # the director removes it
	var o := _fighter(illusion_of)
	if o != null and not o.is_ko():
		o._add_ki(Tuning.boss.illusion_pop_ki_bars * o.tuning.ki_bar_size)
	event.emit(&"illusion_pop", {"slot": slot, "attacker_slot": hb.attacker.slot if hb.attacker else -1,
		"position": global_position})
	return Contact.BLOCKED


## Beam direction: flat along the facing, or from the air down at the
## target (beam height above their feet).
func _beam_aim(shot: MoveData) -> Vector3:
	var dir := _fwd()
	var at := aim_target()
	if at == null or not is_airborne():
		return dir
	var from := global_position + Vector3.UP * shot.hitbox_offset.y
	var to := at.global_position + Vector3.UP * shot.hitbox_offset.y
	return (to - from).normalized() if (to - from).length_squared() > 0.0001 else dir


# =============================================================================
# Hit reactions
# =============================================================================

## Within guard_half_angle_deg of facing `from` (ground plane).
func _is_facing(from: Vector3) -> bool:
	return _is_within(from, tuning.guard_half_angle_deg)


## `from` lies within `half_angle_deg` of the facing (ground plane).
func _is_within(from: Vector3, half_angle_deg: float) -> bool:
	var to := from - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return true
	return DetMath.rad_to_deg(DetMath.angle_to(_fwd(), to.normalized())) <= half_angle_deg


## The guard's GuardResult against `hb`, or -1 when not guarding at all
## (not in a guard state, or hit from behind).
func _guard_result_for(hb: Hitbox) -> int:
	if _shield_covers(hb):  # Aegis: every height, no ki, strikes pushed off
		if hb.move.is_unblockable:
			return MoveData.GuardResult.UNBLOCKABLE
		return MoveData.GuardResult.PUSH_OFF if hb.is_melee else MoveData.GuardResult.PLAIN
	if shield_up() and (state == State.GUARD or state == State.GUARD_STUN):
		return -1  # past the shield's edge: open
	if state not in [State.GUARD, State.GUARD_STUN, State.COUNTER, State.DEFLECT]:
		return -1
	if not _is_facing(hb.origin):
		return -1
	return hb.move.guard_result(guard_pose(), hb.short_charge)


## Opening frames of the counter stance that catch a hit (wider Unbound).
func counter_window() -> int:
	return tuning.counter_guard_window_frames + (Tuning.boss.unbound_counter_window_bonus if is_unbound() else 0)


## Counter stance catching the first hit of a string in its opening frames.
## If def.counter is a throw/hold (Grappler's Reversal), grabs the attacker
## directly into the arm-lock hold instead of swinging.
func _try_counter_guard(hb: Hitbox) -> bool:
	if state != State.COUNTER or _state_frame >= counter_window() or hb.move.is_unblockable:
		return false
	# (Aegis catches any hit of a string, not only the first.)
	if not hb.is_melee or not (hb.opens_string or has_skill(&"aegis")) \
			or hb.attacker == null or not _is_facing(hb.origin):
		return false
	event.emit(&"counter_guard", {"slot": slot, "attacker_slot": hb.attacker.slot, "position": global_position})
	if director:
		director.request_world_freeze(tuning.counter_guard_freeze_frames)
	var cm := def.move(def.counter) if def != null and def.counter != &"" else null
	if cm != null and cm.is_throw and not hb.attacker._is_down() and not hb.attacker.is_gilded():
		var attacker := hb.attacker
		_move = cm
		_move_serial += 1
		_throw_back = false
		attacker._end_vanish_battle(slot)
		attacker._enter(State.THROWN)
		attacker._grab_partner_slot = slot
		attacker._vel = Vector3.ZERO
		attacker._throw_breakable = not cm.hold_unbreakable
		_on_grab(attacker)
		return true
	hb.attacker._recoil(tuning.counter_guard_recoil_frames, Vector3.ZERO)
	if cm == null or not cm.is_throw or not hb.attacker.is_gilded():  # (nobody holds him)
		_start_move_id(def.counter)
	return true


## MoveData.armor_hits: a light hit during the startup or active frames takes
## reduced damage and doesn't interrupt the move (reported like a block: the
## attacker gets no combo). Heavies, supers, stuns, guard breaks and throws go
## through. MoveData.super_armor: only ultimates and throws do.
func _try_armor(hb: Hitbox) -> bool:
	if state != State.ATTACK or _state_frame >= _move.startup + _move.active:
		return false
	if _move.super_armor:
		if hb.move.is_ultimate or hb.move.is_unblockable:
			return false
	elif _armor_left <= 0 or hb.move.is_heavy or not hb.move.grants_hit_ki or hb.stun_frames > 0:
		return false
	else:
		_armor_left -= 1
	var dmg := hb.move.damage * hb.damage_mult * tuning.armor_damage_ratio * damage_taken_mult
	_set_health(maxf(health - dmg, minf(health, tuning.chip_min_health)))  # armor can't KO
	_emit_hit(hb, dmg, true, MoveData.GuardResult.PLAIN)
	if _move.super_armor:
		_check_boss_phase()  # (he tanks on past the threshold otherwise)
	return true


## Throwing an ultimate (its whole length, a grab's hold included): a weak ki
## blast (up to FighterTuning.ultimate_armor_ki_power) takes reduced damage and
## doesn't interrupt it, however many land. Stronger ki, beams and strikes do.
## Plates still take it first.
func _try_ultimate_armor(hb: Hitbox) -> bool:
	if not (state == State.ATTACK or state == State.THROW) or _move == null or not _move.is_ultimate:
		return false
	if not hb.source is KiBlast or hb.move.ki_power > tuning.ultimate_armor_ki_power:
		return false
	if _try_plate(hb) == PlateResult.HELD:
		return true
	var dmg := hb.move.damage * hb.damage_mult * tuning.armor_damage_ratio * damage_taken_mult
	_set_health(maxf(health - dmg, minf(health, tuning.chip_min_health)))  # armor can't KO
	_emit_hit(hb, dmg, true, MoveData.GuardResult.PLAIN)
	return true


func _take_blocked(hb: Hitbox, res: int) -> void:
	if hb.attacker != null and hb.attacker.has_skill(&"frost"):
		_add_frost(roundi(hb.move.frost_on_hit * Tuning.boss.frost_guard_ratio), true)
	if _shield_covers(hb):
		_take_shielded(hb, res)
		return
	var m := hb.move
	var chip := m.damage * hb.damage_mult * tuning.guard_chip_ratio * damage_taken_mult
	_set_health(maxf(health - chip, minf(health, tuning.chip_min_health)))  # chip can't KO
	var push := hb.world_knockback(global_position) * tuning.guard_pushback_ratio * tuning.knockback_taken_mult
	push.y = 0.0
	# A charge strike guarded in the wrong pose crashes it.
	# A guard-crushing move (Helm butt) crashes any guard but a perfect push-off.
	var perfect := res == MoveData.GuardResult.PUSH_OFF or res == MoveData.GuardResult.PUSH_STOP
	var crash := (hb.breaks_wrong_guard and guard_pose() != m.height) or (m.crushes_guard and not perfect)
	match res:
		MoveData.GuardResult.KI_GUARD:
			push *= tuning.ki_guard_push_ratio
			_add_ki(-m.guard_ki_cost * hb.guard_ki_mult)
			crash = crash or ki <= 0.0
		MoveData.GuardResult.PUSH_OFF, MoveData.GuardResult.PUSH_STOP:
			push *= tuning.ki_guard_push_ratio
			_add_ki(tuning.ki_gain_on_push_off)
			var stop := res == MoveData.GuardResult.PUSH_STOP
			if hb.is_melee and hb.attacker != null and not crash:
				hb.attacker._recoil(tuning.push_off_recoil_frames,
						hb.forward_at(global_position) * -tuning.push_off_recoil_speed)
			if stop and director:
				director.request_world_freeze(tuning.push_stop_freeze_frames)
			event.emit(&"push_off", {"slot": slot, "attacker_slot": hb.attacker.slot if hb.attacker else -1,
				"position": global_position, "stop": stop})
	if crash:
		_guard_crash()
	else:
		_enter(State.GUARD_STUN)
		_state_len = m.guard_stun
	_vel.x = push.x
	_vel.z = push.z
	_emit_hit(hb, chip, true, res)


## Guard crash (BT3 exhaustion): wide open until it times out or is mashed
## out; ends with a small ki refill.
func _guard_crash() -> void:
	_enter(State.GUARD_BREAK)
	_state_len = tuning.guard_break_stun_frames
	_guard_crashed = true
	event.emit(&"guard_break", {"slot": slot, "position": global_position})


func _take_hit(hb: Hitbox) -> void:
	var m := hb.move
	var attacker := hb.attacker
	var in_combo := _in_combo_state()
	if not in_combo:
		_clear_combo_segment()
		_combo_hits_taken = 0
		if attacker != null and not attacker._has_victim_in_combo(self):
			attacker._set_combo(0)
			attacker._teleports_in_combo = 0
			attacker._air_smashed_in_combo = false
	var scaled_hits := maxi(_combo_hits_taken - tuning.combo_scaling_start_hit + 1, 0)
	var scale := maxf(1.0 - tuning.combo_scaling_step * scaled_hits, tuning.combo_scaling_min)
	_combo_hits_taken += 1
	var dmg := m.damage * hb.damage_mult * scale
	if state == State.TAUNT:
		dmg *= tuning.taunt_counter_damage_mult
	elif state == State.VENT:
		dmg *= Tuning.boss.vent_damage_mult
	elif is_kneeling():
		dmg *= Tuning.boss.gilded_kneel_damage_mult
	elif state == State.FROZEN:
		dmg *= Tuning.boss.frozen_damage_mult
		event.emit(&"ice_shatter", {"slot": slot, "position": global_position})
	if _shield == Shield.OUT or is_unbound():
		drop_shield()  # it won't be there to catch it
	dmg *= damage_taken_mult
	var second_wind := _try_second_wind(dmg)
	if second_wind:
		dmg = maxf(health - 1.0, 0.0)
	_set_health(health - dmg)
	_add_ki(tuning.ki_gain_on_hit_taken)
	if _vanish_battle != null:
		_end_vanish_battle(attacker.slot if attacker else -1)
	if attacker != null:
		attacker._on_hit_dealt(m, self)
	var kb := hb.world_knockback(global_position) * tuning.knockback_taken_mult
	var was_juggle := state == State.KNOCKDOWN
	var loop := _is_loop_hit(hb, was_juggle)
	var stood := false
	if health <= 0.0:
		_enter_ko(kb)
	elif is_gilded():
		_take_gilded(dmg)
	elif _stands_ground(hb):
		_vel = Vector3.ZERO
		event.emit(&"stand_ground", {"slot": slot, "position": global_position})
		if attacker != null:
			target = attacker  # whoever it is that won't stop
		_face_target(TAU)
		_start_move_id(def.close_light)
		stood = true
	elif loop:
		_push_out(hb)
	elif m.knockdown and hb.knockdown_ok and not was_juggle and has_passive(&"iron_skin") \
			and attacker != null and _is_minion(attacker):
		# Iron skin (story passive): a minion's knockdown is a flinch.
		_enter(State.HITSTUN)
		_state_len = m.hitstun
		_vel = Vector3(kb.x, 0.0, kb.z)
	elif (m.knockdown and hb.knockdown_ok) or was_juggle:
		_enter(State.KNOCKDOWN)
		_land_frame = -1
		_vel = kb
		if was_juggle and kb.y >= 0.0 and not m.ground_bounce:
			# God Hand juggle: every hit keeps them up and close (slams still slam).
			_vel = Vector3(kb.x * tuning.juggle_knockback_mult, maxf(kb.y, tuning.juggle_pop_velocity),
				kb.z * tuning.juggle_knockback_mult)
		_bounce_pending = m.ground_bounce
		if _vel.y > 0.0:
			global_position.y = maxf(global_position.y, 0.001)
		event.emit(&"knockdown", {"slot": slot, "position": global_position})
	elif hb.stun_frames > 0:
		_stagger(hb.stun_frames)
		_vel = Vector3(kb.x, 0.0, kb.z)
	else:
		_enter(State.HITSTUN)
		_state_len = m.hitstun
		_vel = Vector3(kb.x, kb.y if is_airborne() else 0.0, kb.z)
	_emit_hit(hb, dmg, false)
	if stood:
		_end_attacker_combo()
	if health > 0.0:
		_check_boss_phase()


## Second wind (story passive): the first blow of a stage that would take
## this fighter to 0 leaves it at 1 HP with the passive's invulnerable
## frames instead. Once per stage (StoryStage keeps the use: sim state).
func _try_second_wind(dmg: float) -> bool:
	if health - dmg > 0.0 or health <= 1.0 or not has_passive(&"second_wind") \
			or director == null or director.story == null or not director.story.use_second_wind(slot):
		return false
	_invuln_frames = maxi(_invuln_frames, roundi(StoryBuild.passive_amount(&"second_wind")))
	event.emit(&"second_wind", {"slot": slot, "position": global_position})
	return true


func _in_combo_state() -> bool:
	return state == State.HITSTUN or state == State.KNOCKDOWN or state == State.GUARD_BREAK \
			or state == State.FROZEN


## Another fighter (not `except`) is still reeling from a combo this fighter
## started: hitting a fresh victim then extends the combo instead of
## restarting it (one strike cleaving a crowd counts every victim).
func _has_victim_in_combo(except: Fighter) -> bool:
	if director == null:
		return false
	for f in director.fighters:
		if f != except and f != self and f._last_attacker_slot == slot and f._in_combo_state():
			return true
	return false


## Anti-loop bookkeeping for a clean hit (BT3: by reaction, not by move):
## true if a melee hit repeats a special reaction (Hitbox.loop_group) of the
## current combo segment, or relaunches past juggle_max_relaunches. Plain
## hits (no loop_group) never loop: strings don't fail, loops do.
func _is_loop_hit(hb: Hitbox, was_juggle: bool) -> bool:
	if was_juggle:
		_combo_relaunches += 1
	var loop := was_juggle and _combo_relaunches > tuning.juggle_max_relaunches
	var activation := hb.hit_id >> 8
	if hb.is_melee and hb.attacker != null and activation != _combo_last_melee:
		_combo_last_melee = activation
		if hb.loop_group != &"":
			if hb.loop_group in _combo_reactions_taken:
				loop = true
			else:
				_combo_reactions_taken.append(hb.loop_group)
	return loop


## Loop breaker: knocked away along the hit with no lift, ending the combo.
func _push_out(hb: Hitbox) -> void:
	_enter(State.KNOCKDOWN)
	_land_frame = -1
	var fwd := hb.forward_at(global_position)
	var away := Vector3(fwd.x, 0.0, fwd.z).normalized() * tuning.loop_pushout_speed
	_vel = Vector3(away.x, minf(_vel.y, 0.0), away.z)
	event.emit(&"knockdown", {"slot": slot, "position": global_position})


func _clear_combo_segment() -> void:
	_combo_reactions_taken.clear()
	_combo_relaunches = 0
	_combo_last_melee = -1


func _enter_ko(kb: Vector3) -> void:
	_end_vanish_battle(_vanish_partner_slot())
	_enter(State.DOWNED if downable else State.KO)
	_land_frame = -1
	_vel = kb
	_vel.y = maxf(_vel.y, 0.0)
	if _vel.y > 0.0:
		global_position.y = maxf(global_position.y, 0.001)
	if downable:
		_downs += 1
		_down_frames = 0
		_reviver_slot = -1
		_revive_done = 0
		event.emit(&"downed", {"slot": slot, "position": global_position})
	else:
		event.emit(&"ko", {"slot": slot, "position": global_position})


## KO, downed or out: lying (or falling) with 0 HP, no actions, no hurtbox.
func _is_down() -> bool:
	return state == State.KO or state == State.DOWNED or state == State.OUT


# --- Downed / revive (co-op) ------------------------------------------------

## Falls like a KO; once on the floor the bleed-out clock runs unless a
## revive is in progress.
func _tick_downed() -> void:
	_tick_knockdown()
	if _land_frame < 0 or _reviver_slot >= 0:
		return
	if director != null and (director.in_scene() or (director.coop != null and director.coop.in_entrance())):
		return  # nobody can come to help
	_down_frames += 1
	if _down_frames >= bleed_out_limit():
		_enter(State.OUT)
		event.emit(&"out", {"slot": slot})


## Closest downed, landed teammate in revive range nobody else is reviving
## (lowest slot on ties), or null.
func _revive_candidate() -> Fighter:
	if director == null:
		return null
	var best: Fighter = null
	var best_d := INF
	var r := Tuning.coop.revive_range
	for f in director.fighters:
		if f == self or f.team != team or f.state != State.DOWNED or f._land_frame < 0 or f._reviver_slot >= 0:
			continue
		var d := Vector2(f.global_position.x - global_position.x, f.global_position.z - global_position.z).length()
		if d > r:
			continue
		if d < best_d or (is_equal_approx(d, best_d) and best != null and f.slot < best.slot):
			best = f
			best_d = d
	return best


func _try_start_revive() -> bool:
	var downed := _revive_candidate()
	if downed == null:
		return false
	_enter(State.REVIVE)
	_vel = Vector3.ZERO
	_revive_target_slot = downed.slot
	downed._reviver_slot = slot
	downed._revive_done = 0
	event.emit(&"revive_start", {"slot": downed.slot, "reviver_slot": slot})
	return true


## Rooted for coop.revive_frames once started (a tap is enough); the progress
## lives on the downed fighter. A hit knocks us out of the state (cancel); a
## dodge or a GUARD press backs out of it (also cancels) to answer a threat.
func _tick_revive() -> void:
	var downed := _fighter(_revive_target_slot)
	if downed == null or downed.state != State.DOWNED or downed._reviver_slot != slot:
		_enter(State.IDLE)  # revived (or gone) by other means
		return
	if _try_dodge():
		return  # _enter cancels the revive
	if _input.just_pressed(InputFrame.Btn.GUARD):
		_enter_guard()
		return
	_face_toward(downed, _turn_step())
	var d := Vector2(downed.global_position.x - global_position.x, downed.global_position.z - global_position.z).length()
	if d > Tuning.coop.revive_range:
		_enter(State.IDLE)  # _enter cancels the revive
		return
	downed._revive_done += 1
	if downed._revive_done >= Tuning.coop.revive_frames:
		downed._finish_revive(slot, downed.revived_health_ratio())
		_revive_target_slot = -1
		_enter(State.IDLE)


## Leaving REVIVE before it completed: the downed fighter's progress resets.
func _stop_reviving() -> void:
	var downed := _fighter(_revive_target_slot)
	_revive_target_slot = -1
	if downed == null or downed.state != State.DOWNED or downed._reviver_slot != slot:
		return
	downed._reviver_slot = -1
	downed._revive_done = 0
	event.emit(&"revive_cancel", {"slot": downed.slot, "reviver_slot": slot})


func _finish_revive(reviver_slot: int, health_ratio: float) -> void:
	_reviver_slot = -1
	_revive_done = 0
	_down_frames = 0
	_vel = Vector3.ZERO
	_frost = 0  # up again, warm
	_frost_wait = 0
	_frost_tick = 0
	_set_health(tuning.max_health * health_ratio)
	ki = 0.0
	ki_changed.emit(ki, ki_max())
	_wake_up()
	event.emit(&"revived", {"slot": slot, "reviver_slot": reviver_slot})


func _on_perfect_dodge(hb: Hitbox) -> void:
	_add_ki(tuning.ki_gain_on_perfect_dodge)
	_counter_frames = tuning.perfect_dodge_counter_frames
	event.emit(&"perfect_dodge", {
		"slot": slot, "attacker_slot": hb.attacker.slot if hb.attacker else -1,
		"dodge": DODGE_NAMES[_dodge_dir], "position": global_position + Vector3.UP,
	})
	if hb.attacker != null and hb.attacker.has_skill(&"rend"):
		hb.attacker._on_rend_dodged(hb)  # its stagger covers the perfect duck's
	elif _dodge_dir == InputFrame.Dodge.FORWARD and hb.is_melee and hb.attacker != null:
		if hb.attacker.is_gilded():
			hb.attacker._gild_damage += Tuning.boss.gilded_duck_stagger
		else:
			hb.attacker._stagger(tuning.perfect_duck_stagger_frames)
	if has_passive(&"perfect_payout") and hb.attacker != null and director != null and director.story != null:
		director.story.shake_loose(hb.attacker, roundi(StoryBuild.passive_amount(&"perfect_payout")))


## Forced open stance (perfect duck punish). Uses the GuardBreak state.
func _stagger(frames: int) -> void:
	if _is_down():
		return
	_enter(State.GUARD_BREAK)
	_state_len = frames
	event.emit(&"stagger", {"slot": slot, "position": global_position})


func _on_hit_dealt(m: MoveData, victim: Fighter) -> void:
	_since_hit_landed = 0
	_last_victim_slot = victim.slot
	_set_combo(combo_hits + 1)
	_momentum = minf(_momentum + tuning.momentum_per_hit, 1.0)
	if m.id == def.air_smash:
		_air_smashed_in_combo = true
	if m.grants_hit_ki:
		_add_ki(tuning.ki_gain_on_hit_dealt + m.ki_gain)
	if has_passive(&"ki_thief") and _is_minion(victim):
		_add_ki(StoryBuild.passive_amount(&"ki_thief"))
	if has_skill(&"rend"):
		_add_frenzy(1 + m.frenzy_on_hit)
	if has_skill(&"frost"):
		victim._add_frost(m.frost_on_hit)
	if m.ki_drain_bars_on_hit > 0.0:
		victim._add_ki(-m.ki_drain_bars_on_hit * victim.tuning.ki_bar_size)
		event.emit(&"ki_torn", {"slot": slot, "victim_slot": victim.slot,
			"position": victim.global_position + Vector3.UP * victim.tuning.body_height * 0.6})


func _emit_hit(hb: Hitbox, dmg: float, blocked: bool, guard_result: int = -1) -> void:
	var chest := global_position + Vector3.UP * (tuning.body_height * 0.6)
	var at := Geometry3D.get_closest_point_to_segment(chest, hb.a, hb.b)
	for i in range(0, hb.fan.size(), 2):  # a swing: wherever in its arc it met us
		var p := Geometry3D.get_closest_point_to_segment(chest, hb.fan[i], hb.fan[i + 1])
		if p.distance_squared_to(chest) < at.distance_squared_to(chest):
			at = p
	event.emit(&"hit", {
		"slot": slot,
		"attacker_slot": hb.attacker.slot if hb.attacker else -1,
		"damage": dmg,
		"position": at,
		"heavy": hb.move.is_heavy,
		"shake": hb.move.shake,
		"charge": hb.charge,
		"blocked": blocked,
		"combo": hb.attacker.combo_hits if hb.attacker else 0,
		"guard_result": guard_result,
		"pose": hb.move.pose,
	})


## Victim left hitstun/knockdown: the attacker's combo is over.
func _end_attacker_combo() -> void:
	var attacker := _fighter(_last_attacker_slot)
	if attacker != null:
		attacker._drop_combo()


## The combo we were landing is over: the next hit starts afresh.
func _drop_combo() -> void:
	_set_combo(0)
	_teleports_in_combo = 0
	_air_smashed_in_combo = false


# =============================================================================
# Helpers
# =============================================================================

func _tick_timers() -> void:
	if _counter_frames > 0:
		_counter_frames -= 1
	if _charge_lag > 0:
		_charge_lag -= 1
	if _dash_cooldown > 0:
		_dash_cooldown -= 1
	if _invuln_frames > 0:
		_invuln_frames -= 1
	if _shrug_frames > 0:
		_shrug_frames -= 1
	if _beaten_frames > 0:
		_beaten_frames -= 1
		if _beaten_frames == 0:
			_beaten_hits = 0
	if _shield_crack_wait > 0:
		_shield_crack_wait -= 1
	if _burn_wait > 0:
		_burn_wait -= 1
	if _veil_cooldown > 0:
		_veil_cooldown -= 1
	if _since_hit_landed < NEVER:
		_since_hit_landed += 1
	if _momentum > 0.0 and _since_hit_landed > tuning.momentum_hold_frames:
		_momentum = maxf(_momentum - tuning.momentum_decay_per_frame, 0.0)


func _apply_motion() -> void:
	var dt := 1.0 / Tuning.match_rules.tick_rate
	var was_air := is_airborne()
	if was_air and not _floating:
		var falling_down := state == State.KNOCKDOWN and _vel.y < 0.0
		_vel.y -= (tuning.knockdown_fall_gravity if falling_down else tuning.gravity) * dt
	elif not _driven:
		var h := Vector2(_vel.x, _vel.z)
		h = h.move_toward(Vector2.ZERO, tuning.ground_friction * dt)
		_vel.x = h.x
		_vel.z = h.y
	global_position += _vel * dt
	if global_position.y <= 0.0:
		global_position.y = 0.0
		if _vel.y < 0.0:
			_vel.y = 0.0
		if was_air:
			_on_land()


func _on_land() -> void:
	var body := state == State.KNOCKDOWN or state == State.KO or state == State.DOWNED or state == State.OUT
	if not (body and _bounce_pending):  # the bounce sounds as ground_bounce
		event.emit(&"land", {"slot": slot, "position": global_position, "body": body})
	match state:
		State.JUMP:
			_enter(State.IDLE)
		State.ATTACK:
			if _move.land_cancel:
				_enter(State.IDLE)
		State.KNOCKDOWN, State.KO, State.DOWNED, State.OUT:
			_vel.x *= 0.5
			_vel.z *= 0.5
		State.DODGE:
			if _dodge_kind == DodgeKind.AIR_TECH:
				_vel.x = 0.0
				_vel.z = 0.0
				_enter(State.IDLE)


func _set_ground_velocity(v: Vector3) -> void:
	_vel.x = v.x
	_vel.z = v.z
	_driven = true


## BT3 approach: a ground lunge drives into the target until the move
## connects or its hitbox's center reaches the target's body (within its
## radius + FighterTuning.lunge_stop_reach), then stops dead, so a fast
## approach doesn't shove the victim along, while a backing-off target is
## still caught. A target off to the side (sidestepped, beyond what the
## attack tracks) is never reached: the lunge runs past.
func _lunge_arrived(m: MoveData) -> bool:
	if _move_connected:
		return true
	var at := aim_target()
	if at == null or m.radial or at.is_vanished():
		return false
	var d := at.global_position - (global_position + _to_world3(m.hitbox_offset))
	d.y = 0.0
	return d.length() <= at.tuning.body_radius + tuning.lunge_stop_reach


func _turn_step() -> float:
	return DetMath.deg_to_rad(tuning.turn_speed_deg) / Tuning.match_rules.tick_rate


func _attack_turn_step() -> float:
	return DetMath.deg_to_rad(tuning.attack_track_turn_deg) / Tuning.match_rules.tick_rate


func _face_target(max_step: float) -> void:
	if not is_free_roaming():
		_face_toward(target, max_step)


## Attack tracking: toward aim_target() (the soft target while free roaming).
func _face_aim(max_step: float) -> void:
	_face_toward(aim_target(), max_step)


func _face_toward(f: Fighter, max_step: float) -> void:
	if f != null:
		_turn_toward(f.global_position, max_step)


## Turn to `at` at once (placing a fighter, not a move of its own).
func face_point(at: Vector3) -> void:
	_turn_toward(at, PI)


func _turn_toward(at: Vector3, max_step: float) -> void:
	var to := at - global_position
	to.y = 0.0
	if to.length_squared() < 0.0001:
		return
	var want := DetMath.yaw_of(to)
	var diff := wrapf(want - _yaw, -PI, PI)
	_set_yaw(_yaw + clampf(diff, -max_step, max_step))


## Fighter in `p_slot` of this match, or null (-1, or no director).
## Target upkeep, before the state acts (it faces and tracks `target`).
func _tick_targeting() -> void:
	if _retarget_timer > 0:
		_retarget_timer -= 1
	if director == null or is_ko():
		return
	if not _free_roam:
		_soft_target_slot = -1
	if not _can_retarget():
		return
	_tick_soft_target()
	if _target_request >= 0:
		var want := _fighter(_target_request)
		_target_request = -1
		if want != null and want.team != team and want.is_targetable():
			target = want
			_target_locked = true
			return
	if _target_press_pending:
		_target_press_pending = false
		var cur := target.slot if target != null else -1
		var cands := _target_candidates()
		var slot_pick := -1
		if _target_press_aim != Vector2.ZERO:
			var aim := Vector3(_target_press_aim.x, 0.0, _target_press_aim.y)
			slot_pick = Targeting.pick_directional(global_position, aim, cands, cur)
		if slot_pick == -1:
			slot_pick = Targeting.cycle_near(global_position, _fwd(), cands, cur, _target_press_dir)
		var pick := _fighter(slot_pick)
		if pick != null:
			target = pick
			_target_locked = true
		return
	if _target_lost():
		retarget_auto()
	elif not _target_locked and _retarget_timer == 0 and state != State.ATTACK and not target.is_vanished():
		retarget_auto()


## Free roam: re-pick the soft target (kept through an attack, which tracks
## it, and while it is only vanished: it's coming back). Like `target`, it
## doesn't change mid dodge / throw / teleport (_can_retarget).
func _tick_soft_target() -> void:
	if not _free_roam:
		return
	var cur := _fighter(_soft_target_slot)
	if cur != null and not cur.is_ko() and cur.team != team \
			and (state == State.ATTACK or cur.is_vanished()):
		return
	_soft_target_slot = Targeting.pick_soft(global_position, _fwd(), _target_candidates(), _soft_target_slot)


## World direction of a fighter-space stick tilted past
## Targeting.intent_stick_threshold (zero under it).
## Free roaming, stick x turns the fighter: only stick y (along the facing)
## is intent.
func _stick_intent(m: Vector2) -> Vector3:
	if _free_roam:
		m.x = 0.0
	if m.length() < Tuning.targeting.intent_stick_threshold:
		return Vector3.ZERO
	return _to_world2(m.normalized())


func _target_lost() -> bool:
	return target == null or target.is_ko() or target.team == team


## Stick space (+Y = toward target) must not turn under a dodge flick or a
## latched HEAVY, nor may a move bound to its partner change hands.
func _can_retarget() -> bool:
	match state:
		State.DODGE, State.TELEPORT, State.VANISH_WAIT, State.THROW, State.THROWN:
			return false
	return not in_vanish_battle() and _dodge_buf_frames == 0 and not _buffered(InputFrame.Btn.HEAVY) \
		and not (_charging and _charge_btn == InputFrame.Btn.HEAVY)


## Other-team fighters as Targeting candidates.
func _target_candidates() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for f in director.fighters:
		if f.team == team:
			continue
		out.append({"slot": f.slot, "pos": f.global_position, "targetable": f.is_targetable(),
			"attacking_me": f.target == self and f.attack_phase() >= 0,
			"engaged": f.slot == _last_victim_slot and _since_hit_landed <= Tuning.targeting.engaged_frames})
	return out


func _fighter(p_slot: int) -> Fighter:
	if p_slot < 0 or director == null:
		return null
	return director.fighter_for_slot(p_slot)


func _set_yaw(y: float) -> void:
	_yaw = wrapf(y, -PI, PI)
	global_basis = DetMath.yaw_basis(_yaw)


func _fwd() -> Vector3:
	return Vector3(-DetMath.sin(_yaw), 0.0, -DetMath.cos(_yaw))


func _right() -> Vector3:
	return Vector3(DetMath.cos(_yaw), 0.0, -DetMath.sin(_yaw))


func _to_world2(v: Vector2) -> Vector3:
	return _right() * v.x + _fwd() * v.y


func _to_world3(v: Vector3) -> Vector3:
	return _right() * v.x + Vector3.UP * v.y + _fwd() * v.z


func _set_health(v: float) -> void:
	if v < 1.0 and health > 0.0 and _has_fresh_form():
		v = 1.0
	if v < health and director != null and director.in_scene() and not in_form_change():
		return  # (what is_invulnerable doesn't stop: a throw under way)
	health = clampf(v, 0.0, tuning.max_health)
	health_changed.emit(health, tuning.max_health)


func _add_ki(delta: float) -> void:
	var v := clampf(ki + delta, 0.0, ki_max())
	if v != ki:
		ki = v
		ki_changed.emit(ki, ki_max())


## Pay `cost` ki or emit &"not_enough_ki" and return false.
func _spend_ki(cost: float) -> bool:
	if ki + 0.0001 < cost:
		event.emit(&"not_enough_ki", {"slot": slot, "needed": cost, "have": ki})
		return false
	_add_ki(-cost)
	return true


func _set_combo(hits: int) -> void:
	if hits != combo_hits:
		combo_hits = hits
		combo_changed.emit(hits)


static func _bit(btn: int) -> int:
	var i := 0
	while i < BUFFER_SIZE and (1 << i) != btn:
		i += 1
	return i


func _buffered(btn: int) -> bool:
	return _buffer[_bit(btn)] > 0


func _consume(btn: int) -> bool:
	var i := _bit(btn)
	if _buffer[i] > 0:
		_buffer[i] = 0
		return true
	return false


## SPECIAL, or HEAVY pressed while holding CHARGE.
func _consume_special() -> bool:
	if _consume(InputFrame.Btn.SPECIAL):
		return true
	return _input.is_held(InputFrame.Btn.CHARGE) and _consume(InputFrame.Btn.HEAVY)


## TELEPORT, or GUARD (teleports only where the timing allows it).
func _teleport_buffered() -> bool:
	return _buffered(InputFrame.Btn.TELEPORT) or _buffered(InputFrame.Btn.GUARD)


func _consume_teleport() -> bool:
	var tp := _consume(InputFrame.Btn.TELEPORT)
	var guard := _consume(InputFrame.Btn.GUARD)
	return tp or guard


## Within close_combat_range of the target (ground plane): HEAVY strikes
## instead of firing a ki blast. Free roaming, any targetable enemy that
## close counts (a HEAVY in a brawl is a heavy; with nobody near, it is a
## ki blast straight ahead).
func _in_close_range() -> bool:
	if _free_roam and director != null:
		for f in director.fighters:
			if f.team != team and f.is_targetable() and _flat_dist(f) <= tuning.close_combat_range:
				return true
		return false
	if target == null:
		return true
	return _flat_dist(target) <= tuning.close_combat_range


## The aim target is within `m`'s own reach (MoveData.strike_range).
func _in_strike_range(m: MoveData) -> bool:
	return m.strike_range > 0.0 and aim_target() != null and _flat_dist(aim_target()) <= m.strike_range


## HEAVY would fire a ki blast right now rather than strike: out of close
## range (_in_close_range), with a ki blast in the moveset and the ki to pay
## for it (the rule _try_actions / _try_air_action follow). Read-only: the
## touch controls label their Heavy button by it.
func heavy_fires_blast() -> bool:
	return def != null and def.move(def.ki_blast) != null and ki + 0.0001 >= tuning.ki_blast_cost \
			and not _in_close_range()


func _flat_dist(f: Fighter) -> float:
	var d := f.global_position - global_position
	d.y = 0.0
	return d.length()


func _age_buffer() -> void:
	for i in BUFFER_SIZE:
		if _buffer[i] > 0:
			_buffer[i] -= 1
	if _dodge_buf_frames > 0:
		_dodge_buf_frames -= 1


func _clear_buffer() -> void:
	_buffer.fill(0)
	_dodge_buf_frames = 0
	_dodge_buf_dir = InputFrame.Dodge.NONE


# =============================================================================
# Rollback
# =============================================================================

func spawn_type() -> StringName:
	return EntityFactory.FIGHTER


func save_state() -> Dictionary:
	var s := super.save_state()
	s.merge({
		"health": health, "ki": ki, "combo_hits": combo_hits, "control": _control_enabled,
		"state": state, "state_frame": _state_frame,
		"state_len": _state_len, "yaw": _yaw, "vel": _vel, "driven": _driven, "floating": _floating,
		"move": _move.id if _move else &"", "move_serial": _move_serial,
		"move_connected": _move_connected, "move_hit": _move_hit, "spawned": _spawned,
		"damage_mult": _damage_mult, "air_attack_used": _air_attack_used,
		"dodge_dir": _dodge_dir, "counter_frames": _counter_frames,
		"invuln_frames": _invuln_frames, "land_frame": _land_frame,
		"since_hit_landed": _since_hit_landed, "teleports": _teleports_in_combo,
		"air_smashed": _air_smashed_in_combo,
		"tp_kind": _tp_kind, "air_hold": _air_hold_frames, "air_hold_y": _air_hold_y,
		"vanish": _vanish_battle.to_dict() if _vanish_battle else {},
		"buffer": _buffer.duplicate(), "dodge_buf_dir": _dodge_buf_dir,
		"dodge_buf_frames": _dodge_buf_frames, "input": _input.to_array(),
		"held": _held.duplicate(), "charging": _charging, "charge_due": _charge_due, "charge": _charge, "momentum": _momentum,
		"charge_btn": _charge_btn, "move_btn": _move_btn, "heavy_height": _heavy_height,
		"since_guard_press": _since_guard_press, "guard_press_armed": _guard_press_armed,
		"deflect_press_armed": _deflect_press_armed, "deflect_right": _deflect_right,
		"guard_press_gap": _guard_press_gap,
		"move_opens_string": _move_opens_string, "combo_reactions": _combo_reactions_taken.duplicate(),
		"combo_relaunches": _combo_relaunches, "combo_last_melee": _combo_last_melee, "armor_left": _armor_left,
		"combo_hits_taken": _combo_hits_taken,
		"dodge_kind": _dodge_kind, "dodge_chain": _dodge_chain, "duck_variant": _duck_variant, "dodge_queued_btn": _dodge_queued_btn,
		"since_dodge_press": _since_dodge_press, "dodge_press_armed": _dodge_press_armed,
		"dodge_perfect_armed": _dodge_perfect_armed, "perfect_dodged": _perfect_dodged,
		"guard_pose": _guard_pose, "guard_pose_want": _guard_pose_want,
		"guard_pose_frames": _guard_pose_frames, "guard_crashed": _guard_crashed,
		"throw_breakable": _throw_breakable, "throw_back": _throw_back,
		"bounce_pending": _bounce_pending, "tp_dir": _tp_dir,
		"team": team, "target": target.slot if target else -1,
		"last_attacker": _last_attacker_slot, "last_victim": _last_victim_slot,
		"grab_partner": _grab_partner_slot, "tp_anchor": _tp_anchor_slot,
		"target_locked": _target_locked, "retarget_timer": _retarget_timer,
		"target_press_pending": _target_press_pending, "target_press_dir": _target_press_dir,
		"target_press_aim": _target_press_aim, "soft_target": _soft_target_slot,
		"target_hold": _target_hold, "free_roam": _free_roam,
		"quick_turn_buf": _quick_turn_buf, "quick_turn_left": _quick_turn_left,
		"downs": _downs, "down_frames": _down_frames, "reviver": _reviver_slot, "revive_done": _revive_done,
		"revive_target": _revive_target_slot,
		"target_request": _target_request,
		"charge_lag": _charge_lag, "dash_cooldown": _dash_cooldown,
		"boss_phase": boss_phase, "phase_frames": _phase_frames,
		"slips": _slips, "slip_refill": _slip_refill, "blade_at": _blade_at,
		"gild_damage": _gild_damage,
		"heat": _heat, "heat_cool_delay": _heat_cool_delay,
		"heat_cool_tick": _heat_cool_tick, "furnace_low": _furnace_low,
		"hold_remaining": _hold_remaining, "hold_tick": _hold_tick,
		"hold_stage": _hold_stage, "hold_struggles": _hold_struggles,
		"throw_chain_count": _throw_chain_count,
		"plates": _plates.duplicate(), "shrug_frames": _shrug_frames,
		"beaten_hits": _beaten_hits, "beaten_frames": _beaten_frames, "speed_carry": _speed_carry,
		"leap_from": _leap_from, "leap_to": _leap_to,
		"frenzy": _frenzy, "frenzy_idle": _frenzy_idle, "frenzy_cool_tick": _frenzy_cool_tick,
		"recovery_extra": _recovery_extra,
		"shield": _shield, "shield_cracks": _shield_cracks, "shield_crack_wait": _shield_crack_wait,
		"ward_stored": _ward_stored,
		"frost": _frost, "frost_wait": _frost_wait, "frost_tick": _frost_tick, "frost_immune": _frost_immune,
		"burn_wait": _burn_wait,
		"veil_cooldown": _veil_cooldown, "blinking": _blinking, "blink_latched": _blink_latched,
		"blink_hold": _blink_hold, "illusion_queue": _illusion_queue.duplicate(true),
		"illusion_left": _illusion_left, "illusion_mirror": _illusion_mirror,
	})
	save_contacts(s)
	return s


func load_state(s: Dictionary) -> void:
	super.load_state(s)
	health = s["health"]
	ki = s["ki"]
	combo_hits = s["combo_hits"]
	_control_enabled = s["control"]
	state = s["state"]
	_state_frame = s["state_frame"]
	_state_len = s["state_len"]
	boss_phase = s["boss_phase"]
	_apply_form()  # before anything reads `def` (the move below)
	_set_yaw(s["yaw"])
	_vel = s["vel"]
	_driven = s["driven"]
	_floating = s["floating"]
	_move = def.move(s["move"]) if s["move"] != &"" else null
	_move_serial = s["move_serial"]
	_move_connected = s["move_connected"]
	_move_hit = s["move_hit"]
	_spawned = s["spawned"]
	_damage_mult = s["damage_mult"]
	_air_attack_used = s["air_attack_used"]
	_dodge_dir = s["dodge_dir"]
	_counter_frames = s["counter_frames"]
	_invuln_frames = s["invuln_frames"]
	_land_frame = s["land_frame"]
	_since_hit_landed = s["since_hit_landed"]
	_teleports_in_combo = s["teleports"]
	_air_smashed_in_combo = s["air_smashed"]
	_tp_kind = s["tp_kind"]
	_air_hold_frames = s["air_hold"]
	_air_hold_y = s["air_hold_y"]
	load_contacts(s)
	var vb: Dictionary = s["vanish"]
	_vanish_battle = null
	if not vb.is_empty():
		# Both fighters reference one battle: if the partner holds the same
		# battle (stale or already restored), refresh it in place and share.
		var partner := _fighter(vb["responder"] if vb["vanisher"] == slot else vb["vanisher"])
		if partner and partner._vanish_battle and partner._vanish_battle.serial == vb["serial"]:
			_vanish_battle = partner._vanish_battle
			_vanish_battle.apply_dict(vb)
		else:
			_vanish_battle = VanishBattle.from_dict(vb)
	_buffer = (s["buffer"] as PackedInt32Array).duplicate()
	_dodge_buf_dir = s["dodge_buf_dir"]
	_dodge_buf_frames = s["dodge_buf_frames"]
	_input = InputFrame.from_array(s["input"])
	_held = (s["held"] as PackedInt32Array).duplicate()
	_charging = s["charging"]
	_charge_due = s["charge_due"]
	_charge = s["charge"]
	_momentum = s["momentum"]
	_charge_btn = s["charge_btn"]
	_move_btn = s["move_btn"]
	_heavy_height = s["heavy_height"]
	_since_guard_press = s["since_guard_press"]
	_guard_press_armed = s["guard_press_armed"]
	_deflect_press_armed = s["deflect_press_armed"]
	_deflect_right = s["deflect_right"]
	_guard_press_gap = s["guard_press_gap"]
	_move_opens_string = s["move_opens_string"]
	_combo_reactions_taken = (s["combo_reactions"] as Array[StringName]).duplicate()
	_combo_relaunches = s["combo_relaunches"]
	_armor_left = s["armor_left"]
	_combo_last_melee = s["combo_last_melee"]
	_combo_hits_taken = s["combo_hits_taken"]
	_dodge_kind = s["dodge_kind"]
	_dodge_chain = s["dodge_chain"]
	_duck_variant = s["duck_variant"]
	_dodge_queued_btn = s["dodge_queued_btn"]
	_since_dodge_press = s["since_dodge_press"]
	_dodge_press_armed = s["dodge_press_armed"]
	_dodge_perfect_armed = s["dodge_perfect_armed"]
	_perfect_dodged = s["perfect_dodged"]
	_guard_pose = s["guard_pose"]
	_guard_pose_want = s["guard_pose_want"]
	_guard_pose_frames = s["guard_pose_frames"]
	_guard_crashed = s["guard_crashed"]
	_throw_breakable = s["throw_breakable"]
	_throw_back = s["throw_back"]
	_bounce_pending = s["bounce_pending"]
	_tp_dir = s["tp_dir"]
	team = s["team"]
	target = _fighter(s["target"])
	_last_attacker_slot = s["last_attacker"]
	_last_victim_slot = s["last_victim"]
	_grab_partner_slot = s["grab_partner"]
	_tp_anchor_slot = s["tp_anchor"]
	_target_locked = s["target_locked"]
	_retarget_timer = s["retarget_timer"]
	_target_press_pending = s["target_press_pending"]
	_target_request = s["target_request"]
	_target_press_dir = s["target_press_dir"]
	_target_press_aim = s["target_press_aim"]
	_soft_target_slot = s["soft_target"]
	_target_hold = s["target_hold"]
	_free_roam = s["free_roam"]
	_quick_turn_buf = s["quick_turn_buf"]
	_quick_turn_left = s["quick_turn_left"]
	_downs = s["downs"]
	_down_frames = s["down_frames"]
	_reviver_slot = s["reviver"]
	_revive_done = s["revive_done"]
	_revive_target_slot = s["revive_target"]
	_charge_lag = s["charge_lag"]
	_dash_cooldown = s["dash_cooldown"]
	_slips = s["slips"]
	_slip_refill = s["slip_refill"]
	_blade_at = s["blade_at"]
	_gild_damage = s["gild_damage"]
	_phase_frames = s["phase_frames"]
	_heat = s["heat"]
	_heat_cool_delay = s["heat_cool_delay"]
	_heat_cool_tick = s["heat_cool_tick"]
	_furnace_low = s["furnace_low"]
	_hold_remaining = s["hold_remaining"]
	_hold_tick = s["hold_tick"]
	_hold_stage = s["hold_stage"]
	_hold_struggles = s["hold_struggles"]
	_throw_chain_count = s["throw_chain_count"]
	_plates = (s["plates"] as PackedInt32Array).duplicate()
	_shrug_frames = s["shrug_frames"]
	_beaten_hits = s["beaten_hits"]
	_beaten_frames = s["beaten_frames"]
	_speed_carry = s["speed_carry"]
	_leap_from = s["leap_from"]
	_leap_to = s["leap_to"]
	_frenzy = s["frenzy"]
	_frenzy_idle = s["frenzy_idle"]
	_frenzy_cool_tick = s["frenzy_cool_tick"]
	_recovery_extra = s["recovery_extra"]
	_shield = s["shield"]
	_shield_cracks = s["shield_cracks"]
	_shield_crack_wait = s["shield_crack_wait"]
	_ward_stored = s["ward_stored"]
	_frost = s["frost"]
	_frost_wait = s["frost_wait"]
	_frost_tick = s["frost_tick"]
	_frost_immune = s["frost_immune"]
	_burn_wait = s["burn_wait"]
	_veil_cooldown = s["veil_cooldown"]
	_blinking = s["blinking"]
	_blink_latched = s["blink_latched"]
	_blink_hold = s["blink_hold"]
	_illusion_queue = (s["illusion_queue"] as Array).duplicate(true)
	_illusion_left = s["illusion_left"]
	_illusion_mirror = s["illusion_mirror"]
	health_changed.emit(health, tuning.max_health)
	ki_changed.emit(ki, ki_max())
	combo_changed.emit(combo_hits)
	state_changed.emit(STATE_NAMES[state])
