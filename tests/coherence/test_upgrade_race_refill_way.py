"""Racing Upgrades in a full L1 set must refill into the line's own way.

Regression for a hang found by the litmus suite: when both cores store to a
line they share in S, the losing core's copy is invalidated first and the
Directory answers its Upgrade with GRANT_DATA_M. The L1 refilled that data
into the replacement-policy way instead of the way that held the line; in a
full set that way holds another valid line, MesiL1Array never accepted the
refill and the core hung.
"""

from .support import *

L1_SET_STRIDE = 128 * 64  # 128 L1 sets of 64-byte lines


@case
async def test_python_upgrade_race_in_full_l1_set(coherent_env):
    dut, memory, _ = await coherent_env()
    cpu = DualCoreCpuDriver(dut)
    model = CoherenceScoreboard()
    base = 0x0377_0140
    lines = [base + way * L1_SET_STRIDE for way in range(4)]
    for addr in lines:
        model.seed_word(addr, memory.word(addr, (addr >> 3) & 7))

    async def share_all():
        # Both cores read every line: the L1 set is full and all lines are S.
        for addr in lines:
            results = await cpu.access_pair(CpuRequest(addr), CpuRequest(addr))
            model.observe(0, addr, response_data=results[0])
            model.observe(1, addr, response_data=results[1])
            assert results[0] == results[1] == model.word(addr)

    # The replacement pointer follows the fill order (it points back at way 0
    # after the four fills), so target the ways in reverse first: the losing
    # core's hit way then differs from its replacement way.
    for round_index, target in enumerate(lines[::-1] + lines):
        await share_all()
        value0 = 0x1000_0000_0000_0000 | (round_index << 8) | 0x01
        value1 = 0x2000_0000_0000_0000 | (round_index << 8) | 0x02
        await cpu.access_pair(CpuRequest(target, True, value0, 0x0F),
                              CpuRequest(target, True, value1, 0xF0))
        model.observe(0, target, write=True, write_data=value0, write_mask=0x0F)
        model.observe(1, target, write=True, write_data=value1, write_mask=0xF0)
        for core in (0, 1):
            readback = await cpu.access(core, target)
            assert readback == model.word(target), (
                f"round {round_index} core {core}: {readback:#x} != "
                f"{model.word(target):#x}")
            model.observe(core, target, response_data=readback)
        memory.snoop_data.assert_directory_matches(model, target)
    assert int(dut.protocol_error.value) == 0
    _record_model(model)
