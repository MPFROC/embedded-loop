#!/usr/bin/env python3
import json
import os
import time

# Forks a child that would keep touching the target after the parent dies.
# With start_new_session=True + killpg, the envelope kills the whole group.
path = os.environ["BORROW_TARGET"]
orphan = path + ".orphan"

pid = os.fork()
if pid == 0:
    time.sleep(1)
    with open(orphan, "w") as f:
        f.write("orphan\n")
    os._exit(0)

with open(path) as f:
    data = json.load(f)
data["0x104"] = 0x33
with open(path, "w") as f:
    json.dump(data, f)

with open(os.environ["BORROW_OUT"], "w") as f:
    f.write("0x33\n")

time.sleep(30)
