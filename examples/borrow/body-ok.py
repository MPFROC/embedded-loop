#!/usr/bin/env python3
import json
import os

path = os.environ["BORROW_TARGET"]
with open(path) as f:
    data = json.load(f)
data["0x104"] = 0x42
with open(path, "w") as f:
    json.dump(data, f)

with open(os.environ["BORROW_OUT"], "w") as f:
    f.write("0x42\n")
