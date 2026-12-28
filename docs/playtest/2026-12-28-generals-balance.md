# Story generals: style and balance (2026-12-28)

Branch `worktree-generals-balance`.
Worktree: `/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/generals-balance`.
Numbers: `docs/story_generals_kits.md` "Damage and balance".

Launch, fastest first:
- Moves on their own body:
  `godot --path <worktree> res://tools/anim_viewer.tscn -- char=dragon_zoner anim=move:flame_burst`
  (also `char=dragon_grappler anim=move:clinch`).
- In a match: `godot --path <worktree>` → Play → Versus → you: Flame or Grip
  General (generals unlocked), CPU 5 → any stage.

Pose strips, before / after: `builds/pose_before/`, `builds/pose_after/`
(`zoner.jpg`, `grap.jpg`; in that worktree, not committed).

## Try
- [ ] Flame General: Flame burst, Ground breath, Lobbed fireball. Weight
      back on the wind-up, driven forward on the hit, a follow-through: does
      it belong with the Fortress and Claw generals now?
- [ ] Grip General: Clinch, Leg pick, Spear, Giant swing. Do the arms close
      on the catch, or close too early to look like a grab?
- [ ] Mountain carry: two stomps now come before the charge. Readable as the
      tell?
- [ ] Dragon's furnace: one big hit (it did almost nothing before). Fair,
      with the head-high / head-low tell?
- [ ] Stand in Ground breath's fire: it burns like one patch, however many
      overlap. Still worth stepping out of?
- [ ] Shadow General: fewer veils, shorter-lived shadows, less health. Still
      tricky, or too easy to pin down?
- [ ] Claw General: hits harder, more health. Still the light one?
- [ ] Fortress General: Avalanche and Fault line now hurt. Can you jump them
      often enough?
- [ ] CPU Flame General at level 3 (Normal): slower to react than the others.
      Still a fight, or a pushover?
- [ ] CPU Shadow and Shield Generals at level 3: sharper than before. Too hard
      for a first story general?
- [ ] CPU Grip General at level 7: full strings now, not two hits and a grab.
      Still a wrestler?

## Not verified by the agent
- Anything in motion: only still strips were looked at.
- The holds with a victim in them (clinch, swing, carry).
- The web renderer, gamepad feel, balance against people.
- How hard each general now feels per level: their CPUs have their own skill
  curves (`level_skills`), fitted against each other, not against a person.

## Notes
