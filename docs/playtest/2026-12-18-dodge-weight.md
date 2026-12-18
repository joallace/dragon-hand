# Dodge weight: backflip, sways, duck (2026-12-18)

Branch `worktree-dodge-anim-weight`, commit "Dodge animations: weight and
timing for the backflip, sways and duck" (it carries this file too).
Launch: `godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/dodge-anim-weight`,
then Play → Versus → you: Brawler, CPU 1 (it stands around) → any stage.
Dodge with the right stick (flick back = backflip, sideways = sway, toward
the opponent = duck).
Captures: `builds/playtest/dodge-anim-weight/` in that worktree (not
committed): `before_*` is the old animation, the rest the new one; `*_grid`
= every 2nd frame, `*_trail` = onion skin.

Presentation only: the sim's frame data and travel didn't change (backflip
36 frames, invulnerable 0-20, travel 2.8 m over frames 0-26, chain from 30;
sway 26 / 12 / 1.6 m; duck 18, chain from 10). What changed is how the body
is drawn over them:
- backflip: crouches and holds its ground for frames 0-6 (hips 0.91 → 0.63
  m), pushes off at 7 with the arms thrown overhead, peaks at frame 17
  (hips +0.8 m), drops hard and touches down at 26, lands into a deep
  crouch (0.56 m at 30) with a short skid and a landing dip, upright by 36.
  The turn starts slow (5° on the first air frame), is fastest tucked
  (about 30°/frame at the top), and slows to a stop at touchdown. Before,
  the body slid back from frame 1 at one speed and turned like a wheel
  (13.8°/frame throughout).
- sways: a wide, low lunge within 2 frames (hips 0.91 → 0.71 m; before
  about 6 cm down), held through the travel, and an eased stop over frames
  9-15 instead of a dead stop at 12.
- duck: down in about 2 frames (before about 6), rising over frames 11-17.

## Try
- [ ] Backflip away from a jab: the 7-frame crouch on screen reads as a
      wind-up, not as a late or sluggish dodge (you are invulnerable from
      frame 0 as before). If it reads late, note it: the crouch is
      `Tuning.anim.backflip_takeoff_frame` (7).
- [ ] Backflip a few times in a row: an explosive jump, a hang at the top,
      a hard drop, a landing that takes the weight. Not floaty, not a wheel.
- [ ] Backflip into the ring's edge (back to the edge, about 1 m in): the
      body stops at the edge and lands where it stopped. No slide past the
      edge, no snap back.
- [ ] Backflip, then a jab or another dodge as soon as it allows (frame
      30): no pop of the body between them.
- [ ] Perfect-dodge counter out of the backflip's crouch (backflip just as
      a jab lands, then attack at once): the drawn body is still near where
      it started while the sim is up to 0.5 m back, and it should slide
      there over about 8 frames, not jump (`Tuning.anim.flight_carry_rate`
      16/s). Same for a hit just after the invulnerability (frame 21+).
- [ ] Sway left and right past a jab: a quick, low lunge off the line with
      a soft stop. Known: the feet slide with the body, they don't step.
- [ ] Duck under a high attack: down at once, up again a little slower.
      Duck → heavy (the duck kick) still comes out of the crouch normally.
- [ ] Every body: Bulk and Titan (heavy) and Sprite (light) backflip
      without going through the floor and land on their feet.
- [ ] Still holds: a jump's landing still dips; the air tech and the
      get-up roll flip back as before (not reworked).

## Not verified by the agent
- How it feels at speed, in a real fight: captures and numbers only.
- Readability of hits right after the invulnerability: the hurtbox is the
  sim's, and the drawn body trails it by up to 0.25 m on backflip frames
  21-26 (0 once the skid ends at 28).
- Motion smoothing on (the default): the tests and captures ran with it
  off; the flight follows the smoothed frame by code, not by a capture.
- Camera: it follows the sim, which already moves back during the crouch
  (up to about 0.65 m by frame 6) while the body holds still.
- Effects placed at the fighter (the perfect-dodge burst, the ki aura)
  sit at the sim's position, up to about 0.3 m off the crouching body on
  a perfect dodge (frames 0-3).
- Online: after a rollback the flight re-anchors on the corrected
  position (checked by reading the code, not over a real connection).
- Web renderer, gamepad feel.

## Notes
