"""Reads eslogger's lines and keeps who created, changed or read what: the true answers the algorithm is measured against."""
import sys, json, os, collections, signal
out, now, home = sys.argv[1], sys.argv[2], os.path.expanduser("~")
places = (home + "/", "/Library/", "/Users/Shared/", "/private/var/folders/")
depth = ((home + "/Library/", 5), (home + "/", 3), ("/Library/", 4), ("/Users/Shared/", 2), ("/private/var/folders/", 6))
seen, exe, lost, last, count = collections.defaultdict(collections.Counter), {}, 0, None, 0

def short(path):
    for base, n in depth:
        if path.startswith(base): return base + "/".join(path[len(base):].split("/")[:n])

def save(*stop):
    with open(out + ".part", "w") as f: json.dump({"events": count, "lost": lost, "seen": {k: dict(v) for k, v in seen.items()}}, f)
    os.replace(out + ".part", out)
    if stop: sys.exit(0)

signal.signal(signal.SIGTERM, save); signal.signal(signal.SIGINT, signal.SIG_IGN)
for line in sys.stdin:
    try: e = json.loads(line)
    except ValueError: continue
    count += 1
    s = e.get("global_seq_num")
    if s is not None:
        if last is not None and s > last + 1: lost += s - last - 1
        last = s
    p, ev = e["process"], e["event"]; pid = p["audit_token"]["pid"]; me = p["executable"]["path"]; exe[pid] = me
    if "exec" in ev:
        t = ev["exec"]["target"]; exe[t["audit_token"]["pid"]] = t["executable"]["path"]; continue
    r = (p.get("responsible_audit_token") or {}).get("pid", pid); who = exe.get(r, me) if r != pid else me
    if not who.startswith(("/Applications/", home + "/Applications/")) and ".app/" in me: who = me
    kind = path = None
    for name in ("create", "rename"):
        if name in ev:
            d = ev[name]["destination"]; kind = "new"
            path = d["existing_file"]["path"] if "existing_file" in d else d["new_path"]["dir"]["path"] + "/" + d["new_path"]["filename"]
    if "close" in ev: path, kind = ev["close"]["target"]["path"], "write" if ev["close"].get("modified") else "read"
    if not path or not path.startswith(places): continue
    try: app = open(now).read().strip()
    except OSError: app = ""
    if q := short(path): seen[q][f"{kind}|{who}|{me}|{p.get('signing_id')}|{app}"] += 1
    if count % 200000 == 0: save()
save()
