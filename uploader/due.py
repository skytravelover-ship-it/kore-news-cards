#!/usr/bin/env python3
"""지금 게시하거나 2시간 보고할 것이 있는지만 본다 (토큰 없이, 파일만 읽음).
ticker 워크플로가 5분마다 부르고, 'yes' 면 게시 워크플로를 깨운다."""
import json
from datetime import datetime, timedelta, timezone
from pathlib import Path

from news_publish import GUARD, MAX_LATE_HOURS, guard_reason, jload, key, when

HERE = Path(__file__).resolve().parent
now = datetime.now(timezone.utc)
accounts = jload(HERE / "accounts.json")
state = jload(HERE / "state.json", {})
attempts = jload(HERE / "attempts.json", {})
why = []
for it in jload(HERE / "queue.json", []):
    if key(it) in state or key(it) in attempts:
        continue
    t = when(it, accounts)
    if t <= now and now - t <= timedelta(hours=MAX_LATE_HOURS) and not guard_reason(it["lang"], jload(GUARD, {}), state, now):
        why.append(f"게시 {key(it)}")
idx = jload(HERE.parent / "insights" / "post_reports" / "index.json", {})
for k, v in state.items():
    if k.split("/")[-1] in ("carousel", "reel", "story") and k not in idx and v.get("published_at"):
        age = now - datetime.fromisoformat(v["published_at"])
        if timedelta(hours=2) <= age <= timedelta(hours=48):
            why.append(f"2시간 보고 {k}")
print("yes" if why else "no")
for w in why:
    print(" ", w)
