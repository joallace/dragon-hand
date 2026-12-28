# Story: ringside and the general's entrance (2026-12-28)

Branch `worktree-story-ringside`.
Launch: `godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/story-ringside`
→ Play → Story → new run → the first stage on the Beach Bar.
Screenshots: `builds/playtest/story-ringside/` (in that worktree, not
committed); `tools/story_shot.tscn` makes more.

## Try
- [ ] Look around during wave 1: the later waves stand behind the rope, the
      general in front of the bar, arms crossed. Do they read as waiting
      their turn, or as enemies you should go and hit?
- [ ] A wave starts: each one leaps over the rope from where it stood
      (0.8 s, no flash). Quick enough? Can you tell who is coming?
- [ ] Fight with your back to the rope: no waiting body blocks the camera,
      and none pops in and out in a distracting way.
- [ ] Down the last minion: a short beat (0.75 s), then the entrance (3.3 s,
      no control). Too long the third time you see it?
- [ ] The camera coming back to you afterwards: do you know where the
      general is when control returns?
- [ ] The fixed bar at the bottom: clearly the boss's, readable without
      looking away, clear of the radar and touch buttons.
- [ ] The general alone, no minions: a better fight, or too easy? CPU
      stand-in, 8 runs: 7 clears (4 when it came at half down), stage 349 s
      (331 s). `general_entry_ratio` 0.5 in `StoryTuning` brings it back.
- [ ] Another stage: same entrance and bar, but no crowd yet (the general
      appears at the ring's edge).
- [ ] Two players: both views show the entrance; the bar sits across both.

## Not verified by the agent
- Anything in motion: only stills were looked at.
- Sound: the old entry sound still plays when a fighter leaps, a landing
  sound after it.
- Touch controls together with the bar; a real phone; a real online match.
- The Grip General's Lackey toss needs a minion, so it never happens now.

## Notes
