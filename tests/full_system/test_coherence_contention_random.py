"""R03 - MESI / Directory contention (testplan section 7).

Every episode takes a fresh line, builds a legal initial state with real CPU
requests (I/I, E/I, M/I, S/S and mirrors), then runs one seeded template:

* pair: one request per core on the line (read/write, same word, other word
  or same word with other byte masks), the second offered 0-16 cycles after
  the first, under random response backpressure. Requests to the same word
  are "racy": reads must return the old value or the peer's write merged in,
  and the final word must match one of the two write orders;
* put: the holder fills the line's L1 set with cold misses until it evicts
  the line (PutS/PutE/PutM) while the peer reads or writes it;
* pingpong: alternating writes from both cores to different words of the
  line (ownership migration, false sharing), each after the previous
  response.

After each episode both cores read back all eight words serially; the model
then adopts the observed values (already checked against the legal set).
SWMR is checked by the Scheduler at every stable cycle.
"""

import json
import os
import random
from collections import Counter
from pathlib import Path

import pytest
from toffee_test import case

from concurrency_common import Scheduler, WordModel, merge, pick_lines, seeds

REPORT = Path(os.environ.get(
    "R03_REPORT_DIR", "reports/full_system/concurrency_closure/r03"))
STATES = ("II", "EI", "MI", "SS", "IE", "IM")


def _episodes():
    return int(os.environ.get("R03_EPISODES", "30"))


@pytest.mark.parametrize("seed", seeds("R03", 4, 0x5A03))
@case
async def test_r03_coherence_contention(full_system_env, seed):
    rng = random.Random(seed)
    env = await full_system_env(seed=seed, axi_options={
        "latency": 2 + rng.randrange(16),
        "latency_jitter": 12,
        "jitter_seed": seed,
        "ar_stall_period": 2 + rng.randrange(6),
        "aw_stall_period": 2 + rng.randrange(6),
        "w_stall_period": 2 + rng.randrange(4),
        "r_valid_gap_period": rng.choice((0, 2, 3)),
    })
    env.trace_scenario_id = "R03_COHERENCE_CONTENTION"
    model = WordModel()
    sched = Scheduler(env, rng, model, ready_prob=rng.choice((0.4, 0.7, 1.0)))
    used = set()
    stats = Counter()

    async def serial(core, addr, *, write=False, data=0, mask=0xFF):
        req = sched.enqueue(core, addr, write=write, data=data, mask=mask)
        await sched.run_until(lambda: req["responded_at"] is not None, 3000,
                              f"serial {addr:#x}")
        return req

    async def establish(line, state):
        for core, letter in enumerate(state):
            if letter in "ES":
                await serial(core, line + 8 * rng.randrange(8))
            elif letter == "M":
                await serial(core, line + 8 * rng.randrange(8), write=True,
                             data=rng.getrandbits(64), mask=rng.getrandbits(8) | 1)
        if state == "SS":
            await serial(0, line + 8 * rng.randrange(8))

    def random_op(core, line, word, *, racy):
        if rng.random() < 0.5:
            return sched.enqueue(core, line + 8 * word, racy=racy, tag="pair")
        return sched.enqueue(core, line + 8 * word, write=True, racy=racy, tag="pair",
                             data=rng.getrandbits(64),
                             mask=rng.choice((0xFF, 1 << rng.randrange(8),
                                              rng.getrandbits(8) | 1)))

    for episode in range(_episodes()):
        line = pick_lines(rng, used, 1, base=0x0400_0000, span=1 << 16)[0]
        for word in range(8):
            model.seed(env, line + 8 * word, rng.getrandbits(64))
        state = rng.choice(STATES)
        await establish(line, state)
        await sched.drain()
        template = rng.choice(("pair", "pair", "pair", "put", "pingpong"))
        stats[f"template_{template}"] += 1
        stats[f"state_{state}"] += 1
        before = {w: model.read(line + 8 * w) for w in range(8)}
        racy_words = {}

        if template == "pair":
            relation = rng.choice(("same_word", "other_word", "same_word"))
            first = rng.randrange(2)
            w0 = rng.randrange(8)
            w1 = w0 if relation == "same_word" else (w0 + 1 + rng.randrange(7)) % 8
            racy = relation == "same_word"
            a = random_op(first, line, w0, racy=racy)
            for _ in range(rng.randrange(17)):
                await sched.step()
            b = random_op(1 - first, line, w1, racy=racy)
            stats[f"pair_{relation}_{'W' if a['write'] else 'R'}"
                  f"{'W' if b['write'] else 'R'}"] += 1
            await sched.drain()
            if racy:
                racy_words[w0] = (a, b)
        elif template == "put":
            holder = rng.randrange(2) if state in ("SS",) else \
                (0 if state[0] != "I" else 1)
            peer = 1 - holder
            l1_set = (line >> 6) & 0x7F
            fillers = []
            for k in range(6):
                filler = line + 0x2000 * (1 + rng.randrange(1 << 9))
                while filler in used:
                    filler = line + 0x2000 * (1 + rng.randrange(1 << 9))
                used.add(filler)
                assert (filler >> 6) & 0x7F == l1_set
                for word in range(8):
                    model.seed(env, filler + 8 * word, rng.getrandbits(64))
                fillers.append(filler)
            mark = len(sched.l1_events)
            start_state = list(sched.l1_state.get(line, [0, 0]))
            for filler in fillers:
                sched.enqueue(holder, filler + 8 * rng.randrange(8), tag="filler")
            # Fire the peer request as the holder's replacement sends a Put
            # (REPLACE_SEND_PUT = 2); the victim may be the line or a filler.
            for _ in range(600):
                await sched.step()
                replace = (int(env.dut.monitor_l1_replace_state.value) >> (4 * holder)) & 0xF
                if replace == 2 and sched.l1_state.get(line, [0, 0])[holder]:
                    break
            for _ in range(rng.randrange(7)):
                await sched.step()
            peer_write = rng.random() < 0.5
            peer_req = sched.enqueue(peer, line + 8 * rng.randrange(8), write=peer_write,
                          data=rng.getrandbits(64), mask=rng.getrandbits(8) | 1,
                          tag="put_peer")
            await sched.drain()
            evictions = [c for core, l, new, snoop, c in sched.l1_events[mark:]
                         if core == holder and l == line and new == 0 and not snoop]
            prior = start_state[holder]
            if evictions:
                for core, l, new, snoop, c in sched.l1_events[mark:]:
                    if core == holder and l == line and c < evictions[0]:
                        prior = new
            label = {1: "PutS", 2: "PutE", 3: "PutM"}.get(prior, "none")
            if evictions and prior:
                # Overlap: the peer request was in flight when the holder's
                # replacement committed the line invalid.
                overlap = (peer_req["accepted_at"] is not None and
                           peer_req["accepted_at"] <= evictions[0] <= peer_req["responded_at"])
                stats[f"{label}_{'x' if overlap else 'then'}_"
                      f"{'GetM' if peer_write else 'GetS'}"] += 1
        else:
            words = list(range(8))
            rng.shuffle(words)
            for index in range(4 + rng.randrange(8)):
                await serial(index % 2, line + 8 * words[index % 8], write=True,
                             data=rng.getrandbits(64), mask=rng.getrandbits(8) | 1)
            stats["pingpong_episodes"] += 1

        # Resolve racy same-word requests against both arbitration orders.
        for word, (a, b) in racy_words.items():
            old = before[word]
            writes = [r for r in (a, b) if r["write"]]
            finals = {old}
            if len(writes) == 1:
                finals = {merge(old, writes[0]["data"], writes[0]["mask"])}
            elif len(writes) == 2:
                x, y = writes
                finals = {merge(merge(old, x["data"], x["mask"]), y["data"], y["mask"]),
                          merge(merge(old, y["data"], y["mask"]), x["data"], x["mask"])}
            for r in (a, b):
                if r["write"]:
                    continue
                peer = b if r is a else a
                legal = {old}
                if peer["write"]:
                    legal.add(merge(old, peer["data"], peer["mask"]))
                if r["rdata"] not in legal:
                    raise AssertionError(
                        f"racy read {r['addr']:#x} returned {r['rdata']:#018x}, legal "
                        f"{[hex(v) for v in legal]}")
            model.words[line + 8 * word] = None
            racy_words[word] = finals

        # Serial readback from both cores; adopt the observed racy values.
        first_reader = rng.randrange(2)
        for core in (first_reader, 1 - first_reader):
            for word in range(8):
                addr = line + 8 * word
                if word in racy_words:
                    req = sched.enqueue(core, addr, racy=True, tag="readback")
                    await sched.run_until(lambda: req["responded_at"] is not None,
                                          3000, "readback")
                    if req["rdata"] not in racy_words[word]:
                        raise AssertionError(
                            f"final {addr:#x}={req['rdata']:#018x} not in "
                            f"{[hex(v) for v in racy_words[word]]}")
                    model.words[addr] = req["rdata"]
                    racy_words.pop(word)
                else:
                    await serial(core, addr)
        await sched.drain()

    REPORT.mkdir(parents=True, exist_ok=True)
    (REPORT / f"seed_{seed:#x}.json").write_text(json.dumps({
        "scenario": "R03/S03", "seed": seed, "evidence": dict(sorted(stats.items())),
        "swmr_checks": sched.swmr_checks, **sched.summary(),
    }, indent=2) + "\n")
