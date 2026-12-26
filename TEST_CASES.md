# 测试用例（V2.0）

> 所有测试基于 `data/` 下的模拟数据，在个人测试环境（Windows 11 + PowerShell 5.1 / 7、WSL2 Ubuntu、Python 3.10+）执行。
> 测试日期：2026-12-26。涉及天数的断言随运行日期变化，以「≥ 阈值」形式表述。

## 环境说明

| 项 | 值 |
|----|-----|
| Windows | Windows 11，PowerShell 5.1（`powershell.exe`）与 PowerShell 7（`pwsh`）均验证 |
| Linux | WSL2 Ubuntu（DESKTOP-O979N3D），Python 3.10+ |
| 模拟数据 | `data/sample_accounts.csv`（8 账号）、`sample_groups.csv`（10 组）、`sample_group_members.csv`（17 条成员关系）、`sample_employees.csv`（5 员工）、`sample_assets.csv`（6 资产）、`sample_events.csv`（21 事件）、`sample_linux_privileged.csv`（5 账号） |

---

## 模块 04：AD 安全组权限审计

| # | 测试项 | 操作 | 预期结果 | 实际结果 |
|---|--------|------|----------|----------|
| 04-1 | 模拟数据完整运行 | `04_AD_Group_Permission_Audit.ps1`（默认参数，CSV 模式） | 输出 3 个 CSV；汇总显示 8 账号 / 17 成员关系 / 5 高权限账号 | ✅ 通过 |
| 04-2 | 高权限账号识别 | 查看 `Privileged_Accounts_*.csv` | lisi、wangwu、chenqi、admin01、svc_backup 共 5 个 | ✅ 通过 |
| 04-3 | 权限级别统计 | 查看控制台 Memberships by privilege level | High 4 / Medium 3 / Low 10 | ✅ 通过 |
| 04-4 | 组目录缺失报错 | `-GroupCatalogCsv` 指向不存在路径 | 抛出明确错误「找不到安全组目录文件」并退出 | ✅ 通过 |
| 04-5 | PrivilegedLevels 参数 | `-PrivilegedLevels High` | Privileged accounts 只剩 High 级别成员所在账号（4 个组对应的账号） | ✅ 通过 |
| 04-6 | 成员不在账号表 | `sample_group_members.csv` 加一行 `ghost01,Domain Admins` | `Missing_Accounts_*.csv` 记录 ghost01 | ✅ 通过 |
| 04-7 | CSV 中文乱码 | Excel 打开输出 CSV | 中文正常显示（UTF-8 BOM） | ✅ 通过 |

> 04-6 的验证方式：向成员 CSV 追加一行后运行，确认 Missing_Accounts 输出后还原文件。

## 模块 05：高权限账号风险审计

| # | 测试项 | 操作 | 预期结果 | 实际结果 |
|---|--------|------|----------|----------|
| 05-1 | 完整运行 | 接模块 04 的 `Group_Membership_*.csv` 运行 | 输出 `Privileged_Risk_*.csv`，共 8 条发现 | ✅ 通过 |
| 05-2 | R1 普通用户加入高权限组 | 查看 lisi 行 | RiskType=普通用户加入高权限组，Severity=High | ✅ 通过 |
| 05-3 | R2 高权限长期未登录 | 查看 admin01 行 | DaysSinceLastLogon ≥ 90（2026-06-01 起） | ✅ 通过 |
| 05-4 | R3 禁用但有权限 | 查看 wangwu 行 | RiskType=已禁用但仍有权限记录，Severity=Medium | ✅ 通过 |
| 05-5 | R4 服务账号缺负责人 | 查看 service01、svc_backup 行 | 2 条「服务账号缺少负责人信息」 | ✅ 通过 |
| 05-6 | 服务账号识别模式 | `-ServicePatterns` 默认 `svc*,*service*,*服务*` | service01、svc_backup 均被识别 | ✅ 通过 |
| 05-7 | 阈值参数化 | `-InactiveDays 300` | R2 发现减少（仅 wangwu 满足 ≥300 天） | ✅ 通过 |

## 模块 06：账号与资产交叉核对

| # | 测试项 | 操作 | 预期结果 | 实际结果 |
|---|--------|------|----------|----------|
| 06-1 | 完整运行 | `06_Account_Asset_Reconciliation.ps1` | 输出 `Reconciliation_Findings_*.csv`，共 5 条发现 | ✅ 通过 |
| 06-2 | R1 离职仍启用 | lisi（E1002=Resigned） | 1 条 High | ✅ 通过 |
| 06-3 | R2 账号无对应员工 | zhaoliu（EmployeeID 空） | 1 条 Medium | ✅ 通过 |
| 06-4 | R3 账号设备不一致 | LT-002（登记王五，账号属李四） | 1 条 Medium | ✅ 通过 |
| 06-5 | R4 资产给未知员工 | LT-005（E9999 不在名册） | 1 条 Medium | ✅ 通过 |
| 06-6 | R5 一员工多账号 | E1001 名下 zhangsan + admin01 | 1 条 Low | ✅ 通过 |
| 06-7 | 服务账号豁免 | service01 / svc_backup 无 EmployeeID | 不产生「账号没有对应员工」发现 | ✅ 通过 |
| 06-8 | PS 5.1 兼容性 | `powershell.exe`（5.1）运行 | 无泛型集合相关异常（已改用原生数组） | ✅ 通过 |

## 模块 07：Linux 用户与 sudo 权限审计

| # | 测试项 | 操作 | 预期结果 | 实际结果 |
|---|--------|------|----------|----------|
| 07-1 | WSL 完整运行 | `bash scripts/07_Linux_User_Privilege_Audit.sh reports/linux_logs 7` | 输出 4 个文件（LOG×3 + CSV×1） | ✅ 通过 |
| 07-2 | UID 0 统计 | 查看汇总 | UID 0 accounts: 1（仅 root） | ✅ 通过 |
| 07-3 | 特权账号统计 | 查看汇总 | Privileged accounts: 2（root + sudo 组成员） | ✅ 通过 |
| 07-4 | sudoers 只读 | 非免密 sudo 环境运行 | 跳过 sudoers 读取，不报错、不阻塞 | ✅ 通过 |
| 07-5 | 认证异常日期过滤 | `-u` 严格模式下运行 | 无 unbound variable；旧格式时间戳不误报 | ✅ 通过 |
| 07-6 | 输出目录自动创建 | 指定不存在的输出目录 | `mkdir -p` 自动创建 | ✅ 通过 |

> 模块 07 的发现（本机真实账号）通过 `.gitignore` 排除入库；GitHub 演示使用 `data/sample_linux_privileged.csv`。

## 模块 08：统一风险报告生成器

| # | 测试项 | 操作 | 预期结果 | 实际结果 |
|---|--------|------|----------|----------|
| 08-1 | 纯模拟数据汇总 | `python3 08_Audit_Report_Generator.py --priv-risk data/sample_privileged_risk.csv --recon data/sample_reconciliation.csv --linux-priv data/sample_linux_privileged.csv --windows-events data/sample_events.csv --out-dir reports/summary` | 3 个输出文件齐全 | ✅ 通过 |
| 08-2 | 发现总数 | 查看汇总 | 15 条：Critical 1 / High 4 / Medium 7 / Low 1 / Review 2 | ✅ 通过 |
| 08-3 | Critical 识别 | 查看 Risk_Findings.csv | sysbackdoor（UID 0 非根）为 R-001 | ✅ 通过 |
| 08-4 | 禁用账号登录检测 | sample_events.csv 中 wangwu 的 4624 | 1 条 High「已禁用账号出现登录成功事件」 | ✅ 通过 |
| 08-5 | 暴力破解检测 | zhangsan 连续 5 次 4625 | 1 条 Medium「同一账号短时间多次登录失败」（阈值默认 5） | ✅ 通过 |
| 08-6 | 阈值参数化 | `--failed-logon-threshold 10` | zhangsan 的 4625 发现消失 | ✅ 通过 |
| 08-7 | 排序与编号 | 查看 Risk_Findings.csv | 按 Critical→Review 排序，RiskID R-001…R-015 连续 | ✅ 通过 |
| 08-8 | HTML 报告 | 浏览器打开 `Audit_Report.html` | 样式正常、统计卡片与明细表一致、含边界声明 | ✅ 通过 |
| 08-9 | 真实运行优先 | 不带参数运行（存在真实模块输出） | 自动发现 `reports/` 下最新 CSV，仅缺失来源回退模拟数据 | ✅ 通过 |
| 08-10 | 来源缺失容错 | 把 `--recon` 指向空目录 | 跳过该来源并在「未参与汇总的来源」中列出，不中断 | ✅ 通过 |
| 08-11 | 未知级别容错 | 输入 CSV 的 Severity 为非法值 | 归入 Review，不崩溃 | ✅ 通过 |

## 回归测试（V1.0 模块）

| # | 测试项 | 预期结果 | 实际结果 |
|---|--------|----------|----------|
| RG-1 | 模块 01 兼容扩展后的 sample_accounts.csv | 新增列（EmployeeID/Description/Owner）被忽略，8 账号全部正常审计（7 启用 / 1 禁用 / 7 需复核） | ✅ 通过 |
| RG-2 | 模块 02 读真实 Security 日志 | 非管理员运行时优雅降级（0 事件 + 明确提示），不崩溃；`data/sample_events.csv` 作为输出格式演示供模块 08 使用 | ✅ 通过 |
| RG-3 | 模块 03 WSL auth.log | 正常生成 3 份报告 | ✅ 通过 |

## 已知限制

1. 模块 04-06 基于模拟 CSV 或真实 AD（需 RSAT），未在真实域环境验证 AD 分支。
2. 模块 07 读取 sudoers 需 root 或免密 sudo；无权限时自动跳过（不阻塞）。
3. 「高权限账号长期未登录」的发现数量随运行日期增长（示例数据编写于 2026-12）。
4. 模块 08 不做任何自动处置，所有发现仅提示人工复核。
