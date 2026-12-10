"""R04 - replacement / writeback / refill (testplan section 8).

Each episode picks 10-14 lines that share one L1 set and one L2 set
(stride 0x8000, more lines than the 4 L1 ways and 8 L2 ways), seeds a unique
value in every word, and runs seeded traffic from both cores with random
byte masks. Core 0 writes only even words and core 1 only odd words, so the
lines migrate between cores (shared, owned, dirty victims) while the model
stays exact. AXI AW/W/B and R are randomly stalled.

Checks:
* every CPU response matches the model (Scheduler), SWMR at stable cycles;
* every AXI writeback carries, per word, the latest value accepted before
  its AW handshake or one accepted while it was in flight;
* after the episode drains, a word whose line was written back after its
  last write must equal the model in backing memory (write-back data is not
  lost through L1 PutM, owner recovery or L2 eviction);
* no burst crosses a 4 KiB boundary (Axi4BackingMemoryAgent).

Evidence: L1 victims by state (replacement commits), back-invalidations,
AXI writebacks, writebacks of lines last written in L1 (owner recovery).
"""

import json
import os
import random
from collections import Counter
from pathlib import Path

import pytest
from toffee_test import case

from concurrency_common import Scheduler, WordModel, seeds

REPORT = Path(os.environ.get(
    "R04_REPORT_DIR", "reports/full_system/concurrency_closure/r04"))
L2_STRIDE = 0x8000


def _episodes():
    return int(os.environ.get("R04_EPISODES", "12"))


@pytest.mark.parametrize("seed", seeds("R04", 4, 0x5A04))
@case
async def test_r04_replacement_refill(full_system_env, seed):
    rng = random.Random(seed)
    env = await full_system_env(seed=seed, axi_options={
        "latency": 2 + rng.randrange(16),
        "latency_jitter": 10,
        "jitter_seed": seed,
        "ar_stall_period": 2 + rng.randrange(6),
        "aw_stall_period": 2 + rng.randrange(6),
        "w_stall_period": 2 + rng.randrange(5),
        "r_valid_gap_period": rng.choice((0, 2, 3)),
    })
    env.trace_scenario_id = "R04_REPLACEMENT_REFILL"
    model = WordModel()
    sched = Scheduler(env, rng, model, ready_prob=rng.choice((0.5, 0.8, 1.0)))
    stats = Counter()
    used_sets = set()
    checked_wb = 0
    written_index = {}

    for episode in range(_episodes()):
        while True:
            l2_set = rng.randrange(512)
            if l2_set not in used_sets:
                used_sets.add(l2_set)
                break
        base = 0x0100_0000 + l2_set * 64
        if episode == 0:
            base = 0x0000_0FC0 + L2_STRIDE  # line ending at a 4 KiB boundary
        count = 10 + rng.randrange(5)
        tags = rng.sample(range(1, 1 << 10), count)
        lines = [base + tag * L2_STRIDE for tag in tags]
        if episode == 0:
            lines.append(0x0000_1000 + L2_STRIDE)  # first line of the next page
        for line in lines:
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
        wb_mark = len(env.axi.write_completions)
        ev_mark = len(sched.l1_events)

        hot = rng.sample(lines, min(len(lines), 6))
        for _ in range(80 + rng.randrange(80)):
            core = rng.randrange(2)
            line = rng.choice(hot if rng.random() < 0.6 else lines)
            word = 2 * rng.randrange(4) + core
            if rng.random() < 0.5:
                sched.enqueue(core, line + 8 * word, write=True, data=rng.getrandbits(64),
                              mask=rng.choice((0xFF, 1 << rng.randrange(8),
                                               rng.getrandbits(8) | 1)))
            else:
                sched.enqueue(core, line + 8 * word)
            for _ in range(rng.randrange(4)):
                await sched.step()
        await sched.drain(limit=20000)

        # Flush: 32 fresh lines per touched L2 set (reads from both cores)
        # displace the episode lines from L1 and, mostly, from L2.
        flush_mark = env.axi.cycle
        flush = []
        for set_base in sorted({line % L2_STRIDE for line in lines}):
            flush += [set_base + tag * L2_STRIDE
                      for tag in rng.sample([t for t in range(1, 1 << 10)
                                             if set_base + t * L2_STRIDE not in lines], 32)]
        for index, line in enumerate(flush):
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
            sched.enqueue(index % 2, line + 8 * rng.randrange(8), tag="flush")
        await sched.drain(limit=20000)

        # Every writeback word is a value the word really held, never older
        # than what an earlier writeback already put in memory.
        for wid, addr, done_cycle in env.axi.write_completions[wb_mark:]:
            if addr not in lines:
                continue
            burst = [b for b in env.axi.write_beats if b[0] == wid and b[4] <= done_cycle]
            burst = burst[-8:]
            assert [b[1] for b in burst] == list(range(8)), (hex(addr), burst)
            for _, beat, data, strobe, _ in burst:
                word = addr + 8 * beat
                values = [v for _, v in model.history[word]]
                if strobe != 0xFF or data not in values:
                    raise AssertionError(
                        f"writeback {word:#x} data {data:#018x} strobe {strobe:#x} was never "
                        f"held by the word: {[hex(v) for v in values]}")
                index = len(values) - 1 - values[::-1].index(data)
                if index < written_index.get(word, 0):
                    raise AssertionError(
                        f"writeback {word:#x} regressed to an older value {data:#018x}")
                written_index[word] = index
                checked_wb += 1
            stats["axi_writebacks"] += 1
            if len(model.history[addr]) > 1 or any(
                    len(model.history[addr + 8 * b]) > 1 for b in range(8)):
                stats["writeback_of_cpu_written_line"] += 1

        # A line evicted from L2 during the flush (no CPU writes happen then)
        # must leave its latest data in backing memory: no write-back data is
        # lost through PutM, owner recovery or eviction. A line the flush did
        # not displace is read back through the CPU instead.
        for line in lines:
            if any(c >= flush_mark and a == line for c, a in sched.victim_trace):
                for word in range(8):
                    addr = line + 8 * word
                    if env.axi.read_word(addr) != model.read(addr):
                        raise AssertionError(
                            f"backing memory {addr:#x}={env.axi.read_word(addr):#018x} "
                            f"!= model {model.read(addr):#018x} after eviction")
                    stats["memory_words_checked"] += 1
            else:
                for word in range(8):
                    sched.enqueue(word % 2, line + 8 * word, tag="resident_readback")
                stats["lines_resident_after_flush"] += 1
        await sched.drain(limit=20000)

        # Evidence from L1 commits: victims by prior state, back-invalidations.
        prior = {}
        for core, line, new, snoop, _ in sched.l1_events[ev_mark:]:
            if line in lines:
                old = prior.get((core, line), 0)
                if new == 0 and not snoop and old:
                    stats[f"l1_victim_{'ISEM'[old]}"] += 1
                if new == 0 and snoop and old:
                    stats[f"snoop_invalidate_{'ISEM'[old]}"] += 1
                prior[(core, line)] = new
        stats["episodes"] += 1

    assert stats["axi_writebacks"] > 0, stats
    REPORT.mkdir(parents=True, exist_ok=True)
    (REPORT / f"seed_{seed:#x}.json").write_text(json.dumps({
        "scenario": "R04/S04", "seed": seed, "evidence": dict(sorted(stats.items())),
        "writeback_words_checked": checked_wb, "swmr_checks": sched.swmr_checks,
        "axi_stalls": dict(env.axi.stalls), **sched.summary(),
    }, indent=2) + "\n")
