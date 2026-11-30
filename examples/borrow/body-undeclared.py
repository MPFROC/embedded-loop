#!/usr/bin/env python3
import json
import os

# Writes outside the declared touch set. The envelope must report it.
path = os.environ["BORROW_TARGET"]
with open(path) as f:
    data = json.load(f)
data["0x108"] = 0xAA
with open(path, "w") as f:
    json.dump(data, f)

with open(os.environ["BORROW_OUT"], "w") as f:
    f.write("0xAA\n")
