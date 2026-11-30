#!/usr/bin/env python3
import json
import os

# A body that makes the restore write fail, to prove the envelope reports it.
path = os.environ["BORROW_TARGET"]
with open(path) as f:
    data = json.load(f)
data["0x104"] = 0x55
with open(path, "w") as f:
    json.dump(data, f)

with open(os.environ["BORROW_OUT"], "w") as f:
    f.write("0x55\n")

os.chmod(path, 0o444)
