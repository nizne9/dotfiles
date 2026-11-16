#!/usr/bin/env python3
"""Keep the internal panel at 240 Hz on AC and 60 Hz on battery."""

import argparse
import json
import logging
from pathlib import Path
import subprocess
import time


POWER_SUPPLIES = Path("/sys/class/power_supply")
OUTPUT = "eDP-1"
INTERVAL = 3


def on_external_power():
    # Battery peripherals can report online=1 too. Only count supplies
    # that deliver external power, including USB-C PD adapters.
    for supply in POWER_SUPPLIES.iterdir():
        try:
            supply_type = (supply / "type").read_text().strip()
            if supply_type == "Mains" or supply_type.startswith("USB"):
                if (supply / "online").read_text().strip() == "1":
                    return True
        except FileNotFoundError:
            continue  # A USB supply can disappear during unplug.
    return False


def reconcile():
    refresh = 240000 if on_external_power() else 60000
    result = subprocess.run(
        ["niri", "msg", "--json", "outputs"],
        check=True, capture_output=True, text=True, timeout=5,
    )
    panel = json.loads(result.stdout).get(OUTPUT)
    if panel is None or panel["current_mode"] is None or panel["logical"] is None:
        return  # Respect lid closure and explicitly disabled panels.

    current = panel["modes"][panel["current_mode"]]
    target = next(
        (mode for mode in panel["modes"]
         if mode["width"] == 2560 and mode["height"] == 1600
         and mode["refresh_rate"] == refresh),
        None,
    )
    if target is None:
        raise RuntimeError(f"{OUTPUT} does not advertise 2560x1600 at {refresh / 1000:g} Hz")
    if all(current[key] == target[key] for key in ("width", "height", "refresh_rate")):
        return

    subprocess.run(
        ["niri", "msg", "output", OUTPUT, "mode", f"2560x1600@{refresh / 1000:.3f}"],
        check=True, capture_output=True, text=True, timeout=5,
    )
    logging.info("Set %s to %g Hz", OUTPUT, refresh / 1000)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--once", action="store_true", help="Apply the current power policy once")
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    last_error = None
    while True:
        try:
            reconcile()
            last_error = None
        except (OSError, ValueError, KeyError, IndexError, RuntimeError, subprocess.SubprocessError) as error:
            message = str(error)
            if message != last_error:
                logging.warning("Panel refresh update failed: %s", message)
                last_error = message
            if args.once:
                return 1
        if args.once:
            return 0
        # Recheck the actual mode so kanshi applies, config reloads and
        # resume events converge back to the power policy automatically.
        time.sleep(INTERVAL)


if __name__ == "__main__":
    raise SystemExit(main())
