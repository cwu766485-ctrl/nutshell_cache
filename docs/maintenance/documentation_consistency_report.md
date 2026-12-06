# 文档一致性与证据校验

- 发布清单绑定 35ab4963eb2e8b7ee5198028f94b2a5c76cc623c。该 tested commit 是 0fae89a 发布证据的祖先，两者的 RTL 树相同。工具核对 Manifest、Raw/Adjusted 数值、FSM 状态和源码指纹。
- RTL 核对了 128×4 L1、512×8 L2、64 B line、4 位 ID、四个 Context 和 AXI 槽、MMIO 窗口和 AXI burst 常量。`rtl/Coherence.files.f` 与 `rtl/NutShellCacheIp.files.f` 全部路径存在。
- V1.4 在 `nutshell_v1.4_soft_ip_preparation` 分支新增 `NutShellCacheIpTop` 与 `SramSpWrapper`（10×`4096×64`），对应 `rtl/` 源文件按 V1.4 变更；`reports/release_v1.3.2/SHA256SUMS` 中全部非 `rtl/` 冻结发布证据与 `rtl/README.md` 保持 100% 字节一致。
- 建立 12 个独立 Block Testplan 的逐文件保留检查，原有正文、ID 和 checker 映射完整保留。四个合并的全系统/历史计划检查 ID 集合。文档命令从 Makefile 核对目标。
- GitHub refs 验证了 main、v1.4 和两个 v1.3.2 Tag，首页 CI badge 指向 main。历史 Tag 和 Product RTL、验证源码、Formal property、Makefile 及 CI 均保持基线。
- v1.3.2 SHA256 清单全部通过。冻结 FSM 摘要原来链接到 transition_matrix.csv，其维护版入口已改用 fsm_transition_matrix.csv，摘要字节保持不变。
- v1.3 历史清单在基线已经有两项 mismatch，分别是 reports/final/rtl_coverage_signoff.md 和 reports/final/verification_signoff.md。旧清单与历史结论原样保留。旧逐 dataset 门禁继续按自身提交和策略解读。
- 旧逐 dataset 指纹包含 docs/cache.md 和 Block README/Testplan。文档整理会改变重新生成的旧策略指纹，冻结发布包的 SHA256 和历史测试绑定由独立校验保证。

```bash
python3 docs/maintenance/check_documentation.py --online
sha256sum -c reports/release_v1.3.2/SHA256SUMS
git diff --check
```

[机器检查输出](documentation_link_check.json) · [发布证据说明](../../reports/README.md)
