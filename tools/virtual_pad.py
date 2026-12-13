#!/usr/bin/env python3
"""A virtual 8BitDo Ultimate 2 Wireless (Bluetooth, 2dc8:6012) through uinput,
shaped like the kernel's hid-generic device for it: 15 buttons BTN_SOUTH..
BTN_THUMBR in HID usage order (BTN_C and BTN_Z unused), sticks X/Y + Z/RZ,
triggers BRAKE (LT) / GAS (RT) next to their digital buttons, hat HAT0X/Y.
Chromium on Linux reads it raw in that order, as Chrome on Windows reads the
real pad: the reported "X reads as Y, RT as Start" case.

Plays a script into the web build's pad probe (tools/pad_probe.gd):
  tools/web_tools.sh tool=pads seconds=75 &            (CHROME=chromium|firefox)
  python3 tools/virtual_pad.py builds/web-tools/chrome.log setup
Scenarios:
  setup   press the bottom face button twice (an unrecognized pad opens the
          controller setup), answer its 20 steps, hold Start to save, then
          the test presses
  plain   the test presses only (X, Y, RT, Start, D-pad up, right stick up)
Waits for "PAD_PROBE start" in the browser log first; prints VPAD lines.
Needs python-evdev and write access to /dev/uinput. Headless tests see real
pads (this one included): never run it while they run.
"""
import sys
import time

from evdev import AbsInfo, UInput, ecodes as e

KEYS = [e.BTN_SOUTH, e.BTN_EAST, e.BTN_C, e.BTN_NORTH, e.BTN_WEST, e.BTN_Z, e.BTN_TL, e.BTN_TR,
        e.BTN_TL2, e.BTN_TR2, e.BTN_SELECT, e.BTN_START, e.BTN_MODE, e.BTN_THUMBL, e.BTN_THUMBR]
STICK = AbsInfo(value=128, min=0, max=255, fuzz=0, flat=15, resolution=0)
TRIG = AbsInfo(value=0, min=0, max=255, fuzz=0, flat=0, resolution=0)
HAT = AbsInfo(value=0, min=-1, max=1, fuzz=0, flat=0, resolution=0)
CAPS = {
    e.EV_KEY: KEYS,
    e.EV_ABS: [(e.ABS_X, STICK), (e.ABS_Y, STICK), (e.ABS_Z, STICK), (e.ABS_RZ, STICK),
               (e.ABS_GAS, TRIG), (e.ABS_BRAKE, TRIG), (e.ABS_HAT0X, HAT), (e.ABS_HAT0Y, HAT)],
}
REST = {e.ABS_X: 128, e.ABS_Y: 128, e.ABS_Z: 128, e.ABS_RZ: 128, e.ABS_GAS: 0, e.ABS_BRAKE: 0,
        e.ABS_HAT0X: 0, e.ABS_HAT0Y: 0}
# Seconds a press is held, and the pause after it (the setup needs the pad
# still for a few frames before and after each control).
HOLD = 0.3
PAUSE = 0.6
SAVE_HOLD = 1.8
WAIT_START = 240
# Steps (and seconds each) a stick or trigger takes between rest and edge.
RAMP = 4
RAMP_STEP = 0.016

# The setup's steps in order (PadCalibration.STEPS), as (name, events).
STEPS = [
    ("a", [(e.EV_KEY, e.BTN_SOUTH, 1)]),
    ("b", [(e.EV_KEY, e.BTN_EAST, 1)]),
    ("x", [(e.EV_KEY, e.BTN_NORTH, 1)]),
    ("y", [(e.EV_KEY, e.BTN_WEST, 1)]),
    ("dpup", [(e.EV_ABS, e.ABS_HAT0Y, -1)]),
    ("dpdown", [(e.EV_ABS, e.ABS_HAT0Y, 1)]),
    ("dpleft", [(e.EV_ABS, e.ABS_HAT0X, -1)]),
    ("dpright", [(e.EV_ABS, e.ABS_HAT0X, 1)]),
    ("leftshoulder", [(e.EV_KEY, e.BTN_TL, 1)]),
    ("rightshoulder", [(e.EV_KEY, e.BTN_TR, 1)]),
    ("lefttrigger", [(e.EV_KEY, e.BTN_TL2, 1), (e.EV_ABS, e.ABS_BRAKE, 255)]),
    ("righttrigger", [(e.EV_KEY, e.BTN_TR2, 1), (e.EV_ABS, e.ABS_GAS, 255)]),
    ("start", [(e.EV_KEY, e.BTN_START, 1)]),
    ("back", [(e.EV_KEY, e.BTN_SELECT, 1)]),
    ("leftx", [(e.EV_ABS, e.ABS_X, 255)]),
    ("lefty", [(e.EV_ABS, e.ABS_Y, 0)]),
    ("rightx", [(e.EV_ABS, e.ABS_Z, 255)]),
    ("righty", [(e.EV_ABS, e.ABS_RZ, 0)]),
    ("leftstick", [(e.EV_KEY, e.BTN_THUMBL, 1)]),
    ("rightstick", [(e.EV_KEY, e.BTN_THUMBR, 1)]),
]
# What the game should then read: X button 2, Y 3, right trigger axis 5,
# Start button 6, D-pad up button 11, right stick Y axis 3 at -1.
TESTS = [
    ("test_x", [(e.EV_KEY, e.BTN_NORTH, 1)]),
    ("test_y", [(e.EV_KEY, e.BTN_WEST, 1)]),
    ("test_rt", [(e.EV_KEY, e.BTN_TR2, 1), (e.EV_ABS, e.ABS_GAS, 255)]),
    ("test_start", [(e.EV_KEY, e.BTN_START, 1)]),
    ("test_dpup", [(e.EV_ABS, e.ABS_HAT0Y, -1)]),
    ("test_rstick_up", [(e.EV_ABS, e.ABS_RZ, 0)]),
]


def wait_for(log, text, limit):
    end = time.time() + limit
    while time.time() < end:
        try:
            with open(log, errors="replace") as f:
                if text in f.read():
                    return True
        except FileNotFoundError:
            pass
        time.sleep(0.25)
    return False


def move(ui, events, back):
    """Buttons at once; sticks and triggers through RAMP steps, as a real one
    passes between rest and the edge (Firefox's fix on Linux reads a jump
    straight to the edge as a digital button, not the stick)."""
    for i in range(1, RAMP + 1):
        for t, c, v in events:
            if t == e.EV_ABS:
                start, end = (v, REST[c]) if back else (REST[c], v)
                ui.write(t, c, round(start + (end - start) * i / RAMP))
            elif i == RAMP:
                ui.write(t, c, 0 if back else v)
        ui.syn()
        time.sleep(RAMP_STEP)


def act(ui, name, events, hold=HOLD, after=PAUSE):
    print("VPAD %s %.3f" % (name, time.time()), flush=True)
    move(ui, events, False)
    time.sleep(hold)
    move(ui, events, True)
    time.sleep(after)


def main():
    if len(sys.argv) != 3 or sys.argv[2] not in ("setup", "plain"):
        print(__doc__)
        return 2
    log, scenario = sys.argv[1], sys.argv[2]
    ui = UInput(CAPS, name="8BitDo Ultimate 2 Wireless", vendor=0x2dc8, product=0x6012, version=0x0100,
                bustype=e.BUS_BLUETOOTH)
    for c, v in REST.items():
        ui.write(e.EV_ABS, c, v)
    ui.syn()
    print("VPAD device %s" % ui.device.path, flush=True)
    try:
        if not wait_for(log, "PAD_PROBE start", WAIT_START):
            print("VPAD no PAD_PROBE start line in %s" % log, flush=True)
            return 1
        time.sleep(3)
        # A page sees pads only after a button press on one (a gamepad gesture).
        act(ui, "wake", [(e.EV_KEY, e.BTN_SOUTH, 1)], after=1.5)
        if scenario == "setup":
            act(ui, "prompt", [(e.EV_KEY, e.BTN_SOUTH, 1)], after=2.0)
            for name, events in STEPS:
                act(ui, "step_" + name, events)
            time.sleep(1.0)
            act(ui, "hold_start", [(e.EV_KEY, e.BTN_START, 1)], hold=SAVE_HOLD, after=1.5)
        for name, events in TESTS:
            act(ui, name, events, hold=0.5, after=0.8)
        print("VPAD done %.3f" % time.time(), flush=True)
        time.sleep(2)
    finally:
        ui.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
