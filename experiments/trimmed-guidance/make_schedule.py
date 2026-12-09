"""Write the trimmed-guidance test's fixed arm schedule.

Usage: python3 make_schedule.py --start YYYY-MM-DD --seed N [--days 21] > schedule.json

Laptop sessions share one user-memory file, so the laptop arm is chosen by
day (US Eastern): a random list fixed before day one, balanced within each
week. Cloud sessions
pick their arm per session with cloud_trimmed_share. Deterministic for a seed.
"""
import argparse
import datetime as dt
import json
import random

p = argparse.ArgumentParser()
p.add_argument("--start", required=True)
p.add_argument("--seed", type=int, required=True)
p.add_argument("--days", type=int, default=21)
a = p.parse_args()
start = dt.date.fromisoformat(a.start)
# Blocked by week, so a quiet stretch (holidays) cannot fall on one arm: each
# 7-day block gets 3 or 4 trimmed days (alternating, 3 first), shuffled inside.
rng = random.Random(a.seed)
arms = []
for b, i in enumerate(range(0, a.days, 7)):
    n = min(7, a.days - i)
    k = min(n, (3 if b % 2 == 0 else 4) if n == 7 else n // 2)
    block = ["trimmed"] * k + ["full"] * (n - k)
    rng.shuffle(block)
    arms += block
print(json.dumps({
    "start": start.isoformat(),
    "end": (start + dt.timedelta(days=a.days - 1)).isoformat(),
    "timezone": "America/New_York",
    "seed": a.seed,
    "laptop_arms": arms,
    "cloud_trimmed_share": 0.5,
    "trimmed_payload": "experiments/trimmed-guidance/base-trimmed.md",
}, indent=2))
