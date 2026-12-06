# v1.3 逐出竞态诊断证据

来自本地保留的 pre-fix dense-set 波形重放和独立 SV 对照日志。修复见提交 da2a7d6，发布回归仍以 v1.3.2 Manifest 为准。 [修复](https://github.com/cwu766485-ctrl/nutshell_cache/commit/da2a7d68805c38e74f3f3d1f3cb3d8313059a153) · [发布清单](../../../../reports/release_v1.3.2/manifest.json)

- [六个失败 seed](pre-fix-seeds.csv) 保留 timeout 诊断结果及原日志/波形哈希。
- [seed 127442835703 波形](seed-127442835703.fst) 为两路请求已接收且均未完成的样本。
- [seed 103552913782 波形](seed-103552913782.fst) 为 operation 83 触发 protocol error 的样本。
- [定向前后日志摘录](directed-log-excerpts.txt) 保留 pre-fix skew=-2 挂起及两个 post-fix 检查通过的实际记录。
