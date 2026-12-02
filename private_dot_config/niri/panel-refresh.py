#!/usr/bin/env python3
"""Keep the internal panel at high refresh on AC and ~60 Hz on battery.

Event-driven via Linux netlink uevents (power_supply/drm) and niri's
Unix-domain IPC socket ($NIRI_SOCKET), with zero polling or subprocess forks.
"""

from __future__ import annotations

import argparse
import json
import logging
import os
from pathlib import Path
import selectors
import signal
import socket
import time


POWER_SUPPLIES = Path("/sys/class/power_supply")
DEFAULT_OUTPUT = "eDP-1"
NETLINK_KOBJECT_UEVENT = 15
UEVENT_GROUP_KERNEL = 1
UEVENT_SUBSYSTEMS = frozenset({"power_supply", "drm"})
NIRI_TRIGGER_EVENTS = frozenset({"ConfigLoaded", "WorkspacesChanged", "OutputsChanged"})
MIN_LOW_REFRESH_MHZ = 59000
DEBOUNCE_SECONDS = 0.25
SOCKET_TIMEOUT = 5.0


def on_external_power(power_supplies: Path = POWER_SUPPLIES) -> bool:
    """Return True if any Mains or USB external power supply reports online=1."""
    # Battery peripherals can report online=1 too. Only count supplies
    # that deliver external power, including USB-C PD adapters.
    try:
        entries = list(power_supplies.iterdir())
    except OSError:
        return False
    for supply in entries:
        try:
            supply_type = (supply / "type").read_text(encoding="utf-8").strip()
            if supply_type == "Mains" or supply_type.startswith("USB"):
                if (supply / "online").read_text(encoding="utf-8").strip() == "1":
                    return True
        except OSError:
            # USB-C PD supplies can disappear or return ENODEV/EIO during unplug.
            continue
    return False


def get_niri_socket_path() -> str:
    path = os.environ.get("NIRI_SOCKET", "").strip()
    if not path:
        raise RuntimeError("NIRI_SOCKET environment variable is not set")
    return path


def _recv_line_and_rest(sock: socket.socket) -> tuple[str, bytearray]:
    buf = bytearray()
    while True:
        chunk = sock.recv(65536)
        if not chunk:
            break
        nl = chunk.find(b"\n")
        if nl != -1:
            buf.extend(chunk[:nl])
            return buf.decode("utf-8"), bytearray(chunk[nl + 1 :])
        buf.extend(chunk)
    if not buf:
        raise EOFError("niri IPC socket closed without response")
    return buf.decode("utf-8"), bytearray()


def _recv_line(sock: socket.socket) -> str:
    line, _rest = _recv_line_and_rest(sock)
    return line


def niri_request(socket_path: str, payload: object, timeout: float = SOCKET_TIMEOUT) -> object:
    """Send a single request over niri's Unix IPC socket and return its Ok value."""
    wire = (json.dumps(payload, separators=(",", ":")) + "\n").encode("utf-8")
    with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
        sock.settimeout(timeout)
        sock.connect(socket_path)
        sock.sendall(wire)
        response = json.loads(_recv_line(sock))
    if not isinstance(response, dict):
        raise RuntimeError(f"Unexpected niri IPC response: {response!r}")
    if "Err" in response:
        raise RuntimeError(f"niri IPC error: {response['Err']}")
    if "Ok" not in response:
        raise RuntimeError(f"Malformed niri IPC response: {response!r}")
    return response["Ok"]


def get_outputs(socket_path: str) -> dict:
    reply = niri_request(socket_path, "Outputs")
    if not isinstance(reply, dict) or not isinstance(reply.get("Outputs"), dict):
        raise RuntimeError(f"Unexpected Outputs reply: {reply!r}")
    return reply["Outputs"]


def build_set_mode_request(output_name: str, mode: dict) -> dict:
    return {
        "Output": {
            "output": output_name,
            "action": {
                "Mode": {
                    "mode": {
                        "Specific": {
                            "width": int(mode["width"]),
                            "height": int(mode["height"]),
                            "refresh": round(mode["refresh_rate"] / 1000.0, 3),
                        }
                    }
                }
            },
        }
    }


def set_output_mode(socket_path: str, output_name: str, mode: dict) -> None:
    reply = niri_request(socket_path, build_set_mode_request(output_name, mode))
    if not isinstance(reply, dict) or reply.get("OutputConfigChanged") != "Applied":
        raise RuntimeError(f"Failed to apply mode on {output_name}: {reply!r}")


def select_panel(outputs: dict, preferred_name: str = DEFAULT_OUTPUT) -> tuple[str, dict] | None:
    """Locate the internal panel output, preferring preferred_name then any eDP-*."""
    if preferred_name in outputs:
        return preferred_name, outputs[preferred_name]
    for name in sorted(outputs):
        if name.startswith("eDP-"):
            return name, outputs[name]
    return None


def choose_target_mode(panel: dict, external_power: bool) -> dict | None:
    """Dynamically pick highest (AC) or lowest >=59 Hz (battery) native mode."""
    current_idx = panel.get("current_mode")
    if current_idx is None or panel.get("logical") is None:
        return None  # Respect lid closure and explicitly disabled panels.

    modes = panel.get("modes") or []
    if not (0 <= current_idx < len(modes)):
        raise RuntimeError(f"Invalid current_mode index {current_idx!r}")
    current = modes[current_idx]

    preferred = next((m for m in modes if m.get("is_preferred")), None)
    base = preferred if preferred is not None else current
    width, height = base["width"], base["height"]

    candidates = [m for m in modes if m["width"] == width and m["height"] == height]
    if len({m["refresh_rate"] for m in candidates}) < 2:
        return None  # Panel exposes only a single refresh rate at native size.

    if external_power:
        return max(candidates, key=lambda m: m["refresh_rate"])

    low_candidates = [m for m in candidates if m["refresh_rate"] >= MIN_LOW_REFRESH_MHZ]
    return min(low_candidates or candidates, key=lambda m: m["refresh_rate"])


def reconcile(
    socket_path: str,
    output_name: str = DEFAULT_OUTPUT,
    power_supplies: Path = POWER_SUPPLIES,
) -> bool:
    """Ensure the internal panel refresh rate matches current power policy."""
    outputs = get_outputs(socket_path)
    selected = select_panel(outputs, output_name)
    if selected is None:
        return False

    resolved_name, panel = selected
    external = on_external_power(power_supplies)
    target = choose_target_mode(panel, external)
    if target is None:
        return False

    current = panel["modes"][panel["current_mode"]]
    if all(current[key] == target[key] for key in ("width", "height", "refresh_rate")):
        return False

    set_output_mode(socket_path, resolved_name, target)
    logging.info(
        "Set %s to %dx%d@%g Hz (%s)",
        resolved_name,
        target["width"],
        target["height"],
        target["refresh_rate"] / 1000.0,
        "AC" if external else "battery",
    )
    return True


def parse_uevent_subsystem(data: bytes) -> str | None:
    """Extract SUBSYSTEM=<name> from a raw kernel kobject uevent datagram."""
    for field in data.split(b"\x00"):
        if field.startswith(b"SUBSYSTEM="):
            return field[10:].decode("ascii", errors="ignore")
    return None


def open_uevent_socket() -> socket.socket | None:
    try:
        sock = socket.socket(socket.AF_NETLINK, socket.SOCK_DGRAM, NETLINK_KOBJECT_UEVENT)
        sock.bind((0, UEVENT_GROUP_KERNEL))
        sock.setblocking(False)
        return sock
    except OSError as error:
        logging.warning("Unable to open netlink uevent socket: %s", error)
        return None


def open_event_stream(
    socket_path: str, timeout: float = SOCKET_TIMEOUT
) -> tuple[socket.socket, bytearray]:
    sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        sock.settimeout(timeout)
        sock.connect(socket_path)
        sock.sendall(b'"EventStream"\n')
        ack_line, rest = _recv_line_and_rest(sock)
        ack = json.loads(ack_line)
        if not isinstance(ack, dict) or "Ok" not in ack:
            raise RuntimeError(f"EventStream rejected by niri: {ack!r}")
        sock.setblocking(False)
        return sock, rest
    except BaseException:
        sock.close()
        raise


def run_daemon(
    socket_path: str,
    output_name: str = DEFAULT_OUTPUT,
    power_supplies: Path = POWER_SUPPLIES,
) -> int:
    stop_read_fd, stop_write_fd = os.pipe()
    os.set_blocking(stop_read_fd, False)
    os.set_blocking(stop_write_fd, False)
    stop_requested = False

    def handle_signal(_signum: int, _frame: object) -> None:
        nonlocal stop_requested
        stop_requested = True
        try:
            os.write(stop_write_fd, b"x")
        except OSError:
            pass

    prev_sigterm = signal.signal(signal.SIGTERM, handle_signal)
    prev_sigint = signal.signal(signal.SIGINT, handle_signal)

    uevent_sock: socket.socket | None = None
    stream_sock: socket.socket | None = None
    selector = selectors.DefaultSelector()

    try:
        selector.register(stop_read_fd, selectors.EVENT_READ, "stop")

        uevent_sock = open_uevent_socket()
        if uevent_sock is not None:
            selector.register(uevent_sock, selectors.EVENT_READ, "uevent")

        stream_sock, stream_buf = open_event_stream(socket_path)
        selector.register(stream_sock, selectors.EVENT_READ, "niri")

        last_error: str | None = None

        def try_reconcile() -> None:
            nonlocal last_error
            try:
                reconcile(socket_path, output_name=output_name, power_supplies=power_supplies)
                last_error = None
            except (OSError, ValueError, KeyError, IndexError, RuntimeError, EOFError) as error:
                message = str(error)
                if message != last_error:
                    logging.warning("Panel refresh update failed: %s", message)
                    last_error = message

        # Apply policy immediately at daemon start.
        try_reconcile()
        reconcile_at: float | None = None

        while not stop_requested:
            timeout: float | None = None
            if reconcile_at is not None:
                timeout = max(0.0, reconcile_at - time.monotonic())

            events = selector.select(timeout=timeout)
            for key, _mask in events:
                tag = key.data
                if tag == "stop":
                    try:
                        os.read(stop_read_fd, 64)
                    except OSError:
                        pass
                    return 0

                if tag == "uevent" and uevent_sock is not None:
                    while True:
                        try:
                            packet = uevent_sock.recv(16384)
                        except BlockingIOError:
                            break
                        subsystem = parse_uevent_subsystem(packet)
                        if subsystem in UEVENT_SUBSYSTEMS and reconcile_at is None:
                            reconcile_at = time.monotonic() + DEBOUNCE_SECONDS

                elif tag == "niri" and stream_sock is not None:
                    while True:
                        try:
                            chunk = stream_sock.recv(65536)
                        except BlockingIOError:
                            break
                        if not chunk:
                            logging.info("niri EventStream closed; exiting")
                            return 0 if stop_requested else 1
                        stream_buf.extend(chunk)

                    while True:
                        nl = stream_buf.find(b"\n")
                        if nl == -1:
                            break
                        raw_line = bytes(stream_buf[:nl])
                        del stream_buf[: nl + 1]
                        if not raw_line.strip():
                            continue
                        try:
                            event = json.loads(raw_line.decode("utf-8"))
                        except (UnicodeDecodeError, ValueError):
                            continue
                        if isinstance(event, dict) and (event.keys() & NIRI_TRIGGER_EVENTS):
                            if reconcile_at is None:
                                reconcile_at = time.monotonic() + DEBOUNCE_SECONDS

            if reconcile_at is not None and time.monotonic() >= reconcile_at:
                reconcile_at = None
                try_reconcile()

        return 0
    finally:
        selector.close()
        if uevent_sock is not None:
            uevent_sock.close()
        if stream_sock is not None:
            stream_sock.close()
        os.close(stop_read_fd)
        os.close(stop_write_fd)
        signal.signal(signal.SIGTERM, prev_sigterm)
        signal.signal(signal.SIGINT, prev_sigint)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--once", action="store_true", help="Apply the current power policy once")
    parser.add_argument(
        "--output",
        default=DEFAULT_OUTPUT,
        help=f"Preferred internal panel output name (default: {DEFAULT_OUTPUT})",
    )
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")

    try:
        socket_path = get_niri_socket_path()
    except RuntimeError as error:
        logging.error("%s", error)
        return 1

    if args.once:
        try:
            reconcile(socket_path, output_name=args.output)
            return 0
        except (OSError, ValueError, KeyError, IndexError, RuntimeError, EOFError) as error:
            logging.warning("Panel refresh update failed: %s", error)
            return 1

    try:
        return run_daemon(socket_path, output_name=args.output)
    except (OSError, ValueError, RuntimeError, EOFError) as error:
        logging.error("Panel refresh daemon error: %s", error)
        return 1


if __name__ == "__main__":
    raise SystemExit(main())
