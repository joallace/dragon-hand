# tools/reference/

Scripts that read or play the two reference games (what we learned from them:
"Design references" in the root CLAUDE.md).

- `gh_disasm.py`: disassembles a God Hand function by name from the retail
  ELF. God Hand numbers also come from the God Hand: Rearmed recompilation.
- `bt3_data.py`: reads BT3 per-move tables from your own disc data.
- `bt3_script.py`: plays a scripted two-pad fight in the BT3 port headless and
  prints health per frame; `--probe` adds ki, action id, stun and smash charge
  through gdb. Test a BT3 rule here before copying it: code reading alone was
  wrong once.
- `ghr_script.py`: does the same for God Hand through Rearmed's headless test
  mode, from an F5 save state.
