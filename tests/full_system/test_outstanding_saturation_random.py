"""R01 - outstanding saturation and resource lifecycle (testplan section 5).

Each episode starts four cold reads (two per core, distinct L1/L2 sets) while
the AXI slave holds R, so the reads stay outstanding together. The test then
observes the real occupancy of every layer (CPU accepted-not-responded, L1
refill MSHRs, Directory contexts, AXI AR outstanding), optionally offers a
third request on a saturated core, releases R in a random or reversed order
under random CPU response backpressure, and checks:

* every accepted request is answered exactly once with the seeded data;
* responses stay stable while CPU ready is low;
* occupancy never exceeds the hardware limits (4 MSHRs, 4 contexts, 4 AR);
* all resources drain to zero after each episode (no leak, slot reuse).

Episode 0 of every seed is the deterministic anchor from the testplan
(0x1000/0x1040/0x1080/0x10c0); the rest are randomized. The CPU lanes have one
owner (``Scheduler``); expected data comes from the seeded backing memory,
never from DUT outputs.
"""

import json
import os
import random
from collections import Counter
from pathlib import Path

import pytest
from toffee import ClockCycles
from toffee_test import case

MASK64 = (1 << 64) - 1
REPORT = Path(os.environ.get(
    "R01_REPORT_DIR", "reports/full_system/concurrency_closure/r01"))
ANCHOR = (0x0000_1000, 0x0000_1040, 0x0000_1080, 0x0000_10C0)


def _seeds():
    count = int(os.environ.get("R01_SEED_COUNT", "4"))
    base = int(os.environ.get("R01_BASE_SEED", "0x5A01"), 0)
    if not 1 <= count <= 1000:
        raise ValueError("R01_SEED_COUNT must be in [1, 1000]")
    return [base + index for index in range(count)]


def _episodes():
    return int(os.environ.get("R01_EPISODES", "8"))


def _popcount(signal):
    return bin(int(signal.value)).count("1")


class Scheduler:
    """Sole driver of both packed CPU lanes with per-core outstanding reads.

    Follows the DualCoreCpuDriver sampling convention: a request offered
    before an edge is accepted if CPU ready reads high after that edge; a
    response seen valid after an edge is consumed by driving ready for the
    next edge, and is retired after it.
    """

    def __init__(self, env, rng, *, ready_prob=0.6):
        self.env = env
        self.dut = env.dut
        self.rng = rng
        self.ready_prob = ready_prob
        self.queue = {0: [], 1: []}
        self.offer = {0: None, 1: None}
        self.outstanding = {0: [], 1: []}
        self.pending = {}
        self.held = {}
        self.accepted = 0
        self.completed = 0
        self.cycle = 0
        self.joint = Counter()
        self.peak = Counter()
        self.offer_stall = Counter()

    def enqueue(self, core, addr, expect):
        req = {"addr": addr, "expect": expect, "accepted_at": None}
        self.queue[core].append(req)
        return req

    def busy(self):
        return any(self.queue[c] or self.offer[c] or self.outstanding[c]
                   for c in (0, 1)) or bool(self.pending)

    def axi_outstanding(self):
        axi = self.env.axi
        return len(axi.read_addresses) - len(axi.read_completions)

    async def step(self):
        d = self.dut
        valid = addr = 0
        for core in (0, 1):
            if self.offer[core] is None and self.queue[core]:
                self.offer[core] = self.queue[core].pop(0)
            if self.offer[core] is not None:
                valid |= 1 << core
                addr |= self.offer[core]["addr"] << (32 * core)
        d.cpu_req_valid.value = valid
        d.cpu_req_addr.value = addr
        d.cpu_req_write.value = 0
        d.cpu_req_wmask.value = 0
        d.cpu_req_wdata.value = 0
        await ClockCycles(d, 1)
        self.cycle += 1

        # The valid sampled on the edge that consumed a response still belongs
        # to that response; skip the lane for this step.
        retired = set(self.pending)
        for core, req in self.pending.items():
            self.outstanding[core].remove(req)
            self.completed += 1
        self.pending = {}

        ready = int(d.cpu_req_ready.value)
        if os.environ.get("R01_TRACE"):
            print(f"cyc{self.cycle} valid={valid:02b} ready={ready:02b} "
                  f"offer={[hex(o['addr']) if o else None for o in self.offer.values()]} "
                  f"rv={int(d.cpu_resp_valid.value):02b} "
                  f"raddr={int(d.cpu_resp_addr.value):#x} rr={int(d.cpu_resp_ready.value):02b} "
                  f"out={[[hex(r['addr']) for r in self.outstanding[c]] for c in (0, 1)]} pend={list(self.pending)}")
        for core in (0, 1):
            if self.offer[core] is None:
                continue
            if (ready >> core) & 1:
                self.offer[core]["accepted_at"] = self.cycle
                self.outstanding[core].append(self.offer[core])
                self.offer[core] = None
                self.accepted += 1
            else:
                self.offer_stall[core] += 1

        resp_valid = int(d.cpu_resp_valid.value)
        packed_addr = int(d.cpu_resp_addr.value)
        packed_data = int(d.cpu_resp_rdata.value)
        packed_write = int(d.cpu_resp_write.value)
        resp_ready = 0
        for core in (0, 1):
            if core in self.held and not (resp_valid >> core) & 1:
                raise AssertionError(f"core{core} response dropped under backpressure")
            if core in retired or not (resp_valid >> core) & 1:
                continue
            got = (packed_addr >> (32 * core)) & 0xFFFF_FFFF
            data = (packed_data >> (64 * core)) & MASK64
            write = (packed_write >> core) & 1
            match = [r for r in self.outstanding[core] if r["addr"] == got]
            if len(match) != 1 or write:
                raise AssertionError(
                    f"core{core} unexpected response {got:#x} write={write}; "
                    f"outstanding={[hex(r['addr']) for r in self.outstanding[core]]}")
            req = match[0]
            if data != req["expect"]:
                raise AssertionError(
                    f"core{core} data {got:#x}: {data:#018x} != {req['expect']:#018x}")
            payload = (got, data)
            if core in self.held and self.held[core] != payload:
                raise AssertionError(f"core{core} response changed under backpressure")
            if self.rng.random() < self.ready_prob:
                resp_ready |= 1 << core
                self.pending[core] = req
                self.held.pop(core, None)
            else:
                self.held[core] = payload
        d.cpu_resp_ready.value = resp_ready

        sample = (len(self.outstanding[0]), len(self.outstanding[1]),
                  _popcount(d.monitor_mem_mshr_valid),
                  _popcount(d.monitor_directory_active_contexts),
                  self.axi_outstanding())
        self.joint[sample] += 1
        for name, value in zip(("cpu0", "cpu1", "mshr", "ctx", "axi_ar"), sample):
            self.peak[name] = max(self.peak[name], value)
        if sample[2] > 4 or sample[3] > 4 or sample[4] > 4:
            raise AssertionError(f"occupancy beyond hardware limits: {sample}")
        if int(d.protocol_error.value) or int(d.fatal_error.value):
            raise AssertionError(f"legal R01 traffic raised an error at cycle {self.cycle}")
        return sample


def _cold_lines(rng, used, count):
    """Cold lines with pairwise distinct L1 (and therefore L2) sets."""
    lines, sets = [], set()
    while len(lines) < count:
        line = (0x0100_0000 + rng.randrange(1 << 18) * 64) & 0xFFFF_FFC0
        l1_set = (line >> 6) & 0x7F
        if line in used or l1_set in sets:
            continue
        lines.append(line)
        sets.add(l1_set)
        used.add(line)
    return lines


@pytest.mark.parametrize("seed", _seeds())
@case
async def test_r01_outstanding_saturation(full_system_env, seed):
    rng = random.Random(seed)
    env = await full_system_env(seed=seed, axi_options={
        "latency": 2 + rng.randrange(20),
        "latency_jitter": 30,
        "jitter_seed": seed,
        "ar_stall_period": 2 + rng.randrange(6),
        "r_valid_gap_period": rng.choice((0, 2, 3, 5)),
        "read_reorder_window": 1 + rng.randrange(6),
    })
    env.trace_scenario_id = "R01_OUTSTANDING_SATURATION"
    sched = Scheduler(env, rng, ready_prob=rng.choice((0.3, 0.6, 1.0)))
    used = set(ANCHOR)
    episodes = []
    saturated = 0

    for episode in range(_episodes()):
        lines = list(ANCHOR) if episode == 0 else _cold_lines(rng, used, 4)
        expect = {}
        for line in lines:
            for word in range(8):
                value = rng.getrandbits(64)
                env.seed_word(line + 8 * word, value)
                expect[line + 8 * word] = value
        reorder = episode > 0 and rng.random() < 0.5
        if reorder:
            env.axi.force_next_reads_out_of_order(count=4)
        env.axi.hold_reads = True
        ar_base = len(env.axi.read_addresses)

        order = [0, 0, 1, 1]
        if episode:
            rng.shuffle(order)
        gaps = [0 if episode == 0 else rng.randrange(9) for _ in lines]
        plan = []
        for line, core, gap in zip(lines, order, gaps):
            word = 0 if episode == 0 else rng.randrange(8)
            plan.append((gap, core, line + 8 * word))

        # Issue with gaps until four ARs are held or the episode times out.
        for gap, core, addr in plan:
            for _ in range(gap):
                await sched.step()
            sched.enqueue(core, addr, expect[addr])
        sample = None
        for _ in range(600):
            sample = await sched.step()
            if len(env.axi.read_addresses) - ar_base >= 4:
                break
        held_ars = len(env.axi.read_addresses) - ar_base
        at_hold = {"cpu0": sample[0], "cpu1": sample[1], "mshr": sample[2],
                   "ctx": sample[3], "axi_ar": sample[4]}

        # Third request on a saturated core: it must not create a fifth
        # outstanding refill while R is held.
        third = None
        if episode and rng.random() < 0.5:
            core = rng.randrange(2)
            extra = _cold_lines(rng, used, 1)[0]
            value = rng.getrandbits(64)
            env.seed_word(extra, value)
            third_req = sched.enqueue(core, extra, value)
            third = {"core": core, "addr": extra}
        for _ in range(1 + rng.randrange(30)):
            sample = await sched.step()
            if len(env.axi.read_addresses) - ar_base > 4:
                raise AssertionError("fifth AXI read issued while four were held")
        if third:
            third["accepted_while_held"] = third_req["accepted_at"] is not None
            if third["accepted_while_held"]:
                raise AssertionError(f"third request accepted on a saturated core: {third}")

        env.axi.hold_reads = False
        for _ in range(4000):
            await sched.step()
            if (not sched.busy() and sched.axi_outstanding() == 0 and
                    _popcount(env.dut.monitor_mem_mshr_valid) == 0 and
                    _popcount(env.dut.monitor_directory_active_contexts) == 0):
                break
        else:
            raise AssertionError(
                f"episode {episode} did not drain: outstanding="
                f"{[len(sched.outstanding[c]) for c in (0, 1)]} "
                f"axi={sched.axi_outstanding()} "
                f"mshr={int(env.dut.monitor_mem_mshr_valid.value):04b} "
                f"ctx={int(env.dut.monitor_directory_active_contexts.value):04b}")
        assert sched.accepted == sched.completed
        saturated += int(held_ars == 4 and at_hold["mshr"] == 4)
        episodes.append({"episode": episode, "lines": [hex(x) for x in lines],
                         "held_ars": held_ars, "at_hold": at_hold,
                         "reordered": reorder, "third_request": third})

    # The deterministic anchor must reach four outstanding refills.
    anchor = episodes[0]
    assert anchor["held_ars"] == 4 and anchor["at_hold"]["mshr"] == 4, anchor

    REPORT.mkdir(parents=True, exist_ok=True)
    (REPORT / f"seed_{seed:#x}.json").write_text(json.dumps({
        "scenario": "R01/S01", "seed": seed,
        "accepted": sched.accepted, "completed": sched.completed,
        "saturated_episodes": saturated, "episodes": episodes,
        "peak": dict(sched.peak),
        "offer_stall_cycles": dict(sched.offer_stall),
        "joint_occupancy": {"cpu0,cpu1,mshr,ctx,axi_ar=" + ",".join(map(str, k)): v
                            for k, v in sorted(sched.joint.items())},
        "axi_stalls": dict(env.axi.stalls),
    }, indent=2) + "\n")
