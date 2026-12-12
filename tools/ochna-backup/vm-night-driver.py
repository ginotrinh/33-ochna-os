#!/usr/bin/env python3
"""OCHNA-G8: run a command over ssh on a pseudo terminal and type the answers of an interactive session.
Usage: vm-night-driver.py <passphrase file> <ssh command...>
Answers: "Type yes to back up:" -> yes; any "passphrase:" prompt -> the passphrase. Prints the whole transcript, except
that the passphrase is never echoed back by the terminal (gpg turns echo off). Exit code = the command's exit code.
This is the interactive path of the install night (gpg asking on the terminal), driven the way a person would type."""
import os
import pty
import re
import select
import sys
import time

pw = open(sys.argv[1], encoding="utf-8").read().strip()
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
buf, deadline = "", time.monotonic() + 1800
asked = 0
while time.monotonic() < deadline:
    r, _, _ = select.select([fd], [], [], 1.0)
    if not r:
        continue
    try:
        data = os.read(fd, 4096)
    except OSError:
        break
    if not data:
        break
    text = data.decode("utf-8", "replace")
    sys.stdout.write(text)
    sys.stdout.flush()
    buf = (buf + text)[-300:]
    if re.search(r"Type yes to back up: $", buf):
        os.write(fd, b"yes\n")
        buf = ""
    elif re.search(r"(?i)passphrase: ?$", buf):
        os.write(fd, pw.encode() + b"\n")
        asked += 1
        buf = ""
_, status = os.waitpid(pid, 0)
print(f"\n[driver] passphrase prompts answered: {asked}")
sys.exit(os.waitstatus_to_exitcode(status))
