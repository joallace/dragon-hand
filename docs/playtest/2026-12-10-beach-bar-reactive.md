# Beach Bar music reacts to the fight (2026-12-10)

Branch `worktree-beach-bar-reactive` (on 927de84, the reactive-music
merge). Listen on the page first, then in a match:

- Page: open `builds/music_preview/index.html` in that worktree (after
  `tools/music/pipeline.sh beach_bar reactive-1` if it is gone):
  beach_bar / reactive-1, "Match story": the song through a scripted
  first-to-2 match, a button per moment that plays from 2 s before it.
- Game: `godot --path
  /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/beach-bar-reactive`,
  then Play → Versus tab → you: Brawler, CPU: Brawler at Punching Bag
  (it barely fights back, so you can fill the ki gauge) → Stage: Beach
  Bar. Ultimate: hold Charge until the gauge is full (5 bars), then Back +
  Charge + Heavy. A CPU at Hard or above gets you into danger faster.
- Captures: `builds/playtest/beach-bar-reactive/` (`story.wav`, the level
  per quarter second after each moment in `story_levels.txt`, when each
  instrument stops and comes back in `story_instruments.txt`).

## Try
- [ ] Ultimate: within half a second the whole bateria stops under one
      long whistle blast (about 1 s); a moment of quiet; half a bar of
      snare roll; then the climax (tamborzão + trumpets) comes in on a bar
      line, 2-3.5 s after the ultimate started, near the end of its
      cinematic. In the render the level falls from -17 to -35 dB under
      the whistle. It should sound like the music saw the ultimate.
- [ ] Danger: bring either fighter under 30% health. On the next bar line
      (up to 2 s later) bass, cavaquinho, brass, trumpets and cuíca drop
      out: only the bateria in the tamborzão groove for 4 bars (7.4 s);
      the whistle calls in the 4th, then the band comes back in the climax
      and stays there until the KO. The loudness hardly changes (the
      bateria carries it): listen for the bass going away.
- [ ] Round KO: within half a second the beat stops; one deep surdo hit
      and an A7 brass stab ring out (about 1.5 s); from the next bar line a
      slow surdo heartbeat through the outro and the next round's intro; on
      FIGHT! the whistle calls and the band comes back on the next bar,
      from the top of the song.
- [ ] Final KO: the beat stops and the band lands on a D minor chord (crash
      and a deep surdo under it), held a bar and fading over about 4 s:
      the first time the song resolves (every phrase before ends on A7).
      Then silence until the results music: no stab, no heartbeat.
- [ ] Timing: every reaction lands on the beat (an eighth-note grid),
      0.25-0.5 s after its moment. If one feels late or early, say which.
- [ ] Rarity: in a normal round you should notice FIGHT!, danger once, the
      KO, and an ultimate only when someone saved 5 bars. Supers, vanishes,
      dodges and hits change nothing, on purpose (3-5 supers and ~13
      vanishes a round would make the music jumpy).
- [ ] Co-op on Beach Bar (Play → Co-op tab → Stage: Beach Bar): a player
      going down is danger (band out for 4 bars); each wave after a
      breather is a FIGHT! (heartbeat in the breather, whistle, band back
      in on the bar); the end of the run is the final KO's D minor ending.
- [ ] Still holds: between the moments Beach Bar plays exactly what it
      played before (same notes: Brazil, fight first, per the 2026-11-30
      feedback); the other stages' tracks don't react and sound as before.
      Stone Ring's track (the generic `match` one) lost its heat meter: it
      plays at full drive (open bass filter, 16th hats, bright arp)
      throughout a round and thins out only between rounds. (In that
      worktree; since `worktree-stage-music-reactive`, every stage's track,
      Stone Ring's included, reacts like Beach Bar: docs/music/briefs.md.)

## Not verified by the agent
- How any of it sounds: judged from note timings and the level envelope of
  the story render, never listened to. Whether the A7 stab reads as
  "unresolved" and the D minor ending as "resolved".
- A real match: the take-back timing was measured by `tools/music_check`
  (0.20 s from a cue to silence on desktop, 0.25 s in headless
  Chromium), not under a match's frame load, and the web build was never
  played in a match.
- Online: the ultimate reacts from the immediate stream, so a mispredicted
  ultimate (rare) would stop the music for nothing; KOs wait for
  confirmation. Windows has no music library.

## Notes
