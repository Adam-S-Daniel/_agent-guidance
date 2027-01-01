#!/usr/bin/env python3
"""Read saved Claude Code transcripts; never run a saved command.

  replay.py blocks <root>...                 what the marker hook blocked, and what followed
  replay.py diff <old.sh> <new.sh> <root>... run two hook versions over the saved calls

Only the hook is run, with each saved call as its input. Output is counts and
redacted samples: heredoc bodies and long quoted text are replaced by a length
and whether they hold the marker.
"""
import collections, concurrent.futures as cf, glob, json, os, re, subprocess, sys

TOKEN = "on behalf of @Adam-S-Daniel"
MARK = "github-write-marker: blocked"


def text_of(c):
    if isinstance(c, str):
        return c
    if isinstance(c, list):
        return "\n".join(x.get("text", "") for x in c if isinstance(x, dict))
    return ""


def calls(roots):
    """Per transcript: [{id, tool, input, cwd, ts, result}] in order."""
    for root in roots:
        for path in sorted(glob.glob(os.path.join(root, "**", "*.jsonl"), recursive=True)):
            seen, order = {}, []
            try:
                fh = open(path, encoding="utf-8", errors="replace")
            except OSError:
                continue
            with fh:
                for line in fh:
                    if '"tool_use"' not in line and '"tool_result"' not in line:
                        continue
                    try:
                        d = json.loads(line)
                    except ValueError:
                        continue
                    msg = d.get("message") if isinstance(d, dict) else None
                    content = msg.get("content") if isinstance(msg, dict) else None
                    for b in content if isinstance(content, list) else []:
                        if not isinstance(b, dict):
                            continue
                        if b.get("type") == "tool_use" and isinstance(b.get("input"), dict):
                            if b.get("id") in seen:
                                continue
                            rec = dict(id=b.get("id"), tool=b.get("name") or "", input=b["input"],
                                       cwd=d.get("cwd") or "", ts=d.get("timestamp") or "", result=None)
                            seen[b.get("id")] = rec
                            order.append(rec)
                        elif b.get("type") == "tool_result" and b.get("tool_use_id") in seen:
                            seen[b["tool_use_id"]]["result"] = text_of(b.get("content"))
            if order:
                yield path, order


def relevant(r):
    s = json.dumps(r["input"]) + r["tool"]
    if r["tool"] == "Bash":
        return bool(re.search(r"\bgh\b|push", s))
    return r["tool"].startswith("mcp__") and "github" in r["tool"].lower()


def redact(s):
    def held(t):
        return "%d chars%s" % (len(t), ", MARKED" if TOKEN in t else "")
    s = re.sub(r"(<<-?\s*['\"]?(\w+)['\"]?[^\n]*\n)(.*?)(\n\s*\2(?=\n|\)|$))",
               lambda m: m.group(1) + "<heredoc %s>" % held(m.group(3)) + m.group(4), s, flags=re.S)
    s = re.sub(r"'([^']{50,})'", lambda m: "'<%s>'" % held(m.group(1)), s)
    s = re.sub(r'"([^"]{80,})"', lambda m: '"<%s>"' % held(m.group(1)), s)
    s = re.sub(r"(/home/|/Users/|\\Users\\)[^/\\\s'\"]+", r"\1<me>", s)
    return s[:900] + (" …[cut]" if len(s) > 900 else "")


def reason(result):
    for pat in ("could not be read", "comes from stdin", "could not resolve", "no agent marker",
                "APPROVE", "denylist", "account name", "hostname"):
        if pat in result:
            return pat
    return "other"


def blocks(roots):
    n, by = 0, collections.Counter()
    for path, order in calls(roots):
        rel = [r for r in order if relevant(r)]
        for i, r in enumerate(rel):
            if not r["result"] or MARK not in r["result"][:400]:
                continue
            n += 1
            why = reason(r["result"])
            by[why] += 1
            cmd = r["input"].get("command") or json.dumps(r["input"])
            print("\n===== BLOCK %d  %s  %s  reason: %s  cwd: %s" % (n, r["ts"], r["tool"], why, redact(r["cwd"])))
            print(redact(cmd))
            for ln in r["result"].splitlines():
                if ln.startswith("  "):
                    print("   file:", redact(ln.strip()))
            for q in rel[i + 1:i + 3]:
                ok = "blocked" if q["result"] and MARK in q["result"][:400] else "went through"
                qc = q["input"].get("command") or json.dumps(q["input"])
                print("   --- next (%s, marker in text: %s): %s" % (ok, TOKEN in qc, redact(qc)[:350].replace("\n", "\n       ")))
    print("\nTOTAL blocks: %d" % n, dict(by))


def verdict(hook, r):
    ev = json.dumps({"tool_name": r["tool"], "tool_input": r["input"], "cwd": r["cwd"]})
    try:
        p = subprocess.run(["bash", hook], input=ev, capture_output=True, text=True, timeout=60)
    except (subprocess.TimeoutExpired, OSError, ValueError) as e:
        return "error:" + type(e).__name__, ""
    return ("blocked" if p.returncode == 2 else "allowed"), p.stderr


def diff(old, new, roots):
    uniq = {}
    total = 0
    for path, order in calls(roots):
        for r in order:
            if relevant(r):
                total += 1
                uniq.setdefault((r["tool"], json.dumps(r["input"], sort_keys=True), r["cwd"]), r)
    rs = list(uniq.values())
    with cf.ThreadPoolExecutor(os.cpu_count() or 4) as ex:
        a = list(ex.map(lambda r: verdict(old, r), rs))
        b = list(ex.map(lambda r: verdict(new, r), rs))
    c = collections.Counter((x[0], y[0]) for x, y in zip(a, b))
    print("calls read: %d, distinct: %d" % (total, len(rs)))
    for k, v in sorted(c.items()):
        print("  old %s -> new %s: %d" % (k[0], k[1], v))
    for r, x, y in zip(rs, a, b):
        if x[0] != y[0]:
            cmd = r["input"].get("command") or json.dumps(r["input"])
            print("\n===== CHANGED %s -> %s  %s  %s  marker in text: %s" % (x[0], y[0], r["ts"], r["tool"], TOKEN in cmd))
            print("   new says:", redact((y[1] or x[1])[:260]).replace("\n", " "))
            print(redact(cmd))


if sys.argv[1] == "blocks":
    blocks(sys.argv[2:])
else:
    diff(sys.argv[2], sys.argv[3], sys.argv[4:])
