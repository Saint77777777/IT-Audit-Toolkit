# 更新日志

本项目的所有重要变更将记录在此文件中。

格式基于 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)，
版本号遵循 [语义化版本](https://semver.org/lang/zh-CN/)。

## [2.0.0] - 2026-12-26

### 新增

- **模块 04：AD 安全组权限审计**（`scripts/04_AD_Group_Permission_Audit.ps1`）
  - 账号 × 安全组完整对应关系导出（`Group_Membership_*.csv`）
  - 高权限账号清单，按最高权限级别标注（`Privileged_Accounts_*.csv`）
  - 支持模拟 CSV 与真实 AD 查询（`-UseActiveDirectory`，需 RSAT）两种模式
  - 成员引用了不存在账号时输出 `Missing_Accounts_*.csv`
- **模块 05：高权限账号风险审计**（`scripts/05_Privileged_Account_Risk_Audit.ps1`）
  - R1 普通用户加入高权限组（High）
  - R2 高权限账号长期未登录（High，阈值 `-InactiveDays` 可调）
  - R3 已禁用但仍有权限记录（Medium）
  - R4 服务账号缺少负责人信息（Medium，`-ServicePatterns` 可调）
- **模块 06：账号与资产交叉核对**（`scripts/06_Account_Asset_Reconciliation.ps1`）
  - R1 离职员工账号仍启用（High）
  - R2 账号没有对应员工（Medium，服务账号豁免）
  - R3 账号与设备登记人员不一致（Medium）
  - R4 资产分配给未知员工（Medium）
  - R5 一个员工拥有多个账号（Low）
- **模块 07：Linux 用户与 sudo 权限审计**（`scripts/07_Linux_User_Privilege_Audit.sh`）
  - 本地用户清单 + UID 0 / sudo 组 / sudoers 只读检查
  - 认证日志异常统计，严格按天数过滤（含旧格式 syslog 时间戳兼容）
  - 全程只读，不修改任何账号、组或 sudoers 配置
- **模块 08：统一风险报告生成器**（`scripts/08_Audit_Report_Generator.py`，Python 标准库）
  - 汇总模块 02/04/05/06/07 输出，统一五级风险分级（Critical / High / Medium / Low / Review）
  - 输出 `Risk_Findings.csv`（排序编号）、`Audit_Summary.csv`（按模块统计）、`Audit_Report.html`（自包含样式）
  - 内置 Windows 统一规则：已禁用账号 4624 登录成功（High）、同一账号 4625 达阈值（Medium，默认 5）
  - 输入支持文件 / 目录 / 通配符，自动选取最新输出；缺失来源回退模拟数据并明确列出
- **模拟数据**：共享一套模拟组织（8 账号、10 安全组、17 条成员关系、5 员工、6 资产、20 条 Windows 事件、5 个 Linux 账号），模块 04-08 无需 AD 域即可演示
- **测试用例文档** `TEST_CASES.md`：模块 04-08 共 33 个用例 + 3 个 V1.0 回归用例，全部通过
- **演示报告** `reports/summary/`：由纯模拟数据生成的 `Risk_Findings.csv`、`Audit_Summary.csv`、`Audit_Report.html`

### 修复

- 模块 05/06：泛型 `List[T]` 集合在 Windows PowerShell 5.1 下 `@()` 包装抛 `ArgumentException`，改为原生数组
- 模块 07：`UID0_COUNT` 变量名笔误导致 `set -u` 下 unbound variable
- 模块 08：输入严重级别非法时归入 Review 而非崩溃

### 变更

- `data/sample_accounts.csv` 扩展至 8 账号，新增 `EmployeeID` / `Description` / `Owner` 列（模块 01 向后兼容）
- `.gitignore` 增加 `reports/linux_logs/Linux_*.csv`（本机真实账号信息不入库）
- 含中文的 `.ps1` 与 `data/*.csv` 统一采用 UTF-8 BOM（PowerShell 5.1 与 Excel 兼容）

## [1.0.0] - 2026-12-23

### 新增

- **模块 01：Windows / AD 账号审计**（`scripts/01_AD_Account_Audit.ps1`）
  - 账号信息导出、启用/禁用状态、最后登录时间、未活动账号初步筛选（`-InactiveDays`，默认 90 天）
  - 支持模拟 CSV 与真实 AD 查询（`-UseActiveDirectory`）
- **模块 02：Windows 安全日志收集**（`scripts/02_Windows_Security_Audit.ps1`）
  - 4624 / 4625 / 4720 / 4722 / 4725 / 4726 事件收集与字段解析
  - 事件明细 CSV + 统计 CSV，支持 `wevtutil` 导出原始 EVTX
- **模块 03：Linux 认证日志收集**（`scripts/03_Linux_Auth_Audit.sh`）
  - 兼容 `/var/log/auth.log` 与 systemd journal（journalctl）
  - SSH 登录、认证失败、sudo 操作提取，`last -F` 登录历史汇总
- 模拟数据 `sample_accounts.csv`（6 账号）、`sample_events.csv`
- 运行截图 6 张、README 完整文档、MIT License
