# core/ — mode-agnostic foundation

- `input/`: `InputFrame` (the only thing gameplay reads; fighter-space move,
  `Btn` bitmask, dodge flick), `InputSource` subclasses (`LocalDeviceInput`
  per device id, `CpuInput` wrapping a `CpuBrain`, `NetworkInput` reading
  an `InputHistory`),
  `Bindings` autoload (rebindable controls, `user://controls.cfg`). Sources
  round-trip through `save_state`/`load_state` with the director.
  Touch screen (web phones/tablets, `docs/touch_controls.md`):
  `Bindings.Kind.TOUCH` (no binding map; `touch_portrait` Deck/Overlay
  pref) plays through `TouchInput`, which samples the shared `TouchPad`
  that the match's `TouchControls` overlay writes (device state like
  `Input`, never sim state; taps between ticks latch).
  Web pads: browsers number an unknown pad's buttons their own way (Chrome /
  Firefox on Windows and macOS by HID usage: the 8BitDo that read X as Y and
  RT as Start), so `WebPadsJs` wraps `navigator.getGamepads` and hands the
  engine every pad in the W3C standard layout (the player's setup, else the
  browser's standard + the Firefox Linux fix, else a known layout, else the
  standard-order guess, flagged "needs setup"); `WebGamepads` gives every
  guid the engine's standard mapping and queries the wrapper (`pads`,
  `raw`, `mute`, `set_layouts`). `PadCalibration` turns "press each
  control" raw snapshots into a layout; saved per pad model and browser in
  `Bindings.pad_layouts` (`[pads]` of controls.cfg). Never read by the sim.
- `match/`: `MatchConfig` + `PlayerSlotConfig` (built by menus;
  `to_dict`/`from_dict` plain data for wire/replays, `from_dict` validates;
  `owner_peer`/`display_name`, `localize_for_peer`),
  `MatchDirector` (fixed 60 Hz tick loop, rounds, timer incl. infinite,
  world freeze, save/load state). Sim commands (`add_command`: CPU_TAKEOVER,
  RECLAIM, FORFEIT, JOIN stub, RESYNC_INPUTS on unpause) live in a log
  outside save_state and apply at the start of their tick's `step()`, so a
  rollback re-applies them; `slot_controller` (PLAYER/CPU per config slot)
  is state. `source_factory` overrides player sources; `inputs_polled` /
  `tick_completed` feed the replay recorder.
- `sim/StateHash`: hash of `var_to_bytes(save_state())` (bitwise floats;
  save_state must build Dictionaries in a fixed order).
- `net/`: `ContentHash` (tuning + moves + characters), `Replay` (.ghr file:
  config, human frames, commands, hashes; `save_auto` keeps
  `user://replays/last_<n>.ghr`, `save_copy`), `ReplayRecorder` (added by
  the match scene; no auto-keep headless), `ReplayPlayer` (playback with
  `ReplayInput`, verifies hashes). Online plan: `docs/SPEC_online.md`.
- `sim/SimEntity`: base for everything ticked by the director (stable
  `sim_id`, `spawn_desc()`). `sim/EntityFactory` rebuilds entities from
  those descriptors: `MatchDirector.load_state` frees/recreates projectiles
  and fighters (`spawn_fighter`/`remove_fighter`) to match the snapshot.
  A new spawnable type needs a factory case, `spawn_type()`, `spawn_init`
  and, if it links to other entities, `resolve_links()`.
- Teams: every fighter has a `team` (default = slot, so 1v1 is two teams of
  one) and a `target` (there is no `opponent`); `wins` is indexed by team.
  Hitstop is per entity (`request_hitstop(participants, frames)`); only
  ultimate / counter guard / push-stop use `request_world_freeze`.
  Co-op (Mode.COOP, `MatchConfig.coop`): `CoopRun` (enemy queue, field
  cap, clear/wipe, waves + breather + endless curve; director signals
  `wave_started`/`wave_cleared`) inside the director, `EncounterDirector`
  attack tokens + grab lock (CpuBrain asks before attacking; the CPU ally
  revives downed teammates), DOWNED/OUT/REVIVE and ENTERING fighter
  states. Plan and milestones: `docs/SPEC_coop_and_teams.md`.
- `net/` (`docs/SPEC_online.md`): `Transport` (packets on 3 channels: unreliable,
  reliable, bulk; host = peer 1) with `EnetTransport` (raw ENetConnection,
  `parse_address`) and `LoopbackTransport` on a `LoopbackNetwork`
  (deterministic in-process latency/jitter/loss, silence, link drops; tests).
  `Protocol`: static encode/decode, fixed layouts for hot messages,
  var_to_bytes (+zstd for bulk) for the rest, every decode validated.
  `Session`: handshake/rejects, peer table, host-relayed input routing with
  per-(origin, dest) acks and redundancy, PING/RTT, timeouts, host-only
  enforcement; it feeds the `InputHistory` (confirmed + used frames,
  prediction, misprediction ticks) that `NetworkInput` reads. `TimeSync`:
  frame advantage, wait frames, auto input delay. `RollbackDriver` (Node)
  joins them to a director: history-backed sources for every human slot,
  snapshot ring, rollback + resim (`director.resimulating`, hub
  `rollback_to`/`confirm_through`), stall/TimeSync, confirmed checkpoint
  hashes, host RESYNC + desync dumps, `issue_command`, disconnect ->
  FORFEIT / CPU_TAKEOVER. Tested end to end in `tests/net_loopback_test`
  (online co-op through rooms: `tests/net_coop_test`).
  `Net` autoload (`core/net/net.gd`): `host()`/`join()`/`leave()`, pumps
  the session outside matches (the match scene's driver pumps it during
  one), `OnlineSettings` (`user://online.cfg`: name, delay, port, recent
  hosts, overlay), `UpnpHelper` (threaded mapping), `pending_message` for
  the main menu. `OnlineRoom`: host-authoritative lobby (`LobbyModel`),
  phases lobby/match/results, `request()` ops (LOBBY_REQ from guests),
  countdown -> MATCH_START -> `Game.start_match` on every peer.
  Team versus (`LobbyModel.team_mode`): TEAM row, seat rows (CPU seats),
  Lock teams rule (rules and seats are the host-only `rule` / `seat`
  requests); several local players per machine online (couch + online,
  `Bindings.profile_for` / `MatchConfig.binding_profile`); a peer's
  drop-out = CPU takeover, forfeit only when the humans left share one team
  (`RollbackDriver.drop_out_commands`).
- Fighter colours: `Tuning.colors` palette, picked on the lobby's COLOR row
  (unique, unpicked slots take a free one; `PlayerSlotConfig.color_index`).
  `MatchConfig.color_of` is the one source for body, HUD and results; co-op
  enemies share `enemy_color`, outside the palette. Never in save_state.
- `story/` (docs/SPEC_story.md): `StoryRun` (one run as plain data between
  matches: seed, generals drawn, stage, per-player carried health / gold,
  result; `stage_config()` builds the stage's co-op Waves `MatchConfig` +
  `MatchConfig.story` = `StoryStageConfig` (stage, general, start health
  permille); `result_from(director)` reads the outcome at MATCH_OVER,
  `apply_result` folds it in) and `StorySave` (`user://story/suspend.dat`,
  content-hashed; a run saved mid-stage loads lost; a party's run, 2-4
  players, in `suspend_party.dat`). A party (§12.1) is gathered by
  `LobbyModel`'s Story tab (`MatchConfig.Mode.STORY`: a tab, never a match's
  mode), `Game.story_devices` says who plays whom (`{"cpu": true}` = away),
  `party_*_percent` grow the stage. `Game.story_run`, `start_story_stage`,
  `fold_story_result` (from `finish_match`). The general is `WaveConfig.boss`: `CoopRun` holds it until
  `Tuning.story.general_entry_ratio` of its wave is down, full health
  (`is_boss_slot`); alone, it makes an entrance (`in_entrance()`: team 0
  has no control). Ringside stages (`MatchConfig.story.ringside`): the
  roster and a seat bearing per enemy are derived in `CoopRun._init`, not
  state; `presentation/story_spectators.gd` draws who still waits (the next
  wave, `front_wave()`, standing; later ones on the stage's chairs). Numbers in `Tuning.story`. `StoryStage`
  (`director.story`, story stages only, saved with the director under
  `"story"`, a key absent elsewhere so other snapshots keep their shape):
  gold budget split over the minions + the general's bonus, released as
  health crosses integer steps (polled each tick: who hit doesn't matter),
  minion health orbs picked from the stage seed, per-slot purses, the
  stage clear window (`CoopRun._finish` -> `hold_clear`); drops are
  `gameplay/story/Pickup` entities (`EntityFactory.PICKUP`). Shop (§7):
  `StoryItem`s in `data/story/items` (`StoryItems`, in `ContentHash`;
  prices + passive numbers there, step sizes in `Tuning.story`),
  `StoryRun.can_buy` / `buy` / `shop_moves` / `ally_offer` (run ops, the
  future host check), `StoryBuild` (the build dict: steps, passives,
  loadout role -> "<character>/<move>"), `StoryUnlocks`
  (`user://story/unlocks.cfg`, moves bought once). Builds ride in
  `StoryStageConfig.builds` and reach the fighter as `story_build`
  through `_apply_mode_flags` (also on a rollback rebuild); a hired ally
  is a CPU config player on team 0 whose coins fill its hirer's purse
  (`purse_slot`). Generals (§10): six CPU-only dragon characters
  (`CharacterRegistry.GENERAL_IDS`, never in `ids()` / the lobby;
  `MatchConfig.dict_character(.., true)` in boss fields), `Fighter.boss`
  (mode flag: own colour, unscaled health, `EncounterDirector._grant_boss`
  token rule), `Tuning.cpu.boss_profiles` per general, two big orbs each
  in `StoryStage` (carrier slot 4 = the mid-fight orb), beaten ones in
  `StoryUnlocks.generals()`. The final boss (§10.3, `BOSS_IDS`) is one
  fighter whose def follows `boss_phase` (`CharacterDef.phase_defs`): read
  `fighter.def` when needed, don't cache it; `base_def()` is the first form;
  his changes are scenes (`MatchDirector.in_scene()`: the others held and
  unhurt, clocks waiting; drawn by `BossChange`). Beating one owes each player a pick of its
  powers (§7.5: `boon` in the player dict, `boon_offers` / `take_boon`,
  `StoryBuild.taught_moves`); the shop never sells them. World map
  (§8): `StoryMap` / `StoryMapNode` (`data/story/maps`, in `ContentHash`
  less `place_name` / `lat_lon`; `validate()` shape rules, `stage_index`
  of a fight), the run's `node` + walked `path` (`move_to` / `can_move`,
  `node_general`: a general per fight node from the seed, so forks offer
  two unmet ones; `give`; the shop opens on shop nodes only; arenas come
  from the map). Tests and tools set a run's position with
  `goto_stage(i)` (at the shop before stage i), not `stage = i`: a stage
  without a matching path fails the suspend round trip.
- `tuning/`: one Resource class per category, loaded by the `Tuning` autoload
  from `data/tuning/<key>.tres`.
- `game.gd`: `Game` autoload, scene flow. Offline Restart / Rematch /
  Retry restart in place (`restart_match` -> `MatchScene.restart` ->
  `MatchDirector.restart`, back to setup's pre-round snapshot): the
  results screen shows with the match parked out of the tree
  (`parked_match`), freed by any other exit; online and mid-curtain it is
  a full load (`docs/web_performance.md`).
- `settings/`: `Settings` autoload (presentation only, never read by the
  sim): `VideoSettings` (`user://video.cfg`: window mode/size, render
  scale + upscaler, vsync, FPS cap, motion smoothing, shadows, UI scale,
  pixel look = `stretch_shrink` + nearest filter on the view containers;
  defaults/options in `data/tuning/video.tres`) and `AudioSettings`
  (`user://audio.cfg`: volume per bus; buses in `default_bus_layout.tres`).
  `apply_video()` -> window/renderer + `video_applied`; `ViewLayout` pulls
  `configure_viewport()`. Window bits are skipped headless (`apply_display`).
  An upright window turns the canvas base (`canvas_base_for`: 648x1152, so
  the menus keep their size and lay out upright). Web fullscreen
  (`set_fullscreen` / `is_fullscreen` / `fullscreen_changed`, saved as
  `web_fullscreen`; browsers grant it only to a tap / click / key, and it
  is asked again on a session's first one; headless a flag in memory).
- `platform/PlatformCaps`: what the platform can do (window control, quit,
  UPnP, FSR, `net_backend()`, `fullscreen_toggle()` = web with the
  Fullscreen API, `WebPage.fullscreen_supported`); web = browser owns the window, online
  by room code (WebRTC, `docs/web_online.md`; `Net.online_available()` gates
  every online menu entry). Read by
  Settings, menus and Net, never the sim.
