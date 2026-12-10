"""Shared stimulus/checking pieces for the concurrency-closure families.

``Scheduler`` is the sole driver of both packed CPU lanes. It keeps a FIFO
of offers per core (valid and payload held until the handshake), tracks
accepted-not-responded requests, drives random response backpressure, checks
every response against an independent word model, and samples the joint
occupancy of the CPU, refill MSHR, Directory context and AXI layers.

Model rules (kept unambiguous by the scenario generators):
* a write updates the model when the CPU accepts it (program order per core);
* a read expects the model value at the time the CPU accepts it;
* scenarios never let both cores touch the same word concurrently.

Sampling convention (same as DualCoreCpuDriver): pins read after an edge are
the values that edge sampled. A request offered before an edge is accepted
if CPU ready reads high after it; a response consumed by driving ready is
retired after the following edge, and the valid read on that edge still
belongs to the retired response.
"""

import os
from collections import Counter

from toffee import ClockCycles

MASK64 = (1 << 64) - 1


def popcount(signal):
    return bin(int(signal.value)).count("1")


def merge(old, data, mask):
    for byte in range(8):
        if (mask >> byte) & 1:
            old = (old & ~(0xFF << (8 * byte))) | (data & (0xFF << (8 * byte)))
    return old & MASK64


class WordModel:
    def __init__(self):
        self.words = {}
        self.history = {}  # word -> [(axi cycle of acceptance, value)]

    def seed(self, env, addr, value):
        self.words[addr & ~7] = value & MASK64
        self.history[addr & ~7] = [(-1, value & MASK64)]
        env.seed_word(addr & ~7, value)

    def read(self, addr):
        return self.words[addr & ~7]

    def write(self, addr, data, mask, cycle=None):
        word = addr & ~7
        self.words[word] = merge(self.words[word], data, mask)
        if cycle is not None:
            self.history.setdefault(word, []).append((cycle, self.words[word]))


class Scheduler:
    def __init__(self, env, rng, model, *, ready_prob=0.6, trace=False):
        self.env = env
        self.dut = env.dut
        self.rng = rng
        self.model = model
        self.ready_prob = ready_prob
        self.trace = trace or bool(os.environ.get("CONCURRENCY_TRACE"))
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
        self.txn_ids = {0: Counter(), 1: Counter()}
        self.completions = []
        self.l1_commits = []  # (core, line, scheduler cycle)
        self.l1_state = {}    # line -> [state core0, state core1] (MESI code)
        self.l1_events = []   # (core, line, new state, is_snoop, cycle)
        self.swmr_checks = 0
        self.victim_trace = []  # (axi cycle, L2 victim address) on change
        self.timeline = {}      # axi cycle -> resource flags (when enabled)
        self.record_timeline = False
        self.allow_fatal = False  # error-injection scenarios expect fail-stop
        self.cancelled = 0        # accepted requests cancelled by a DUT reset
        self._lost = {"rd": 0, "wr": 0, "mmio": 0}  # bus transfers reset cancelled

    # -- request side -----------------------------------------------------
    def enqueue(self, core, addr, *, write=False, data=0, mask=0xFF, tag=None,
                racy=False, mmio_expect=None):
        """Queue a request. ``racy`` requests race with the other core on the
        same word: they neither update nor check the model; the scenario
        resolves them against every legal arbitration order."""
        req = {"core": core, "addr": addr & 0xFFFF_FFFF, "write": int(write),
               "data": data & MASK64, "mask": mask & 0xFF, "tag": tag,
               "racy": racy, "rdata": None, "mmio": mmio_expect is not None,
               "mmio_expect": mmio_expect,
               "accepted_at": None, "responded_at": None,
               "resp_axi_cycle": None, "expect": None}
        self.queue[core].append(req)
        return req

    def busy(self, core=None):
        cores = (0, 1) if core is None else (core,)
        return any(self.queue[c] or self.offer[c] or self.outstanding[c] or
                   c in self.pending for c in cores)

    def axi_outstanding(self):
        axi = self.env.axi
        return len(axi.read_addresses) - len(axi.read_completions) - self._lost["rd"]

    def _sync_lost(self):
        axi, mmio = self.env.axi, self.env.mmio
        self._lost = {"rd": len(axi.read_addresses) - len(axi.read_completions),
                      "wr": len(axi.write_addresses) - len(axi.write_completions),
                      "mmio": len(mmio.requests) - len(mmio.completions)}

    def drained(self):
        d = self.dut
        return (not self.busy() and self.axi_outstanding() == 0 and
                popcount(d.monitor_mem_mshr_valid) == 0 and
                popcount(d.monitor_directory_active_contexts) == 0)

    async def step(self):
        d = self.dut
        valid = write = mask = addr = data = 0
        for core in (0, 1):
            if self.offer[core] is None and self.queue[core]:
                self.offer[core] = self.queue[core].pop(0)
            req = self.offer[core]
            if req is not None:
                valid |= 1 << core
                write |= req["write"] << core
                if req["write"]:
                    mask |= req["mask"] << (8 * core)
                addr |= req["addr"] << (32 * core)
                data |= req["data"] << (64 * core)
        d.cpu_req_valid.value = valid
        d.cpu_req_write.value = write
        d.cpu_req_wmask.value = mask
        d.cpu_req_addr.value = addr
        d.cpu_req_wdata.value = data
        await ClockCycles(d, 1)
        self.cycle += 1

        retired = set(self.pending)
        for core, req in self.pending.items():
            self.outstanding[core].remove(req)
            req["responded_at"] = self.cycle
            req["resp_axi_cycle"] = self.env.axi.cycle
            self.completions.append(req)
            self.completed += 1
        self.pending = {}

        commit_valid = int(d.monitor_l1_commit_valid.value)
        if commit_valid:
            commit_addr = int(d.monitor_l1_commit_addr.value)
            commit_snoop = int(d.monitor_l1_commit_is_snoop.value)
            for core in (0, 1):
                if (commit_valid >> core) & 1 and not (commit_snoop >> core) & 1:
                    line = (commit_addr >> (32 * core)) & 0xFFFF_FFC0
                    self.l1_commits.append((core, line, self.cycle))
            commit_state = int(d.monitor_l1_commit_state.value)
            for core in (0, 1):
                if (commit_valid >> core) & 1:
                    line = (commit_addr >> (32 * core)) & 0xFFFF_FFC0
                    new = (commit_state >> (2 * core)) & 3
                    self.l1_state.setdefault(line, [0, 0])[core] = new
                    self.l1_events.append((core, line, new,
                                           (commit_snoop >> core) & 1, self.cycle))
        victim = int(d.monitor_victim_addr.value) & 0xFFFF_FFC0
        if not self.victim_trace or self.victim_trace[-1][1] != victim:
            self.victim_trace.append((self.env.axi.cycle, victim))
        ready = int(d.cpu_req_ready.value)
        if self.trace:
            print(f"cyc{self.cycle} valid={valid:02b} ready={ready:02b} "
                  f"rv={int(d.cpu_resp_valid.value):02b} "
                  f"out={[[hex(r['addr']) for r in self.outstanding[c]] for c in (0, 1)]}")
        for core in (0, 1):
            req = self.offer[core]
            if req is None:
                continue
            if (ready >> core) & 1:
                req["accepted_at"] = self.cycle
                req["acc_axi_cycle"] = self.env.axi.cycle
                if req["mmio"]:
                    req["expect"] = req["mmio_expect"]
                elif req["racy"]:
                    pass
                elif req["write"]:
                    self.model.write(req["addr"], req["data"], req["mask"],
                                     self.env.axi.cycle)
                else:
                    req["expect"] = self.model.read(req["addr"])
                self.outstanding[core].append(req)
                self.offer[core] = None
                self.accepted += 1
            else:
                self.offer_stall[core] += 1

        fatal = int(d.fatal_error.value)
        if fatal and self.allow_fatal:
            # Fail-stop: the DUT withholds every response until reset.
            # The wrapper's aggregate protocol_error ORs in fatal_error and
            # memory_adapter_error; only a real protocol sub-error is a bug.
            real = {k: v for k, v in self.error_sources().items()
                    if k not in ("protocol_error", "fatal_error")}
            if real:
                raise AssertionError(f"protocol error beside fail-stop at {self.cycle}: {real}")
            self.held = {}
            d.cpu_resp_ready.value = 0
            return None
        resp_valid = int(d.cpu_resp_valid.value)
        packed_addr = int(d.cpu_resp_addr.value)
        packed_data = int(d.cpu_resp_rdata.value)
        packed_write = int(d.cpu_resp_write.value)
        packed_txn = int(d.cpu_resp_txn_id.value)
        resp_ready = 0
        for core in (0, 1):
            lane_valid = (resp_valid >> core) & 1
            if core in self.held and not lane_valid:
                raise AssertionError(f"core{core} response dropped under backpressure")
            if core in retired or not lane_valid:
                continue
            got = (packed_addr >> (32 * core)) & 0xFFFF_FFFF
            rdata = (packed_data >> (64 * core)) & MASK64
            rwrite = (packed_write >> core) & 1
            match = [r for r in self.outstanding[core]
                     if r["addr"] == got and r["write"] == rwrite]
            if not match:
                raise AssertionError(
                    f"core{core} unexpected response {got:#x} write={rwrite}; outstanding="
                    f"{[(hex(r['addr']), r['write']) for r in self.outstanding[core]]}")
            req = match[0]
            req["rdata"] = rdata
            if not rwrite and not req["racy"] and rdata != req["expect"]:
                raise AssertionError(
                    f"core{core} read {got:#x}: {rdata:#018x} != {req['expect']:#018x} "
                    f"(tag={req['tag']})")
            payload = (got, rwrite, rdata)
            if core in self.held and self.held[core] != payload:
                raise AssertionError(f"core{core} response changed under backpressure")
            if self.rng.random() < self.ready_prob:
                resp_ready |= 1 << core
                self.pending[core] = req
                self.held.pop(core, None)
                self.txn_ids[core][(packed_txn >> (3 * core)) & 0x7] += 1
            else:
                self.held[core] = payload
        d.cpu_resp_ready.value = resp_ready

        sample = (len(self.outstanding[0]), len(self.outstanding[1]),
                  popcount(d.monitor_mem_mshr_valid),
                  popcount(d.monitor_directory_active_contexts),
                  self.axi_outstanding())
        self.joint[sample] += 1
        for name, value in zip(("cpu0", "cpu1", "mshr", "ctx", "axi_ar"), sample):
            self.peak[name] = max(self.peak[name], value)
        if self.record_timeline:
            axi = self.env.axi
            self.timeline[axi.cycle] = {
                "mshr": sample[2], "ctx": sample[3], "axi_rd": sample[4],
                "axi_wr": (len(axi.write_addresses) - len(axi.write_completions)
                           - self._lost["wr"]),
                "mmio": (len(self.env.mmio.requests) - len(self.env.mmio.completions)
                         - self._lost["mmio"]),
                "snoop": int(d.monitor_dir_snoop_valid.value),
                "cpu": sample[0] + sample[1],
            }
        if sample[3] == 0:
            self.check_swmr()
        if sample[2] > 4 or sample[3] > 4 or sample[4] > 4:
            raise AssertionError(f"occupancy beyond hardware limits: {sample}")
        if int(d.protocol_error.value) or int(d.fatal_error.value):
            raise AssertionError(f"legal traffic raised an error at cycle {self.cycle}: "
                                 f"{self.error_sources()}")
        return sample

    def error_sources(self):
        names = ("protocol_error", "fatal_error", "l1_controller_protocol_error",
                 "l1_array_protocol_error", "directory_protocol_error",
                 "l2_protocol_error", "memory_adapter_protocol_error",
                 "axi_adapter_protocol_error", "mmio_protocol_error")
        return {n: int(getattr(self.dut, n).value) for n in names
                if hasattr(self.dut, n) and int(getattr(self.dut, n).value)}

    def check_swmr(self):
        """At a stable boundary (no Directory context active) a line held M
        or E by one core must be invalid in the other."""
        self.swmr_checks += 1
        for line, (s0, s1) in self.l1_state.items():
            if (s0 >= 2 and s1 != 0) or (s1 >= 2 and s0 != 0):
                raise AssertionError(
                    f"SWMR violated on {line:#x}: core0={s0} core1={s1} "
                    f"(I=0 S=1 E=2 M=3) at cycle {self.cycle}")

    def victim_start(self, line, before):
        """Last AXI cycle <= ``before`` at which the engine's L2 victim
        address became ``line`` (start of that eviction)."""
        starts = [c for c, a in self.victim_trace if a == line and c <= before]
        return max(starts) if starts else None

    def l1_commit_after(self, core, line, cycle):
        times = [c for (k, l, c) in self.l1_commits
                 if k == core and l == line and c >= cycle]
        return min(times) if times else None

    async def run_until(self, predicate, limit, what):
        for _ in range(limit):
            await self.step()
            if predicate():
                return
        raise AssertionError(
            f"{what} not reached in {limit} cycles: outstanding="
            f"{[[(hex(r['addr']), r['write']) for r in self.outstanding[c]] for c in (0, 1)]} "
            f"offers={[hex(o['addr']) if o else None for o in self.offer.values()]} "
            f"axi={self.axi_outstanding()} "
            f"mshr={int(self.dut.monitor_mem_mshr_valid.value):04b} "
            f"ctx={int(self.dut.monitor_directory_active_contexts.value):04b}")

    async def drain(self, limit=4000):
        await self.run_until(self.drained, limit, "drain")
        assert self.accepted == self.completed + self.cancelled

    def abort(self):
        """Forget all in-flight CPU requests after the DUT was reset (reset
        cancels them; none may complete afterwards). Returns the requests
        that had been accepted and not answered."""
        lost = [r for c in (0, 1) for r in self.outstanding[c]]
        self.cancelled += len(lost)
        self.queue = {0: [], 1: []}
        self.offer = {0: None, 1: None}
        self.outstanding = {0: [], 1: []}
        self.pending = {}
        self.held = {}
        self.l1_state = {}
        self._sync_lost()
        return lost

    def summary(self):
        return {
            "accepted": self.accepted, "completed": self.completed,
            "peak": dict(self.peak), "offer_stall_cycles": dict(self.offer_stall),
            "txn_ids": {c: dict(v) for c, v in self.txn_ids.items()},
            "joint_occupancy": {
                "cpu0,cpu1,mshr,ctx,axi_ar=" + ",".join(map(str, k)): v
                for k, v in sorted(self.joint.items())},
        }


def pick_lines(rng, used, count, *, base=0x0100_0000, span=1 << 18,
               distinct_l1_sets=True, avoid_l1_sets=()):
    """Cold, never-used lines in the cacheable region below the MMIO window."""
    lines, sets = [], set(avoid_l1_sets)
    while len(lines) < count:
        line = (base + rng.randrange(span) * 64) & 0xFFFF_FFC0
        l1_set = (line >> 6) & 0x7F
        if line in used or (distinct_l1_sets and l1_set in sets):
            continue
        lines.append(line)
        sets.add(l1_set)
        used.add(line)
    return lines


def seeds(prefix, default_count, default_base):
    count = int(os.environ.get(f"{prefix}_SEED_COUNT", str(default_count)))
    base = int(os.environ.get(f"{prefix}_BASE_SEED", str(default_base)), 0)
    if not 1 <= count <= 1000:
        raise ValueError(f"{prefix}_SEED_COUNT must be in [1, 1000]")
    return [base + index for index in range(count)]
