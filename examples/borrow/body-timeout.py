#!/usr/bin/env python3
import json
import os
import time

path = os.environ["BORROW_TARGET"]
with open(path) as f:
    data = json.load(f)
data["0x104"] = 0x77
with open(path, "w") as f:
    json.dump(data, f)

with open(os.environ["BORROW_OUT"], "w") as f:
    f.write("0x77\n")

time.sleep(30)
