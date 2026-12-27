#!/usr/bin/env python3
"""Run a command as if a person typed it: in a pseudo terminal, with answers to its questions.

    typed.py [QUESTION ANSWER]... -- COMMAND [ARGUMENT]...

Each ANSWER is typed when the output has the QUESTION after the previous one. Prints what the
terminal showed and ends with the exit code of the command; 99 when a question did not come.
"""

import os
import pty
import re
import select
import signal
import sys
import time

at = sys.argv.index("--")
talk = sys.argv[1:at]
pairs = list(zip(talk[::2], talk[1::2]))
command = sys.argv[at + 1:]

pid, fd = pty.fork()
if pid == 0:
    for name in ("AI_AGENT", "CLAUDECODE", "CODEX_THREAD_ID", "CODEX_CI"):
        os.environ.pop(name, None)
    os.execvp(command[0], command)

seen, start, limit, ended = "", 0, time.time() + 20, False
while time.time() < limit:
    ready, _, _ = select.select([fd], [], [], 0.2)
    if ready:
        try:
            data = os.read(fd, 65536)
        except OSError:
            data = b""
        if not data:
            ended = True
            break
        seen += data.decode("utf-8", "replace")
    if pairs and pairs[0][0] in seen[start:]:
        question, answer = pairs.pop(0)
        start = seen.index(question, start) + len(question)
        os.write(fd, answer.encode() + b"\n")

if not ended:
    os.kill(pid, signal.SIGKILL)
_, status = os.waitpid(pid, 0)
sys.stdout.write(re.sub(r"\x1b\[[0-9;?]*[a-zA-Z]", "", seen).replace("\r\n", "\n"))
if pairs:
    print(f"\ntyped.py: the question did not come: {pairs[0][0]}")
    sys.exit(99)
sys.exit(os.waitstatus_to_exitcode(status))
