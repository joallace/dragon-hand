# Story mode: the shop (2026-12-18)

Branch `worktree-story-shop` (on top of local `main` @ c612be3, which holds
steps 2-3; hash in the commit that adds this file). Launch:
`godot --path /home/joallace/git/god-hand-tenkaichi/.claude/worktrees/story-shop`,
then main menu → Story → pick a fighter → Start Run (Abandon Run first if an
older run resumes: older suspend files are dropped with a notice, the save
format changed) → Fight: Stage 1 → clear it → back on the ladder: **Shop**.
No screenshots: `tools/menu_shot` (now with a `story_shop` shot) hung at the
capture on this Wayland session, under X11 too, as noted in
`tools/CLAUDE.md`. The numbers below are from the headless tests
(`tests/story_shop_test`, `story_build_test`, `story_loadout_test`).

What changed: between stages the ladder has a Shop. Stage 1 pays about
150 G. On sale (prices are first picks, each repeat costs 25% more): Health
Drink 40 G (+35% health now), Max Health 80 G (+10% max, up to 5), Ki Bar
100 G (+1 bar, up to 7 bars), Armour 90 G (-8% damage, up to 3), five
powers (Second Wind 120, Gold Sense 60, Ki Thief 90, Perfect Payout 70, Iron
Skin 110), three moves of other fighters for 120 G each (plus every move you
ever bought), Hire an Ally 150 G, Continue 250 G (once per run).

## Try
- [ ] Open the Shop after stage 1: every row shows its price, and moving
      over a row explains it on the line below; rows you can't buy look dim
      and say why when pressed (not enough gold, health full, sold out).
      Done (or back) returns to the ladder with the new gold.
- [ ] Buy a move (e.g. "Super 2: Titan · Beam"), fight stage 2: that role
      now does the other fighter's move, with its own animation on your
      body. Check a rush super (Super 1) runs its whole follow-up chain.
- [ ] Buy Max Health and Ki Bar: the stage starts with a longer health bar
      reading and one more ki bar on the HUD.
- [ ] Second Wind: let a minion take you to 0. You stay up at 1 HP and get
      a second of invulnerability, once per stage.
- [ ] Iron Skin: a minion's knockdown hit only makes you flinch (the
      general still knocks you down). Gold Sense: coins slide to you from
      about 5 m instead of 2.5 m.
- [ ] Hire an Ally: a CPU fighter fights beside you next stage, its coins
      go to your gold, and it comes back with its health next stage unless
      it went down.
- [ ] Buy Continue, then lose a stage: the ladder says "Continue used", the
      button reads Retry, and you start that stage again with the health and
      gold you had going in. Lose again: the run is over.
- [ ] Still holds: a run quit to the Main Menu resumes with its build; the
      gold counter in the stage still counts up from coins.

## Not verified by the agent
- How the shop screen looks at all (no capture), upright included; the
  list scrolls past 820x420.
- Whether a borrowed move looks right on a body of another size (the test
  only checks that it starts and hits a dummy in front).
- Balance: every price and step is a placeholder until the `coop_sim`
  balance pass (spec §7); Ki Thief (+8 ki a hit) may be too strong.
- Only player 1 can shop (runs are single player on the story screen for
  now); the move preview on your fighter (spec §13) isn't built yet.
- Pad and mouse feel of the shop list, sounds.

## Notes
