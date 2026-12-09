# Landing squash and ki aura pulse (2026-12-09)

Branch `worktree-landing-squash-aura-pulse` (on bdfdc9b). Launch: `godot
--path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/landing-squash-aura-pulse`,
then Play → Versus tab → you: Brawler, CPU 1: any → any stage. Jump in
place a few times, jump-kick, then hold CHARGE from empty ki and watch the
aura. Swap to Titan and Sprite between rounds (heavier and lighter
bodies). The lobby lineup also charges in its preview.
Screenshots: `builds/playtest/landing-aura/` (in that worktree, not
committed): `aura_in.png` / `aura_out.png` (charging, top of the in-breath
vs bottom of the out-breath), `land_0_standing.png`, `land_1_dip.png`,
`land_2_recovered.png` (side view; the stills show the dip poorly, the
test measured it: about 7 cm at the bottom).

## Try
- [ ] Jump straight up and land: the body dips and springs back up, knees
      bending, torso folding forward a little, arms swinging down, head
      staying up. About 7 cm at the bottom from a full jump
      (`land_dip_speed` 9). Say if it is too subtle from the match camera
      (most likely) or too bouncy.
- [ ] Short hops / landing an air attack: a smaller dip (scaled by the fall
      speed over `land_full_speed` 7 m/s, never under 35%).
- [ ] Knocked down from the air: no squash on the body landing (the floor
      bounce is unchanged).
- [ ] Hold CHARGE: the chest heaves at about 1.4 breaths per second
      (`charge_breath_hz`), 2.5 times deeper than idle, and the aura swells
      8% bigger and 18% brighter on each in-breath, shrinking on the
      out-breath (`aura_pulse_size` / `aura_pulse_power`). Say if the pulse
      fights the flare-up when the charge starts.
- [ ] Let go of CHARGE: the breath slows back to the idle rate with no hitch
      (the rate eases, `charge_breath_blend` 4/s) while the aura dies down.
- [ ] Still holds: idle breathing looks as before (same rate and depth),
      the results screen poses and lobby lineup still breathe while
      holding their last pose.

## Not verified by the agent
- Motion feel: how the dip and the aura pulse read at speed from the match
  camera; stills only.
- The web build (Compatibility renderer) look of the pulsing aura.
- Online: a rollback over a landing is handled (no double kick in a resim)
  but not seen over a network.

## Notes
