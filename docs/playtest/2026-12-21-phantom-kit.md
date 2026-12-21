# Phantom kit: veil, illusions, tail lashes, blinks, Hall of mirrors (2026-12-21)

Branch `worktree-phantom-kit` (the commit that adds this file).
Worktree: `/home/joallace/git/god-hand-tenkaichi/.claude/worktrees/phantom-kit`.
Kit: `docs/story_generals_kits.md` §4.5 and its "As built" notes.

Launch, fastest first:
- In a match: `godot --path <worktree>` → Play → Versus → you: Brawler,
  CPU 7: Phantom General (generals show in the lobby once beaten in a story
  run, or with `Tuning.story.generals_always_playable`) → any stage. Play
  the Phantom yourself too.
- As a boss, with the Unmasked turn at half health: Story → Start Run →
  Fight; the Phantom is one of the drawn generals.
- Moves on its own body: `godot --path <worktree> res://tools/anim_viewer.tscn -- char=dragon_phantom anim=move:whip_tail`
  (also tail_snare; teleports only show in a match).

Captures: `builds/playtest/phantom-kit/` (in the worktree, not committed),
`sheet.png` first.

## Try
- [ ] Veil: jab it while it stands there with a bar of ki. It should vanish
      as the hit lands and come back beside or behind you. 1 bar each, once
      per 2.5 s. Does it feel fair, or like your hit was eaten? Then try
      cheap pokes until its ki is gone: is running it dry satisfying?
- [ ] Shadow first: before every reappearance a dark spot shows on the
      floor. Do you have time to read it (12 frames; 20 when Unmasked)?
- [ ] Hall of mirrors (super 1): four round you, then all lunge (34 frames
      after they form). Only one has a shadow. Can you find it with one or
      two of them off screen?
- [ ] Unmasked (below half health as a story boss): half the mask goes and
      each teleport leaves two copies for up to 5 s. Is the lock jumping to
      a copy fun or annoying? Popping one gives it a quarter bar.
- [ ] Vanishing act (ultimate): gone 2 s, its shadow shows for the last 34
      frames, then a huge slash. Enough time to dodge away?
- [ ] Whip tail (duck it) and Tail snare (jump it) from about 3.5 m: can you
      tell the two apart from the wind-up?
- [ ] Cloak drag (its throw): Guard right after the grab slips it; otherwise
      you both vanish and you drop from above, 4 m away. Does the camera
      follow without a lurch?
- [ ] Buy Whip tail for a tailless fighter in the shop: it should be a
      spinning back kick. Still holds: the other generals, and everyone's
      normal vanish and teleport, play unchanged.

## Not verified by the agent
- Every sound (veil, blink, pop and fade reuse existing sounds).
- Motion at speed: the lashes, the blinks, the camera on Hall of mirrors
  and Cloak drag, the mask glint as a tell.
- The shadow's readability on dark or busy stages (only the beach was
  captured).
- Web renderer, gamepad feel, online, co-op with several humans.
- Balance: small samples only (3 CPU fights per line). At CPU 3 and 6 it won
  12 of 12 against the Brawler and Titan with boss health, in 88-153 s; the
  Clawer won 7 of 12, in 94-134 s. It may be too strong.

## Notes
