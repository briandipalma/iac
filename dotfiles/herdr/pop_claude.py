#!/usr/bin/env python3
"""Pop the Claude session in the focused kitty window's herdr out to a new niri workspace.

Run from a niri keybind. It:
  1. asks kitty (remote control socket, see kitty.conf) for the focused window,
     and whether that window is ssh'ed somewhere (`kitten ssh` or `ssh`);
  2. runs pop_claude_remote.sh on that host (or locally) to find the herdr client
     in that window and the Claude session in its focused pane;
  3. focuses the last free workspace on the focused niri output and opens kitty
     there, running a new herdr session on the same host, in the pane's cwd;
  4. starts `claude --resume <id>` in that new herdr session.
The original herdr pane is left running.
"""

import json
import os
import shlex
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
REMOTE_SCRIPT = (HERE / "pop_claude_remote.sh").read_text()

# ssh options that take an argument (from ssh(1)).
SSH_OPTS_WITH_ARG = set("BbcDEeFIiJLlmOoPpQRSWw")
# ssh options that would break the non-interactive calls or the new window.
SSH_OPTS_DROPPED = {"-t", "-T", "-N", "-f", "-n"}


def fail(message: str) -> None:
    subprocess.run(["notify-send", "--app-name=herdr", "Pop Claude", message], check=False)
    sys.exit(f"pop_claude: {message}")


def run(argv: list[str], stdin: str | None = None) -> str:
    result = subprocess.run(argv, input=stdin, capture_output=True, text=True)
    if result.returncode != 0:
        fail(result.stderr.strip() or f"{argv[0]} exited with {result.returncode}")
    return result.stdout


def focused_kitty_window() -> dict:
    window = json.loads(run(["niri", "msg", "-j", "focused-window"]) or "null")
    if not window or window.get("app_id") != "kitty":
        fail("The focused window is not kitty.")
    socket = f"unix:{os.environ['XDG_RUNTIME_DIR']}/kitty-{window['pid']}.sock"
    os_windows = json.loads(run(["kitten", "@", "--to", socket, "ls"]))
    os_window = next((o for o in os_windows if o["is_focused"]), None) or next(
        o for o in os_windows if o["is_active"]
    )
    tab = next(t for t in os_window["tabs"] if t["is_active"])
    return next(w for w in tab["windows"] if w["is_active"])


def kitty_public_key(processes: list[dict]) -> str:
    """KITTY_PUBLIC_KEY is unique per kitty instance and inherited by its children."""
    for process in processes:
        try:
            environ = Path(f"/proc/{process['pid']}/environ").read_bytes().split(b"\0")
        except OSError:
            continue
        for entry in environ:
            if entry.startswith(b"KITTY_PUBLIC_KEY="):
                return entry.split(b"=", 1)[1].decode()
    fail("Could not read KITTY_PUBLIC_KEY from the focused kitty window.")


def parse_ssh(args: list[str], kitten: bool) -> tuple[list[str], str]:
    """Split an ssh argv (after `ssh`) into the options to reuse and the destination."""
    options, i = [], 0
    while i < len(args):
        arg = args[i]
        if kitten and arg.startswith("--kitten"):
            i += 1 if "=" in arg else 2
        elif arg == "--":
            i += 1
            break
        elif not arg.startswith("-"):
            break
        elif len(arg) == 2 and arg[1] in SSH_OPTS_WITH_ARG:
            options += args[i : i + 2]
            i += 2
        else:
            if arg not in SSH_OPTS_DROPPED:
                options.append(arg)
            i += 1
    if i >= len(args):
        fail("Could not find the ssh destination of the focused kitty window.")
    return options, args[i]


def ssh_connection(processes: list[dict]) -> tuple[bool, list[str], str] | None:
    """(is kitten ssh, ssh options, destination), or None if the window is local."""
    for process in processes:
        argv = process["cmdline"]
        if len(argv) > 1 and Path(argv[0]).name == "kitten" and argv[1] == "ssh":
            return (True, *parse_ssh(argv[2:], kitten=True))
    for process in processes:
        argv = process["cmdline"]
        if argv and Path(argv[0]).name == "ssh":
            return (False, *parse_ssh(argv[1:], kitten=False))
    return None


def herdr_side(connection, *args: str) -> str:
    command = ["bash", "-s", "--", *args]
    if connection:
        _, options, destination = connection
        command = ["ssh", "-o", "BatchMode=yes", *options, destination, shlex.join(command)]
    return run(command, stdin=REMOTE_SCRIPT)


def focus_last_free_workspace() -> None:
    workspaces = json.loads(run(["niri", "msg", "-j", "workspaces"]))
    output = next(w["output"] for w in workspaces if w["is_focused"])
    free = [w for w in workspaces if w["output"] == output and w["active_window_id"] is None]
    if not free:
        fail("No free niri workspace on this output.")
    run(["niri", "msg", "action", "focus-workspace", str(max(w["idx"] for w in free))])


def kitty_command(connection, cwd: str, herdr_session: str) -> list[str]:
    if not connection:
        return ["kitty", "--directory", cwd, "herdr", "--session", herdr_session]
    kitten, options, destination = connection
    remote = f"cd {shlex.quote(cwd)} && exec herdr --session {shlex.quote(herdr_session)}"
    ssh = ["kitten", "ssh"] if kitten else ["ssh"]
    return ["kitty", *ssh, "-t", *options, destination, remote]


def main() -> None:
    window = focused_kitty_window()
    processes = window["foreground_processes"]
    connection = ssh_connection(processes)

    info = json.loads(
        herdr_side(connection, "info", kitty_public_key(processes), str(window["id"]))
    )

    focus_last_free_workspace()
    subprocess.Popen(
        kitty_command(connection, info["cwd"], info["herdr_session"]),
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )

    if not info["running"]:
        herdr_side(connection, "resume", info["herdr_session"], info["claude_session_id"])


if __name__ == "__main__":
    main()
