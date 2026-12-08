#!/usr/bin/env python3
"""A stand-in for the commands of the session in the window tests, chosen by the name it is run as: fili-cal, fili-im,
xdg-open and the clipboard. Everything stays in STUB_DIR: the clipboard of the user is never read nor written."""
import datetime
import json
import os
import sys

HERE = os.environ["STUB_DIR"]
name, args = os.path.basename(sys.argv[0]), sys.argv[1:]


def log(file):
    with open(os.path.join(HERE, file), "w") as f:
        f.write("".join(a + "\n" for a in args))


def read(file):
    try:
        with open(os.path.join(HERE, file), "rb") as f:
            return f.read()
    except OSError:
        return None


if name == "cal" and args[:1] == ["list"]:
    day = datetime.date.today() + datetime.timedelta(days=2)
    print(json.dumps([{"id": "ev1", "title": "Quarter review", "start": f"{day}T10:00", "all_day": False}]))
elif name == "cal":
    log("cal.log")
elif name == "im" and "chats" in args:
    find = next((a[7:].lower() for a in args if a.startswith("--find=")), "")
    print(json.dumps([c for c in [{"id": 7, "title": "Review team"}] if find in c["title"].lower()]))
elif name == "im":
    log("im.log")
elif name == "video":
    log("video.log")
elif name == "xdg-open":
    log("open.log")
elif name == "wl-copy":
    with open(os.path.join(HERE, "clipboard"), "wb") as f:
        f.write(sys.stdin.buffer.read())
elif name == "wl-paste":
    image = read("image")
    if "--list-types" in args:
        print("image/png" if image else "text/plain")
    elif "image/png" in args:
        sys.stdout.buffer.write(image or b"")
    elif not image:
        sys.stdout.buffer.write(read("clipboard") or b"")
    else:
        sys.exit(1)
