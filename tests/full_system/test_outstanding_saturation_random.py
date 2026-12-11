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
owner, the shared ``concurrency_common.Scheduler`` (also used by R02-R06);
expected data comes from the seeded ``WordModel``, never from DUT outputs.
"""

import json
import os
import random
from pathlib import Path

import pytest
from toffee_test import case

from concurrency_common import (
    Scheduler, WordModel, pick_lines, seeds)

REPORT = Path(os.environ.get(
    "R01_REPORT_DIR", "reports/full_system/concurrency_closure/r01"))
ANCHOR = (0x0000_1000, 0x0000_1040, 0x0000_1080, 0x0000_10C0)


def _episodes():
    return int(os.environ.get("R01_EPISODES", "8"))


@pytest.mark.parametrize("seed", seeds("R01", 4, 0x5A01))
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
    model = WordModel()
    sched = Scheduler(env, rng, model, ready_prob=rng.choice((0.3, 0.6, 1.0)))
    used = set(ANCHOR)
    episodes = []
    saturated = 0

    for episode in range(_episodes()):
        lines = list(ANCHOR) if episode == 0 else pick_lines(rng, used, 4)
        for line in lines:
            for word in range(8):
                model.seed(env, line + 8 * word, rng.getrandbits(64))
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
            sched.enqueue(core, addr)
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
            extra = pick_lines(rng, used, 1)[0]
            model.seed(env, extra, rng.getrandbits(64))
            third_req = sched.enqueue(core, extra)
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
        await sched.drain()
        assert sched.cancelled == 0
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
        **sched.summary(),
        "saturated_episodes": saturated, "episodes": episodes,
        "swmr_checks": sched.swmr_checks,
        "axi_stalls": dict(env.axi.stalls),
    }, indent=2) + "\n")
