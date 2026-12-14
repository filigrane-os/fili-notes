#!/usr/bin/env python3
"""A stand-in for fili-contact in the window tests: the commands Carnet runs, answered as Rolodex answers them
(`suggest` with nothing typed finds nobody, `--kind` gives one row per address or number, without picture)."""
import json
import os
import sys

# A picture that exists, for Ann: Carnet offers only pictures it can read
PHOTO = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "icons", "fili-notes.svg")

PEOPLE = [
    {"uid": "1", "name": "Ann", "emails": ["ann@example.org"], "phones": ["+33611223344"], "seen": 3, "photo": PHOTO},
    {"uid": "2", "name": "Bob", "emails": [], "phones": ["+33622334455"], "seen": 5, "photo": ""},
    {"uid": "3", "name": "Zoé", "emails": ["zoe@example.org"], "phones": [], "seen": 1, "photo": "/nowhere.jpg"},
]


def suggest(prefix, kind, limit):
    p = prefix.strip().lower()
    if not p:
        return []
    digits = "".join(c for c in p if c.isdigit())
    out = []
    for c in sorted(PEOPLE, key=lambda c: -c["seen"]):
        named = any(w.startswith(p) for w in c["name"].lower().split())
        if kind == "email":
            out += [{"uid": c["uid"], "name": c["name"], "email": e} for e in c["emails"] if named or e.startswith(p)]
        elif kind == "phone":
            out += [{"uid": c["uid"], "name": c["name"], "phone": n} for n in c["phones"]
                    if named or (len(digits) >= 2 and digits in n)]
        elif named or any(e.startswith(p) for e in c["emails"]):
            out.append(c)
    return out[:limit]


def option(args, name, default=""):
    return args[args.index(name) + 1] if name in args else default


args = sys.argv[1:]
verb = args[0] if args else ""
if verb == "list":
    print(json.dumps(PEOPLE))
elif verb == "suggest":
    print(json.dumps(suggest(args[1], option(args, "--kind"), int(option(args, "--limit", "10")))))
elif verb == "show":
    # A search that finds one: the first whose name holds the text
    found = [c for c in PEOPLE if args[1].lower() in c["name"].lower()]
    print(json.dumps(found[0] if found else None))
    sys.exit(0 if found else 1)
elif verb == "lookup":
    found = [c for c in PEOPLE if args[1] in c["emails"] or args[1] in c["phones"]]
    print(json.dumps(found[0] if found else None))
elif verb == "add":
    pass
else:
    sys.exit(2)
