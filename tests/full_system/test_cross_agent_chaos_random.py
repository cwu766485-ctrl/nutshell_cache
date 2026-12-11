"""R05 - cross-agent chaos (testplan section 9).

Each episode overlaps all four external roles for real:

* both CPU cores run seeded cache traffic (private lines, cold misses and
  word-partitioned shared lines that force snoops), interleaved with MMIO
  reads/writes to per-core MMIO words (single-outstanding MMIO slave with
  request/response stalls);
* AXI R is held for part of the episode to build four outstanding refills;
  AR/AW/W stalls and R gaps are seeded;
* an APB task concurrently reads the CSR window (and probes writes and
  unmapped reads, which must return PSLVERR); counters must never decrease,
  the error status must stay zero.

Cross evidence is credited only for a real time overlap, using the AXI agent
cycle as the common clock: an APB access whose window contains a cycle with
four active Directory contexts, four refill MSHRs, a writeback in flight or
an active snoop; an MMIO request outstanding while four MSHRs are busy.
Every CPU and MMIO response is checked (Scheduler, SWMR at stable cycles).

MMIO is issued regardless of same-core cache traffic in flight; the
BUG-R05-001 regression (MMIO response aliasing a same-core cache response,
fixed in CpuMmioRouter) is covered by the two directed tests at the end.
"""

import asyncio
import json
import os
import random
from collections import Counter
from pathlib import Path

import pytest
from toffee import ClockCycles
from toffee_test import case

from concurrency_common import Scheduler, WordModel, pick_lines, popcount, seeds

REPORT = Path(os.environ.get(
    "R05_REPORT_DIR", "reports/full_system/concurrency_closure/r05"))
MAPPED = (0x00, 0x04, 0x08, 0x0C, 0x10, 0x14, 0x18)
COUNTERS = (0x00, 0x04, 0x08, 0x0C, 0x14, 0x18)


def _episodes():
    return int(os.environ.get("R05_EPISODES", "20"))


@pytest.mark.parametrize("seed", seeds("R05", 4, 0x5A05))
@case
async def test_r05_cross_agent_chaos(full_system_env, seed):
    rng = random.Random(seed)
    env = await full_system_env(seed=seed, axi_options={
        "latency": 4 + rng.randrange(20),
        "latency_jitter": 16,
        "jitter_seed": seed,
        "ar_stall_period": 2 + rng.randrange(6),
        "aw_stall_period": 2 + rng.randrange(6),
        "w_stall_period": 2 + rng.randrange(5),
        "r_valid_gap_period": rng.choice((0, 2, 3)),
        "read_reorder_window": 1 + rng.randrange(4),
    }, mmio_options={
        "request_stall_period": 2 + rng.randrange(4),
        "response_delay": rng.randrange(40),
        "response_stall_period": 2 + rng.randrange(4),
    })
    env.trace_scenario_id = "R05_CROSS_AGENT_CHAOS"
    model = WordModel()
    sched = Scheduler(env, rng, model, ready_prob=rng.choice((0.5, 0.8, 1.0)))
    sched.record_timeline = True
    used = set()
    stats = Counter()
    apb_log = []

    mmio_words = {core: [0x3000_1000 + core * 0x100 + 8 * k for k in range(4)]
                  for core in (0, 1)}
    mmio_model = {}
    for core in (0, 1):
        for addr in mmio_words[core]:
            value = rng.getrandbits(64)
            env.mmio.words[addr] = value
            mmio_model[addr] = value
    pools = {core: pick_lines(rng, used, 8, base=0x0200_0000 + core * 0x0100_0000)
             for core in (0, 1)}
    shared = pick_lines(rng, used, 4, base=0x0600_0000)
    # Same-L2-set conflict lines (stride 0x8000, > 8 ways) force dirty L2
    # victims, i.e. AXI writebacks, under the rest of the traffic.
    conflict_base = 0x0C00_0000 + 0x40 * rng.randrange(512)
    conflict = {core: [conflict_base + 0x8000 * (2 * k + core) for k in range(7)]
                for core in (0, 1)}
    used.update(conflict[0] + conflict[1])
    for line in pools[0] + pools[1] + shared + conflict[0] + conflict[1]:
        for word in range(8):
            model.seed(env, line + 8 * word, rng.getrandbits(64))

    def cache_op(core):
        kind = rng.random()
        if kind < 0.15:
            line = pick_lines(rng, used, 1, base=0x0800_0000 + core * 0x0400_0000)[0]
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
            word = rng.randrange(8)
        elif kind < 0.35:
            line, word = rng.choice(conflict[core]), rng.randrange(8)
            sched.enqueue(core, line + 8 * word, write=True, data=rng.getrandbits(64),
                          mask=rng.getrandbits(8) | 1)
            return
        elif kind < 0.55:
            line, word = rng.choice(shared), 2 * rng.randrange(4) + core
        else:
            line, word = rng.choice(pools[core]), rng.randrange(8)
        if rng.random() < 0.4:
            sched.enqueue(core, line + 8 * word, write=True, data=rng.getrandbits(64),
                          mask=rng.getrandbits(8) | 1)
        else:
            sched.enqueue(core, line + 8 * word)

    async def mmio_op(core):
        stats["mmio_ops"] += 1
        if sched.outstanding[core] or sched.queue[core] or sched.offer[core]:
            stats["mmio_behind_same_core_cache"] += 1
        addr = rng.choice(mmio_words[core])
        if rng.random() < 0.5:
            data, mask = rng.getrandbits(64), rng.getrandbits(8) | 1
            value = mmio_model[addr]
            for lane in range(8):
                if (mask >> lane) & 1:
                    value = (value & ~(0xFF << (8 * lane))) | (data & (0xFF << (8 * lane)))
            mmio_model[addr] = value
            sched.enqueue(core, addr, write=True, data=data, mask=mask,
                          mmio_expect=0, tag="mmio")
        else:
            sched.enqueue(core, addr, mmio_expect=mmio_model[addr], tag="mmio")

    async def apb_task(stop):
        last = {}
        while not stop.is_set():
            for _ in range(rng.randrange(6)):
                await ClockCycles(env.dut, 1)
            choice = rng.random()
            if choice < 0.8:
                addr, write = rng.choice(MAPPED), False
            elif choice < 0.9:
                addr, write = rng.choice(MAPPED), True
            else:
                addr, write = rng.choice((0x1C, 0x40, 0xFC, 0x1000)), False
            start = env.axi.cycle
            result = await env.apb.access(addr, write=write, data=rng.getrandbits(32))
            end = env.axi.cycle
            expect_err = write or addr not in MAPPED
            if result["slverr"] != int(expect_err):
                raise AssertionError(f"APB {addr:#x} write={write} slverr={result['slverr']}")
            if not expect_err:
                if addr in COUNTERS:
                    if result["rdata"] < last.get(addr, 0):
                        raise AssertionError(f"APB counter {addr:#x} decreased")
                    last[addr] = result["rdata"]
                if addr == 0x10 and result["rdata"] != 0:
                    raise AssertionError(f"error status {result['rdata']:#x} under legal traffic")
            apb_log.append((start, end, addr, write))

    for episode in range(_episodes()):
        stop = asyncio.Event()
        task = asyncio.create_task(apb_task(stop))
        hold = rng.random() < 0.5
        if hold:
            env.axi.hold_reads = True
            for core in (0, 1):
                for line in pick_lines(rng, used, 2, base=0x0A00_0000 + core * 0x0200_0000):
                    for word in range(8):
                        model.seed(env, line + 8 * word, rng.getrandbits(64))
                    sched.enqueue(core, line + 8 * rng.randrange(8), tag="cold")
        for _ in range(30 + rng.randrange(40)):
            core = rng.randrange(2)
            if rng.random() < 0.2:
                await mmio_op(core)
            else:
                cache_op(core)
            for _ in range(rng.randrange(5)):
                await sched.step()
            if hold and rng.random() < 0.08:
                env.axi.hold_reads = False
        env.axi.hold_reads = False
        await sched.drain(limit=20000)
        stop.set()
        await task
        stats["episodes"] += 1

    # Overlap evidence on the AXI-cycle timeline.
    timeline = sched.timeline
    for start, end, addr, write in apb_log:
        window = [timeline[c] for c in range(start, end + 1) if c in timeline]
        stats["apb_accesses"] += 1
        for flag, test in (("ctx4", lambda t: t["ctx"] == 4),
                           ("mshr4", lambda t: t["mshr"] == 4),
                           ("writeback", lambda t: t["axi_wr"] > 0),
                           ("snoop", lambda t: t["snoop"]),
                           ("refill", lambda t: t["axi_rd"] > 0),
                           ("mmio", lambda t: t["mmio"] > 0)):
            if any(test(t) for t in window):
                stats[f"apb_x_{flag}"] += 1
        if any(t["axi_wr"] > 0 and t["axi_rd"] > 0 and t["snoop"] for t in window):
            stats["apb_x_writeback_refill_snoop"] += 1
    for t in timeline.values():
        if t["mmio"] > 0 and t["mshr"] == 4:
            stats["cycles_mmio_x_mshr4"] += 1
        if t["mmio"] > 0 and t["axi_wr"] > 0:
            stats["cycles_mmio_x_writeback"] += 1
        if t["mmio"] > 0 and t["snoop"]:
            stats["cycles_mmio_x_snoop"] += 1
    stats["mmio_completions"] = len(env.mmio.completions)

    assert stats["apb_x_refill"] > 0 and stats["mmio_completions"] > 0, stats
    REPORT.mkdir(parents=True, exist_ok=True)
    (REPORT / f"seed_{seed:#x}.json").write_text(json.dumps({
        "scenario": "R05/S05", "seed": seed, "evidence": dict(sorted(stats.items())),
        "swmr_checks": sched.swmr_checks, "mmio_stalls": dict(env.mmio.stalls),
        **{k: v for k, v in sched.summary().items() if k != "joint_occupancy"},
    }, indent=2) + "\n")


async def _same_core_mmio_case(full_system_env, seed, hold_response):
    """BUG-R05-001 regression: a same-core cache read miss is in flight
    (optionally with its response held by CPU backpressure) when an MMIO read
    is offered on the same core. Both responses must carry their own data,
    each exactly once, and a visible response must never change or drop."""
    env = await full_system_env(seed=seed, axi_options={"latency": 4},
                                mmio_options={"request_stall_period": 1000,
                                              "response_delay": 60,
                                              "response_stall_period": 1000})
    model = WordModel()
    sched = Scheduler(env, random.Random(seed), model, ready_prob=1.0)
    line = 0x0123_4000
    for word in range(8):
        model.seed(env, line + 8 * word, 0xCAC0_0000_0000_0000 | word)
    env.mmio.words[0x3000_1100] = 0x4D4D_494F_0000_0001
    env.axi.hold_reads = not hold_response
    if hold_response:
        sched.ready_prob = 0.0
    cache = sched.enqueue(1, line + 8)
    await sched.run_until(lambda: cache["accepted_at"] is not None, 100, "cache accept")
    if hold_response:
        await sched.run_until(lambda: 1 in sched.held, 500, "cache response held")
    mmio = sched.enqueue(1, 0x3000_1100, mmio_expect=0x4D4D_494F_0000_0001, tag="mmio")
    for _ in range(40):
        await sched.step()
    if hold_response:
        # MMIO must wait behind the visible cache response.
        assert mmio["accepted_at"] is None, "MMIO accepted under a held cache response"
        sched.ready_prob = 1.0
    else:
        assert mmio["accepted_at"] is not None
    env.axi.hold_reads = False
    await sched.drain(limit=2000)
    await ClockCycles(env.dut, 2)  # let the MMIO agent record the last handshake
    assert int(env.dut.cpu_resp_valid.value) == 0, "extra response after drain"
    assert cache["rdata"] == 0xCAC0_0000_0000_0001
    assert mmio["rdata"] == 0x4D4D_494F_0000_0001
    assert len(env.mmio.completions) == 1
    assert sched.completed == 2


@case
async def test_r05_mmio_behind_same_core_pending_miss(full_system_env):
    await _same_core_mmio_case(full_system_env, 0x5A05B001, hold_response=False)


@case
async def test_r05_mmio_behind_same_core_held_response(full_system_env):
    await _same_core_mmio_case(full_system_env, 0x5A05B002, hold_response=True)


async def _mmio_under_mshr4_case(full_system_env, seed, mmio_core, mmio_write, order):
    """R05.02 directed template: build four busy refill MSHRs (two held cold
    reads per core) around an MMIO request and record the cycles on which
    the MMIO request is outstanding while all four MSHRs are busy.

    ``order="mmio_last"``: all four misses first, then the MMIO offer.
    ``order="mmio_between"``: the MMIO core's two misses, then the MMIO
    offer, then (once it is accepted) the peer core's two misses.
    ``order="mmio_after_one"``: as above with one miss on the MMIO core.
    Every response is still checked and the system must drain cleanly."""
    rng = random.Random(seed)
    env = await full_system_env(seed=seed, axi_options={"latency": 4},
                                mmio_options={"response_delay": 120})
    model = WordModel()
    sched = Scheduler(env, rng, model, ready_prob=1.0)
    sched.record_timeline = True
    await sched.drain()
    env.axi.hold_reads = True
    used = set()

    def cold(core, count=2):
        for line in pick_lines(rng, used, count, base=0x0A00_0000 + core * 0x0200_0000):
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
            sched.enqueue(core, line + 8 * rng.randrange(8), tag="cold")

    def offer_mmio():
        addr = 0x3000_1000 + 0x100 * mmio_core + 8 * rng.randrange(4)
        env.mmio.words[addr] = value = rng.getrandbits(64)
        if mmio_write:
            return sched.enqueue(mmio_core, addr, write=True, data=rng.getrandbits(64),
                                 mask=0xFF, mmio_expect=0, tag="mmio")
        return sched.enqueue(mmio_core, addr, mmio_expect=value, tag="mmio")

    peer = 1 - mmio_core
    if order == "mmio_last":
        cold(mmio_core)
        cold(peer)
        await sched.run_until(
            lambda: popcount(env.dut.monitor_mem_mshr_valid) == 4, 600, "four refill MSHRs")
        mmio = offer_mmio()
    else:
        own = 2 if order == "mmio_between" else 1
        cold(mmio_core, own)
        await sched.run_until(
            lambda: popcount(env.dut.monitor_mem_mshr_valid) == own, 600, "own refill MSHRs")
        mmio = offer_mmio()
        for _ in range(40):
            await sched.step()
            if mmio["accepted_at"] is not None:
                break
        cold(peer)
    for _ in range(80):
        await sched.step()
    accepted = mmio["accepted_at"] is not None
    peak_mshr = max(t["mshr"] for t in sched.timeline.values())
    peak_mshr_with_mmio = max([t["mshr"] for t in sched.timeline.values() if t["mmio"] > 0],
                              default=None)
    env.axi.hold_reads = False
    await sched.drain(limit=4000)
    await ClockCycles(env.dut, 2)
    cross = sum(1 for t in sched.timeline.values() if t["mmio"] > 0 and t["mshr"] == 4)
    assert mmio["responded_at"] is not None and len(env.mmio.completions) == 1
    assert sched.completed == len(sched.completions) and int(env.dut.cpu_resp_valid.value) == 0
    result = {"scenario": "R05.02 directed", "seed": seed, "order": order,
              "mmio_core": mmio_core, "mmio_write": mmio_write,
              "mmio_accepted_before_release": accepted, "peak_mshr": peak_mshr,
              "peak_mshr_while_mmio_outstanding": peak_mshr_with_mmio,
              "cycles_mmio_x_mshr4": cross}
    REPORT.mkdir(parents=True, exist_ok=True)
    (REPORT / f"directed_mshr4_{order}_core{mmio_core}_{'wr' if mmio_write else 'rd'}.json"
     ).write_text(json.dumps(result, indent=2) + "\n")
    return result


@pytest.mark.parametrize("order", ["mmio_last", "mmio_between", "mmio_after_one"])
@pytest.mark.parametrize("mmio_core,mmio_write", [(0, False), (1, False), (0, True), (1, True)])
@case
async def test_r05_mmio_under_four_busy_mshrs(full_system_env, order, mmio_core, mmio_write):
    seed = (0x5A05C000 + 4 * ("mmio_last", "mmio_between", "mmio_after_one").index(order)
            + 2 * mmio_core + int(mmio_write))
    result = await _mmio_under_mshr4_case(full_system_env, seed, mmio_core, mmio_write, order)
    print("R05.02", result)
