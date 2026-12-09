"""R02 - non-blocking mix and ordering (testplan section 6).

Per seed, each core warms a private pool of resident lines. Each episode then
holds AXI R, starts a long primary miss on a focus core (read, or a write
miss), and offers a seeded template behind it:

* A: resident hits (reads, writes, store-then-load of one word, a hit in the
  primary's L1 set) - hit-under-miss and pending-store ordering;
* B: a second cold miss in another L1 set, then a third cold miss - the
  secondary path and the two-miss limit;
* C: another word of the primary's line - same-line requests must not use
  the hit-under-miss path.

The other core runs background traffic on its own pool. R is held for a
random window, then released; everything drains. Checks: every response
exactly once with model data (program order per core, so a load after a
store returns the stored bytes), response stability under random
backpressure, at most two CPU-outstanding misses per core, legal traffic
never raises an error. Evidence: hits answered while a primary miss was
outstanding, secondary misses accepted, third-miss offers held back, early
restart (response retired before the refill's last R beat) per word index,
and transaction-ID wrap.
"""

import json
import os
import random
from collections import Counter
from pathlib import Path

import pytest
from toffee_test import case

from concurrency_common import Scheduler, WordModel, pick_lines, seeds

REPORT = Path(os.environ.get(
    "R02_REPORT_DIR", "reports/full_system/concurrency_closure/r02"))
POOL_LINES = 12


def _episodes():
    return int(os.environ.get("R02_EPISODES", "20"))


@pytest.mark.parametrize("seed", seeds("R02", 4, 0x5A02))
@case
async def test_r02_nonblocking_mix(full_system_env, seed):
    rng = random.Random(seed)
    env = await full_system_env(seed=seed, axi_options={
        "latency": 4 + rng.randrange(20),
        "latency_jitter": 20,
        "jitter_seed": seed,
        "ar_stall_period": 2 + rng.randrange(6),
        "r_valid_gap_period": rng.choice((0, 2, 3)),
        "read_reorder_window": 1 + rng.randrange(4),
    })
    env.trace_scenario_id = "R02_NONBLOCKING_MIX"
    model = WordModel()
    sched = Scheduler(env, rng, model, ready_prob=rng.choice((0.4, 0.7, 1.0)))
    used = set()

    pools = {}
    for core in (0, 1):
        pools[core] = pick_lines(rng, used, POOL_LINES, base=0x0200_0000 + core * 0x0100_0000)
        for line in pools[core]:
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
            sched.enqueue(core, line + 8 * rng.randrange(8))
            if rng.random() < 0.5:
                sched.enqueue(core, line + 8 * rng.randrange(8), write=True,
                              data=rng.getrandbits(64), mask=rng.getrandbits(8) | 1)
    await sched.drain()

    stats = Counter()
    early = Counter()
    templates = Counter()

    def cold(core, *, same_set_as=None):
        if same_set_as is not None:
            # Same L1 set as a resident line, different tag (stride 0x2000).
            while True:
                line = same_set_as + 0x2000 * (1 + rng.randrange(1 << 10))
                if line not in used:
                    used.add(line)
                    break
        else:
            avoid = {(x >> 6) & 0x7F for x in pools[core]}
            line = pick_lines(rng, used, 1, base=0x0800_0000 + core * 0x0400_0000,
                              avoid_l1_sets=avoid)[0]
        for word in range(8):
            model.seed(env, line + 8 * word, rng.getrandbits(64))
        return line

    def resident_op(core, *, line=None, write=None):
        line = line if line is not None else rng.choice(pools[core])
        addr = line + 8 * rng.randrange(8)
        if write is None:
            write = rng.random() < 0.3
        if write:
            return sched.enqueue(core, addr, write=True, data=rng.getrandbits(64),
                                 mask=rng.getrandbits(8) | (1 << rng.randrange(8)),
                                 tag="hit")
        return sched.enqueue(core, addr, tag="hit")

    for episode in range(_episodes()):
        focus = rng.randrange(2)
        other = 1 - focus
        template = rng.choice("AABC")
        templates[template] += 1
        hit_set_line = rng.choice(pools[focus])
        primary_line = cold(focus, same_set_as=hit_set_line
                            if template == "A" and rng.random() < 0.3 else None)
        primary_write = template != "C" and rng.random() < 0.2
        word = rng.randrange(8)
        env.axi.hold_reads = True
        primary = sched.enqueue(focus, primary_line + 8 * word, tag="miss",
                                write=primary_write, data=rng.getrandbits(64),
                                mask=rng.getrandbits(8) | 1)
        followers = []
        if template == "A":
            for _ in range(1 + rng.randrange(6)):
                if rng.random() < 0.2:
                    # Store then load the same word: the load must see it.
                    line = rng.choice(pools[focus])
                    addr = line + 8 * rng.randrange(8)
                    followers.append(sched.enqueue(
                        focus, addr, write=True, data=rng.getrandbits(64),
                        mask=rng.getrandbits(8) | 1, tag="hit"))
                    followers.append(sched.enqueue(focus, addr, tag="hit"))
                elif rng.random() < 0.2:
                    followers.append(resident_op(focus, line=hit_set_line, write=False))
                else:
                    followers.append(resident_op(focus))
        elif template == "B":
            second = sched.enqueue(focus, cold(focus) + 8 * rng.randrange(8), tag="miss")
            followers.append(second)
            if rng.random() < 0.7:
                followers.append(sched.enqueue(
                    focus, cold(focus) + 8 * rng.randrange(8), tag="third"))
            for _ in range(rng.randrange(3)):
                followers.append(resident_op(focus, write=False))
        else:
            other_word = (word + 1 + rng.randrange(7)) % 8
            followers.append(sched.enqueue(focus, primary_line + 8 * other_word,
                                           tag="same_line"))
        for _ in range(rng.randrange(4)):
            if rng.random() < 0.2:
                sched.enqueue(other, cold(other) + 8 * rng.randrange(8), tag="bg_miss")
            else:
                resident_op(other)

        hold = 10 + rng.randrange(50)
        for _ in range(hold):
            await sched.step()
            misses = [r for r in sched.outstanding[focus]
                      if r["tag"] in ("miss", "third")]
            if len(misses) > 2:
                raise AssertionError(f"three CPU-outstanding misses on core{focus}")
            if len(misses) == 2:
                stats["two_misses_outstanding_cycles"] += 1
        env.axi.hold_reads = False
        await sched.drain()

        # Evidence from the retired requests of this episode.
        if primary["accepted_at"] is None:
            raise AssertionError("primary miss never accepted")
        for req in followers:
            if req["tag"] == "hit" and not req["write"] and \
                    req["accepted_at"] > primary["accepted_at"] and \
                    req["responded_at"] < primary["responded_at"]:
                stats["hit_answered_under_miss"] += 1
            if req["tag"] == "miss" and req["accepted_at"] < primary["responded_at"]:
                stats["secondary_accepted_before_primary_done"] += 1
            if req["tag"] == "third":
                stats["third_offered"] += 1
            if req["tag"] == "same_line" and req["responded_at"] < primary["responded_at"]:
                stats["same_line_answered_before_primary"] += 1
        if not primary_write:
            commit = sched.l1_commit_after(focus, primary_line, primary["accepted_at"])
            if commit is None:
                raise AssertionError(f"no L1 commit observed for {primary_line:#x}")
            # Early restart: the CPU handshake happened before the L1 line
            # (all eight beats + metadata) committed.
            if primary["responded_at"] < commit:
                early[f"w{word}"] += 1
            else:
                early[f"late_w{word}"] += 1
        if primary_write:
            stats["write_miss_primary"] += 1

    assert stats["hit_answered_under_miss"] > 0, stats
    REPORT.mkdir(parents=True, exist_ok=True)
    (REPORT / f"seed_{seed:#x}.json").write_text(json.dumps({
        "scenario": "R02/S02", "seed": seed, "templates": dict(templates),
        "evidence": dict(stats), "early_restart_by_word": dict(sorted(early.items())),
        **sched.summary(),
    }, indent=2) + "\n")
