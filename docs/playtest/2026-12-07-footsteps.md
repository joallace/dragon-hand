# Footsteps, landings, body falls, get-up (2026-12-07)

Branch `worktree-footsteps` (on `worktree-walk-gait` @ 5b4aa32). Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/footsteps`,
then Play → Versus tab → you: Brawler, CPU 1: Titan → Stage: Stone Ring.
Then the same on Beach Bar (sand) and Eiffel Tower (wood), and once as
Sprite and as Bulk. No screenshots: these are sounds (rendered with
`tools/generate_sfx.gd`, never listened to by the agent).

New sounds (`data/sfx/*.sfs` → `assets/sfx/*.wav`, edit in sfxr):
`step_stone` 0.10 s, `step_sand` 0.13 s, `step_wood` 0.10 s, `land_stone`
0.22 s, `land_sand` 0.26 s, `land_wood` 0.21 s, `body_fall` 0.36 s,
`wakeup` 0.26 s. Mix and mapping: `core/tuning/sfx_tuning.gd` (Footsteps
group, volumes in `volume_db`).

## Try
- [ ] Walk forward, back and sideways on Stone Ring: one tap per boot
      touching down (the Brawler about 6 a second), in time with the feet
      you see, quiet under the fight (-14 dB vs hits at 0). A side skip
      gives two quick taps then a gap.
- [ ] Stop walking: one or two settle taps as the feet come together,
      then silence standing still.
- [ ] Beach Bar and Giza sound soft and sandy, Eiffel Tower hollow and
      woody, the other stages hard stone. (Giza's court is paved but reads
      as desert; Times Square is stone too: say if either should change.)
- [ ] Walk as Bulk and Titan (lower and louder: -3.5 / -2.5 semitones,
      +2 / +1.5 dB) and as Sprite (higher and softer: +3 st, -3 dB).
- [ ] Jump and land: a thud on landing that matches the stage's floor,
      after the existing jump whoosh.
- [ ] Knock the CPU down (sweep or a launcher): the existing knockdown
      sound at the hit, then a dull body thud when it hits the floor; a
      slam's bounce still plays only its own bounce sound, then a thud on
      the final landing. A KO: KO sound, then the body thud.
- [ ] Wait for the CPU to get up (or quick-rise / get-up attack): a short
      scuff as it rises.
- [ ] Still holds: hits, blocks, swings and the ki charge loop are as
      loud and readable as before; 4-player / co-op with many enemies
      walking doesn't turn into a wall of taps (footsteps are capped at
      16 a second across everyone, 3 at once; a 1v1 never hits the cap).

## Not verified by the agent
- How every new sound actually sounds and sits in the mix (rendered only).
- That footsteps line up with the feet on screen at full speed (the test
  counts footfalls per second, not sync to the picture).
- Web build: cost of the extra `Sfx.play` calls (capped at ~16 footsteps a
  second) and how they sound through Web Audio.
- Online / rollback: footsteps come from the drawn walk, landings from
  muted-in-resim sim events; not heard in a real online match.
- Gamepad feel.

## Notes
