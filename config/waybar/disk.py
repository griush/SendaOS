#!/usr/bin/env python3
# Disk usage for Waybar: total percentage of all local disks, details in the tooltip.
# The colour follows the fullest disk, so a full one is not hidden by the total.
import html, json, os

GB = 1e9
disks = {}
with open("/proc/mounts") as f:
    for line in f:
        dev, path, fs = line.split()[:3]
        path = path.encode().decode("unicode_escape")     # spaces are written as \040
        if not dev.startswith("/dev/") or dev.startswith("/dev/loop") or path.startswith("/boot") \
                or fs in ("squashfs", "iso9660"):
            continue
        if dev not in disks or len(path) < len(disks[dev]):   # one line per disk
            disks[dev] = path

rows = []
for path in sorted(disks.values()):
    try:
        s = os.statvfs(path)
    except OSError:
        continue
    used, free = (s.f_blocks - s.f_bfree) * s.f_frsize, s.f_bavail * s.f_frsize
    if used + free:
        rows.append((path, used, free))

if rows:
    pct = lambda used, free: 100 * used / (used + free)
    worst = max(pct(u, f) for _, u, f in rows)
    total = pct(sum(r[1] for r in rows), sum(r[2] for r in rows))
    width = max(len(r[0]) for r in rows)
    tip = "\n".join(f"{p:<{width}}  {u/GB:4.0f} of {(u+f)/GB:4.0f} GB ({pct(u, f):.0f}%), {f/GB:.0f} GB free"
                    for p, u, f in rows)
    print(json.dumps({"text": f"{total:.0f}%", "tooltip": html.escape(tip),
                      "class": "critical" if worst >= 90 else "warning" if worst >= 80 else "ok"}))
