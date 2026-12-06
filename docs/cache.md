# NutShell Cache 微架构规格入口

当前规格以 [v1.3.2 产品规格](design/SPECIFICATION.md) 为准。默认每核 32 KiB L1D，连接 256 KiB inclusive L2 和四个目录 context。L1 支持受限读 hit-under-miss 和一个 secondary read miss，Grant 支持 critical-word-first 和 early restart。

接口、握手、地址映射、stale Upgrade/Put 及验证追溯均在规格中维护。模块归属和构建见 [RTL 架构](design/RTL_ARCHITECTURE.md)。旧逐数据集工具将本路径纳入指纹，文档修改会改变该工具的新指纹。历史测量继续绑定其原测试提交。
