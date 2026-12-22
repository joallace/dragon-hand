# Short charges: quick held X that links with Y (2026-12-22)

Branch `worktree-short-charge-strikes`. Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/short-charge-strikes`,
then Play → Versus.

What changed for a player:
- Hold X for a moment (~0.2 s) and let go: a quick smash that lightly stuns
  (30 frames) and keeps the victim in reach. It used to push them away and
  lead into nothing.
- On hit it cancels into X or Y (forward / back + Y too). Y finishers link
  back into it, so Y and short charges alternate.
- X held right as a Y lands goes straight to the smash; a bit later, a jab
  comes out first.
- Every guard pose blocks it for no ki, and the attacker is stuck 32 frames
  longer than the defender.
- Repeating the same short charge in one combo pushes the victim out.
  Neutral, forward, back and side count as different ones.
- From 30% charge smashes are as before, except that they start 6 frames
  earlier.
- Held Y released under 30%: no longer crashes a guard in the wrong pose (it
  costs ki; the upper hook and sweep still beat the opposite pose). Mid-string
  finishers released that early no longer push far away.

## Try
- [ ] Short X, Y, short X + side, Y: comes out as one combo, easily enough.
- [ ] Tapped X strings never turn into a smash by accident.
- [ ] The light stun reads as "I can continue".
- [ ] Get blocked: you feel punished, but not helpless.
- [ ] As the defender: guarding after a jab is a real answer.
- [ ] Full charge still feels heavy with the shorter wind-up.
- [ ] Titan and Bulk: the links are there, not frame perfect.
- [ ] Is it too strong? (four different short charges could fit in one combo)

## Not verified by the agent
- Any of the feel, and how the faster wind-up looks.
- The CPU doesn't use short charges.

## Tuning
- `tools/generate_moves.gd`, `smash`: `stagger_frames` (30), `recovery` (44),
  `startup` / `charge_frame` (12 / 5), `short_knockback`, `short_cancel_into`.
- `FighterTuning.charge_hold_frames` (12): how long a tap may last.

## Notes
