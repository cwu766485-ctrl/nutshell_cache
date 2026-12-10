"""R06 - error injection, reset and recovery under concurrency (testplan 10).

One DUT instance lives through many epochs. Each epoch drives seeded legal
background traffic, steers the system into one target phase, confirms the
phase from monitor/bus pins, and then either asserts reset there or injects
one AXI fault (R or B SLVERR) and resets after the fail-stop:

  mshr1..mshr4  1-4 refill MSHRs busy (AXI R held)
  partial_r     an R burst has delivered at least one, but not all, beats
  writeback     a dirty L2 victim AW/W/B is in flight
  snoop         a Directory snoop is active
  put           an L1 replacement is in REPLACE_SEND_PUT
  mmio          an MMIO request is outstanding on the slave
  resp_held     a CPU response is held by CPU backpressure
  r_error       RRESP=SLVERR on a refill beat -> fail-stop, no CPU response
  b_error       BRESP=SLVERR on a dirty writeback -> fail-stop

After reset: no CPU/MMIO response, no MSHR/Directory context, no
protocol/fatal error, CSR error status 0. Reset discards cached dirty data,
so every backing-memory word must hold a value that program order really
produced for it (old or new, never torn or invented); the reference model
is then rebuilt from memory and the next epoch reuses the same DUT,
reading back previously touched lines before new traffic.
"""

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
    "R06_REPORT_DIR", "reports/full_system/concurrency_closure/r06"))
PHASES = ("mshr1", "mshr2", "mshr3", "mshr4", "partial_r", "writeback",
          "snoop", "put", "mmio", "resp_held", "r_error", "b_error")


def _episodes():
    return int(os.environ.get("R06_EPISODES", str(2 * len(PHASES))))


@pytest.mark.parametrize("seed", seeds("R06", 4, 0x5A06))
@case
async def test_r06_error_reset_recovery(full_system_env, seed):
    rng = random.Random(seed)
    env = await full_system_env(seed=seed, axi_options={
        "latency": 4 + rng.randrange(16),
        "latency_jitter": 8,
        "jitter_seed": seed,
        "ar_stall_period": 2 + rng.randrange(6),
        "aw_stall_period": 2 + rng.randrange(6),
        "w_stall_period": 2 + rng.randrange(5),
        "r_valid_gap_period": rng.choice((2, 3)),
        "read_reorder_window": 1 + rng.randrange(4),
    }, mmio_options={
        "request_stall_period": 2 + rng.randrange(4),
        "response_delay": 20 + rng.randrange(40),
        "response_stall_period": 2 + rng.randrange(4),
    })
    env.trace_scenario_id = "R06_ERROR_RESET_RECOVERY"
    d = env.dut
    model = WordModel()
    sched = Scheduler(env, rng, model, ready_prob=rng.choice((0.6, 0.9)))
    used = set()
    stats = Counter()
    touched = set()
    mmio_addr = {0: 0x3000_2000, 1: 0x3000_2100}
    for core in (0, 1):
        env.mmio.words[mmio_addr[core]] = rng.getrandbits(64)

    def fresh(count, base):
        lines = pick_lines(rng, used, count, base=base)
        for line in lines:
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
        touched.update(lines)
        return lines

    def store(core, line, word=None):
        word = rng.randrange(8) if word is None else word
        sched.enqueue(core, line + 8 * word, write=True,
                      data=rng.getrandbits(64), mask=rng.getrandbits(8) | 1)

    def background(n):
        for _ in range(n):
            core = rng.randrange(2)
            line = rng.choice(pools[core])
            if rng.random() < 0.4:
                store(core, line)
            else:
                sched.enqueue(core, line + 8 * rng.randrange(8))

    async def reach(predicate, what, limit=3000):
        try:
            await sched.run_until(predicate, limit, f"phase {what}")
        except AssertionError as error:
            raise AssertionError(f"episode {episode} phase {what}: {error}") from None

    def axi_wr():
        return (len(env.axi.write_addresses) - len(env.axi.write_completions)
                - sched._lost["wr"])

    async def conflict_writes(core):
        base = 0x0E00_0000 + 0x40 * rng.randrange(512) + 0x0100_0000 * rng.randrange(4)
        lines = [base + 0x8000 * k for k in range(12)]
        used.update(lines)
        touched.update(lines)
        for line in lines:
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
        for line in lines:
            store(core, line)
        return lines

    pools = {core: fresh(6, 0x0200_0000 + core * 0x0100_0000) for core in (0, 1)}

    for episode in range(_episodes()):
        phase = PHASES[(episode + seed) % len(PHASES)]
        epoch = env.monitor.reset_epoch
        background(rng.randrange(4, 12))
        for _ in range(rng.randrange(8)):
            await sched.step()
        fault = None

        if phase.startswith("mshr"):
            k = int(phase[-1])
            await sched.drain(limit=6000)
            env.axi.hold_reads = True
            cores = [0, 1, 0, 1][:k]
            for core, line in zip(cores, fresh(k, 0x0400_0000)):
                sched.enqueue(core, line + 8 * rng.randrange(8))
            await reach(lambda: popcount(d.monitor_mem_mshr_valid) == k, phase)
            stats[f"reset_with_mshr_{k}"] += 1
        elif phase == "partial_r":
            for core, line in zip((0, 1, 0, 1), fresh(4, 0x0500_0000)):
                sched.enqueue(core, line + 8 * rng.randrange(8))
            await reach(lambda: int(d.axi_rvalid.value) and int(d.axi_rready.value)
                        and not int(d.axi_rlast.value), phase)
        elif phase == "writeback":
            await conflict_writes(rng.randrange(2))
            await reach(lambda: axi_wr() > 0, phase)
        elif phase == "snoop":
            line = fresh(1, 0x0600_0000)[0]
            owner = rng.randrange(2)
            store(owner, line)
            await sched.drain(limit=6000)
            sched.enqueue(1 - owner, line + 8 * rng.randrange(8))
            await reach(lambda: int(d.monitor_dir_snoop_valid.value) != 0, phase)
        elif phase == "put":
            holder = rng.randrange(2)
            line = fresh(1, 0x0700_0000)[0]
            store(holder, line)
            await sched.drain(limit=6000)
            for k in range(1, 7):
                filler = line + 0x2000 * k + 0x0010_0000
                used.add(filler)
                touched.add(filler)
                for word in range(8):
                    model.seed(env, filler + 8 * word, rng.getrandbits(64))
                sched.enqueue(holder, filler + 8 * rng.randrange(8))
            await reach(lambda: (int(d.monitor_l1_replace_state.value) >> (4 * holder))
                        & 0xF == 2, phase)
        elif phase == "mmio":
            core = rng.randrange(2)
            await sched.drain(limit=6000)
            value = env.mmio.words[mmio_addr[core]]
            sched.enqueue(core, mmio_addr[core], mmio_expect=value, tag="mmio")
            background(rng.randrange(3))
            await reach(lambda: (len(env.mmio.requests) - len(env.mmio.completions)
                                 - sched._lost["mmio"]) > 0, phase)
        elif phase == "resp_held":
            saved = sched.ready_prob
            sched.ready_prob = 0.0
            background(4)
            await reach(lambda: bool(sched.held), phase)
            sched.ready_prob = saved
        elif phase == "r_error":
            await sched.drain(limit=6000)
            line = fresh(1, 0x0800_0000)[0]
            word = rng.randrange(8)
            env.axi.read_error_addrs = {line + 8 * rng.randrange(8)}
            sched.allow_fatal = True
            fault = sched.enqueue(rng.randrange(2), line + 8 * word, tag="r_error")
            background(rng.randrange(3))
            await reach(lambda: int(d.fatal_error.value) != 0, phase)
        else:  # b_error
            await sched.drain(limit=6000)
            lines = await conflict_writes(rng.randrange(2))
            env.axi.write_error_addrs = set(lines)
            sched.allow_fatal = True
            await reach(lambda: int(d.fatal_error.value) != 0, phase)

        # Snapshot at the reset point.
        stats[f"phase_{phase}"] += 1
        at_reset = {"mshr": popcount(d.monitor_mem_mshr_valid),
                    "ctx": popcount(d.monitor_directory_active_contexts),
                    "axi_rd": sched.axi_outstanding(), "axi_wr": axi_wr()}
        if at_reset["axi_rd"] and at_reset["axi_wr"]:
            stats["reset_with_read_and_write_outstanding"] += 1
        stats[f"reset_ctx_{at_reset['ctx']}"] += 1
        cancelled_before = Counter(env.axi.reset_cancelled)
        mmio_cancel_before = env.mmio.reset_cancelled
        if fault is not None:
            assert fault["responded_at"] is None, "AXI R error produced a CPU response"
            assert any(e["channel"] == "R" and e["response"] == 2 for e in env.axi.errors)
        if phase == "b_error":
            assert any(e["channel"] == "B" and e["response"] == 2 for e in env.axi.errors)

        d.reset.value = 1
        await ClockCycles(d, 1)
        await env.reset(cycles=1 + rng.randrange(4))
        lost = sched.abort()
        sched.allow_fatal = False
        env.axi.hold_reads = False
        env.axi.read_error_addrs = set()
        env.axi.write_error_addrs = set()
        assert env.monitor.reset_epoch == epoch + 1
        stats["cpu_requests_cancelled"] += len(lost)
        for key, value in env.axi.reset_cancelled.items():
            stats[f"axi_cancelled_{key}"] += value - cancelled_before[key]
        stats["mmio_cancelled"] += env.mmio.reset_cancelled - mmio_cancel_before
        await ClockCycles(d, 4)
        assert int(d.cpu_resp_valid.value) == 0, f"stale CPU response after {phase} reset"
        assert int(d.mmio_resp_valid.value) == 0, f"stale MMIO response after {phase} reset"
        assert popcount(d.monitor_mem_mshr_valid) == 0
        assert popcount(d.monitor_directory_active_contexts) == 0
        assert int(d.fatal_error.value) == 0 and int(d.protocol_error.value) == 0
        status = await env.apb.access(0x10)
        assert status["slverr"] == 0 and status["rdata"] == 0, status

        # Reset discards cached data: memory must hold a really written value.
        for word, history in model.history.items():
            mem = env.axi.read_word(word)
            if mem not in {value for _, value in history}:
                raise AssertionError(
                    f"{phase} reset: memory {word:#x}={mem:#018x} is no value "
                    f"program order produced")
            if mem != model.words[word]:
                stats["words_reverted_by_reset"] += 1
            model.words[word] = mem
            model.history[word] = [(-1, mem)]

        # Post-reset reuse: read touched lines back from both cores.
        for line in rng.sample(sorted(touched), min(8, len(touched))):
            sched.enqueue(rng.randrange(2), line + 8 * rng.randrange(8), tag="reuse")
        background(rng.randrange(6))
        await sched.drain(limit=8000)
        stats["epochs_recovered"] += 1

    assert stats["epochs_recovered"] == _episodes()
    REPORT.mkdir(parents=True, exist_ok=True)
    (REPORT / f"seed_{seed:#x}.json").write_text(json.dumps({
        "scenario": "R06/S06", "seed": seed, "evidence": dict(sorted(stats.items())),
        "swmr_checks": sched.swmr_checks,
        **{k: v for k, v in sched.summary().items() if k != "joint_occupancy"},
    }, indent=2) + "\n")
