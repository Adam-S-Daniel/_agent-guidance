"""Write the trimmed-guidance test's fixed arm schedule.

Usage: python3 make_schedule.py --start YYYY-MM-DD --seed N [--days 21] > schedule.json

Laptop sessions share one user-memory file, so the laptop arm is chosen by
day (US Eastern): a balanced random list fixed before day one. Cloud sessions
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
arms = ["trimmed"] * (a.days // 2) + ["full"] * (a.days - a.days // 2)
random.Random(a.seed).shuffle(arms)
print(json.dumps({
    "start": start.isoformat(),
    "end": (start + dt.timedelta(days=a.days - 1)).isoformat(),
    "timezone": "America/New_York",
    "seed": a.seed,
    "laptop_arms": arms,
    "cloud_trimmed_share": 0.5,
    "trimmed_payload": "experiments/trimmed-guidance/base-trimmed.md",
}, indent=2))
