# IT Account & Security Log Audit Toolkit

> 企业 IT 账号与安全日志审计工具集 · V2.0
>
> A personal toolkit for Windows/AD account inventory, permission audit, account-asset reconciliation, and security log collection on Windows & Linux — built with PowerShell, Bash and Python.

个人学习项目：用 PowerShell、Bash 和 Python 搭建 Windows/AD 账号信息盘点、权限审计、账号-资产交叉核对与 Windows/Linux 安全日志收集工具集。

> 仅用于个人学习与简历展示，使用模拟数据和本地虚拟机，不涉及任何企业生产环境。

## 目录结构

```
IT-Audit-Toolkit/
├── scripts/
│   ├── 01_AD_Account_Audit.ps1          # 模块一：Windows / AD 账号审计
│   ├── 02_Windows_Security_Audit.ps1    # 模块二：Windows 安全日志收集
│   ├── 03_Linux_Auth_Audit.sh           # 模块三：Linux 认证日志收集
│   ├── 04_AD_Group_Permission_Audit.ps1 # 模块四：AD 安全组权限审计（V2.0）
│   ├── 05_Privileged_Account_Risk_Audit.ps1  # 模块五：高权限账号风险审计（V2.0）
│   ├── 06_Account_Asset_Reconciliation.ps1   # 模块六：账号与资产交叉核对（V2.0）
│   ├── 07_Linux_User_Privilege_Audit.sh # 模块七：Linux 用户与 sudo 权限审计（V2.0）
│   └── 08_Audit_Report_Generator.py     # 模块八：统一风险报告生成器（V2.0）
├── data/
│   ├── sample_accounts.csv              # 模拟账号数据（8 个账号，含 EmployeeID/Owner）
│   ├── sample_groups.csv                # 模拟安全组目录（10 个组，含权限级别）
│   ├── sample_group_members.csv         # 模拟组成员关系（17 条）
│   ├── sample_employees.csv             # 模拟员工名册（5 名员工，含离职状态）
│   ├── sample_assets.csv                # 模拟资产台账（6 台设备）
│   ├── sample_events.csv                # 模拟 Windows 安全事件（20 条）
│   ├── sample_linux_privileged.csv      # 模拟 Linux 账号权限数据（5 个账号）
│   ├── sample_privileged_risk.csv       # 模拟模块五输出（5 条风险）
│   └── sample_reconciliation.csv        # 模拟模块六输出（5 条发现）
├── reports/
│   ├── accounts/                        # 账号 / 权限 / 核对报告输出目录
│   ├── windows_logs/                    # Windows 日志报告输出目录
│   ├── linux_logs/                      # Linux 日志报告输出目录
│   └── summary/                         # V2.0 统一风险报告输出目录
├── screenshots/                         # 运行截图
├── TEST_CASES.md                        # V2.0 测试用例（36 个，全部通过）
├── CHANGELOG.md                         # 更新日志
├── .gitattributes
├── .gitignore
├── LICENSE
└── README.md
```

## 项目功能

### 模块一：Windows / AD 账号审计（`scripts/01_AD_Account_Audit.ps1`）

- 用户账号信息导出（模拟 CSV 数据或真实 AD 查询）
- 账号启用 / 禁用状态检查
- 最后登录时间分析
- 长期未活动账号初步筛选（默认 90 天阈值，可参数化）
- 输出完整审计 CSV 与「需人工复核账号」CSV

### 模块二：Windows 安全日志收集（`scripts/02_Windows_Security_Audit.ps1`）

重点 Event ID：

| Event ID | 含义 |
|----------|------|
| 4624 | 登录成功 |
| 4625 | 登录失败 |
| 4720 | 创建用户 |
| 4722 | 启用用户 |
| 4725 | 禁用用户 |
| 4726 | 删除用户 |

- 按时间范围（默认 7 天）、事件 ID、最大条数参数化收集
- 解析事件 XML，提取 `TargetUser` / `SubjectUser` / `IpAddress` / `LogonType` / `Status` 等关键字段
- 输出事件明细 CSV + 事件统计 CSV，支持通过 `wevtutil` 导出原始 EVTX

### 模块三：Linux 认证日志收集（`scripts/03_Linux_Auth_Audit.sh`）

- 兼容传统 `/var/log/auth.log` 与 `systemd journal`（journalctl）两种日志来源
- 提取 SSH 登录、认证失败、sudo 操作记录
- 汇总 Linux 登录历史（`last -F`）
- 按时间戳生成日志报告文件

### 模块四：AD 安全组权限审计（`scripts/04_AD_Group_Permission_Audit.ps1`）`V2.0`

- 账号 × 安全组完整对应关系导出（`Group_Membership_<时间戳>.csv`）
- 高权限账号清单，按最高权限级别标注 High / Medium / Low（`Privileged_Accounts_<时间戳>.csv`）
- 安全组目录定义权限级别（`sample_groups.csv`：Domain Admins / Enterprise Admins / Administrators / Account Operators = High）
- 成员引用了账号表中不存在的账号时输出 `Missing_Accounts_<时间戳>.csv`
- 支持模拟 CSV 与真实 AD 查询两种模式

### 模块五：高权限账号风险审计（`scripts/05_Privileged_Account_Risk_Audit.ps1`）`V2.0`

| 规则 | 风险类型 | 级别 |
|------|----------|------|
| R1 | 普通用户加入高权限组（非 IT 部门 + High 级别组） | High |
| R2 | 高权限账号长期未登录（默认 ≥ 90 天） | High |
| R3 | 已禁用但仍有权限记录 | Medium |
| R4 | 服务账号缺少负责人信息（匹配 `svc*` / `*service*` / `*服务*`） | Medium |

- 输出 `Privileged_Risk_<时间戳>.csv`，每条发现含风险详情与复核建议
- 风险类型按数量汇总展示

### 模块六：账号与资产交叉核对（`scripts/06_Account_Asset_Reconciliation.ps1`）`V2.0`

| 规则 | 发现类型 | 级别 |
|------|----------|------|
| R1 | 离职员工账号仍启用 | High |
| R2 | 账号没有对应员工（服务账号豁免） | Medium |
| R3 | 账号与设备登记人员不一致 | Medium |
| R4 | 资产分配给未知员工 | Medium |
| R5 | 一个员工拥有多个账号 | Low |

- 交叉核对三方数据：账号表 × 员工名册 × 资产台账
- 输出 `Reconciliation_Findings_<时间戳>.csv`

### 模块七：Linux 用户与 sudo 权限审计（`scripts/07_Linux_User_Privilege_Audit.sh`）`V2.0`

- 本地用户清单（`/etc/passwd`）与 UID 0 账号检查
- sudo / wheel / admin 组成员识别
- sudoers 授权配置只读读取（需 root 或免密 sudo，无权限时自动跳过）
- 认证日志异常统计（`Failed password` / `Invalid user`），严格按天数过滤
- 输出 4 个文件：完整报告 LOG、特权账号 CSV、sudoers LOG、认证异常 LOG
- **全程只读**，不修改任何账号、组或 sudoers 配置

### 模块八：统一风险报告生成器（`scripts/08_Audit_Report_Generator.py`）`V2.0`

- 汇总模块 02 / 04 / 05 / 06 / 07 的输出，统一五级风险分级：

| 级别 | 含义 |
|------|------|
| Critical | 需立即处理（UID 0 非根账号等） |
| High | 高风险（离职未回收、普通用户持高权限、特权账号长期未登录、禁用账号仍有登录） |
| Medium | 中风险（权限残留、资产不一致、服务账号缺负责人、暴力破解迹象） |
| Low | 低风险（多账号） |
| Review | 信息项（sudo 成员、特权账号基线） |

- 内置 Windows 统一规则：已禁用账号出现 4624 登录成功（High）、同一账号 4625 达到阈值（Medium，默认 5 次，`--failed-logon-threshold` 可调）
- 输出三个文件：
  - `Risk_Findings.csv` —— 全部发现按严重级别排序并编号（R-001…）
  - `Audit_Summary.csv` —— 各模块发现数量按级别统计
  - `Audit_Report.html` —— 自包含样式的 HTML 报告，可直接浏览器打开
- 输入支持文件 / 目录 / 通配符，自动选取最新输出文件；缺失来源回退 `data/` 模拟数据并在报告中列出

## 技术栈

PowerShell、Active Directory PowerShell Module、Windows Event Log、Windows 安全审核策略（auditpol）、Bash、Ubuntu / WSL2、journalctl、Python 3（仅标准库）、CSV / EVTX / HTML。

## 快速开始

### 0. 克隆项目

```powershell
git clone https://github.com/Saint77777777/IT-Audit-Toolkit.git
cd IT-Audit-Toolkit
```

> 脚本默认输入 / 输出路径为 `$HOME\IT-Audit-Toolkit`（Windows）与 `$HOME/IT-Audit-Toolkit`（Linux）。
> 克隆到其他位置时，可通过参数显式指定路径（下文示例均以项目根目录内相对路径运行）。

### 1. 账号审计（模拟数据，无需 AD 域，开箱即用）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\01_AD_Account_Audit.ps1 -InputCsv .\data\sample_accounts.csv -OutputDir .\reports\accounts
```

修改未活动天数阈值为 60 天：

```powershell
.\scripts\01_AD_Account_Audit.ps1 -InputCsv .\data\sample_accounts.csv -InactiveDays 60
```

### 2. Windows 安全日志收集（需在**管理员** PowerShell 中运行）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\02_Windows_Security_Audit.ps1 -Days 7
```

只收集登录成功 / 失败事件：

```powershell
.\scripts\02_Windows_Security_Audit.ps1 -EventIds 4624,4625
```

### 3. Linux 认证日志收集（WSL2 / Ubuntu）

```bash
chmod +x scripts/03_Linux_Auth_Audit.sh
./scripts/03_Linux_Auth_Audit.sh "$HOME/IT-Audit-Toolkit/reports/linux_logs" 7
```

### 4. AD 安全组权限审计（V2.0，模拟数据无需 AD 域）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\04_AD_Group_Permission_Audit.ps1 `
    -AccountsCsv .\data\sample_accounts.csv `
    -GroupCatalogCsv .\data\sample_groups.csv `
    -MembershipCsv .\data\sample_group_members.csv `
    -OutputDir .\reports\accounts
```

真实 AD 查询（需 RSAT 与有权限的测试域）：

```powershell
.\scripts\04_AD_Group_Permission_Audit.ps1 -UseActiveDirectory
```

### 5. 高权限账号风险审计（V2.0）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\05_Privileged_Account_Risk_Audit.ps1 `
    -AccountsCsv .\data\sample_accounts.csv `
    -MembershipCsv .\reports\accounts\Group_Membership_<时间戳>.csv `
    -GroupCatalogCsv .\data\sample_groups.csv `
    -OutputDir .\reports\accounts
```

### 6. 账号与资产交叉核对（V2.0）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\06_Account_Asset_Reconciliation.ps1 `
    -AccountsCsv .\data\sample_accounts.csv `
    -EmployeesCsv .\data\sample_employees.csv `
    -AssetsCsv .\data\sample_assets.csv `
    -OutputDir .\reports\accounts
```

### 7. Linux 用户与 sudo 权限审计（V2.0，WSL2 / Ubuntu）

```bash
chmod +x scripts/07_Linux_User_Privilege_Audit.sh
./scripts/07_Linux_User_Privilege_Audit.sh reports/linux_logs 7
```

### 8. 统一风险报告生成器（V2.0，Python 3 标准库）

```bash
# 方式一：自动发现 reports/ 下各模块的最新输出（推荐，接在模块 04-07 之后运行）
python3 scripts/08_Audit_Report_Generator.py --out-dir reports/summary

# 方式二：直接使用模拟数据（开箱即用）
python3 scripts/08_Audit_Report_Generator.py \
    --accounts data/sample_accounts.csv \
    --priv-risk data/sample_privileged_risk.csv \
    --recon data/sample_reconciliation.csv \
    --linux-priv data/sample_linux_privileged.csv \
    --windows-events data/sample_events.csv \
    --out-dir reports/summary
```

运行完成后打开 `reports/summary/Audit_Report.html` 查看统一审计报告。

## 参数说明

### `01_AD_Account_Audit.ps1`

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `-InputCsv` | `$HOME\IT-Audit-Toolkit\data\sample_accounts.csv` | 输入账号 CSV 路径 |
| `-OutputDir` | `$HOME\IT-Audit-Toolkit\reports\accounts` | 报告输出目录 |
| `-InactiveDays` | `90` | 未活动天数筛选阈值 |
| `-UseActiveDirectory` | （开关） | 使用真实 AD 查询替代 CSV（需 RSAT 及有权限的测试域） |

### `02_Windows_Security_Audit.ps1`

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `-OutputDir` | `$HOME\IT-Audit-Toolkit\reports\windows_logs` | 报告输出目录 |
| `-Days` | `7` | 收集最近多少天的事件 |
| `-EventIds` | `4624,4625,4720,4722,4725,4726` | 收集的事件 ID 列表 |
| `-MaxEvents` | `10000` | 最多处理多少条事件 |
| `-ExportRawEvtx` | （开关） | 是否导出原始 EVTX 文件 |

### `03_Linux_Auth_Audit.sh`

| 位置参数 | 默认值 | 说明 |
|----------|--------|------|
| `$1` | `$HOME/IT-Audit-Toolkit/reports/linux_logs` | 日志输出目录 |
| `$2` | `7` | 收集天数（journalctl 分支按此过滤） |

### `04_AD_Group_Permission_Audit.ps1`

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `-AccountsCsv` | `$HOME\IT-Audit-Toolkit\data\sample_accounts.csv` | 账号盘点 CSV |
| `-GroupCatalogCsv` | `$HOME\IT-Audit-Toolkit\data\sample_groups.csv` | 安全组目录 CSV（GroupName/GroupType/PrivilegeLevel） |
| `-MembershipCsv` | `$HOME\IT-Audit-Toolkit\data\sample_group_members.csv` | 组成员关系 CSV（SamAccountName/GroupName） |
| `-OutputDir` | `$HOME\IT-Audit-Toolkit\reports\accounts` | 报告输出目录 |
| `-PrivilegedLevels` | `High,Medium` | 视为「高权限」的级别 |
| `-UseActiveDirectory` | （开关） | 使用真实 AD 查询替代模拟 CSV |
| `-AdHighGroups` | `Domain Admins, Enterprise Admins, Administrators, Account Operators` | AD 模式下视为 High 的组 |
| `-AdMediumGroups` | `Backup Operators, Server Operators` | AD 模式下视为 Medium 的组 |

### `05_Privileged_Account_Risk_Audit.ps1`

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `-AccountsCsv` | `$HOME\IT-Audit-Toolkit\data\sample_accounts.csv` | 账号盘点 CSV |
| `-MembershipCsv` | `$HOME\IT-Audit-Toolkit\reports\accounts` 下最新 `Group_Membership_*.csv` | 模块四输出的成员关系 CSV |
| `-GroupCatalogCsv` | `$HOME\IT-Audit-Toolkit\data\sample_groups.csv` | 安全组目录 CSV |
| `-OutputDir` | `$HOME\IT-Audit-Toolkit\reports\accounts` | 报告输出目录 |
| `-InactiveDays` | `90` | 高权限账号长期未登录阈值 |
| `-ServicePatterns` | `svc*,*service*,*服务*` | 服务账号识别模式（逗号分隔通配符） |
| `-PrivilegedLevels` | `High,Medium` | 参与风险审计的权限级别 |

### `06_Account_Asset_Reconciliation.ps1`

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `-AccountsCsv` | `$HOME\IT-Audit-Toolkit\data\sample_accounts.csv` | 账号盘点 CSV |
| `-EmployeesCsv` | `$HOME\IT-Audit-Toolkit\data\sample_employees.csv` | 员工名册 CSV（EmployeeID/EmploymentStatus） |
| `-AssetsCsv` | `$HOME\IT-Audit-Toolkit\data\sample_assets.csv` | 资产台账 CSV（AssetTag/AssignedEmployeeID/AssignedTo） |
| `-OutputDir` | `$HOME\IT-Audit-Toolkit\reports\accounts` | 报告输出目录 |
| `-ServicePatterns` | `svc*,*service*,*服务*` | 服务账号识别模式 |

### `07_Linux_User_Privilege_Audit.sh`

| 位置参数 | 默认值 | 说明 |
|----------|--------|------|
| `$1` | `$HOME/IT-Audit-Toolkit/reports/linux_logs` | 报告输出目录 |
| `$2` | `7` | 认证日志异常分析的天数窗口 |

### `08_Audit_Report_Generator.py`

| 参数 | 默认值 | 说明 |
|------|--------|------|
| `--accounts` | `data/sample_accounts.csv` | 账号盘点 CSV（用于禁用账号状态判断） |
| `--priv-risk` | `reports/accounts` | 模块五输出目录或 `Privileged_Risk_*.csv` 文件 |
| `--recon` | `reports/accounts` | 模块六输出目录或 `Reconciliation_Findings_*.csv` 文件 |
| `--linux-priv` | `reports/linux_logs` | 模块七输出目录或 `Linux_Privileged_Accounts_*.csv` |
| `--windows-events` | `reports/windows_logs` | 模块二输出目录或 `Windows_Security_Audit_*.csv` |
| `--out-dir` | `reports/summary` | 报告输出目录 |
| `--failed-logon-threshold` | `5` | 同一账号登录失败次数阈值 |

> 指向目录或通配符时自动选取最新匹配文件；找不到真实运行输出时回退 `data/` 模拟数据（报告中会列出回退来源）。

## 示例输出

### 账号审计报告（基于 `data/sample_accounts.csv`，8 账号）

完整报告 `Account_Audit_<时间戳>.csv` 包含全部账号，复核报告 `Accounts_Review_<时间戳>.csv` 只包含需要人工复核的账号：

| SamAccountName | Enabled | LastLogonDate | DaysSinceLastLogon | AuditRemark |
|----------------|---------|---------------|--------------------|-------------|
| zhangsan | True | 2026-12-10 | 16 | Normal |
| lisi | True | 2026-08-01 | 147 | Potential inactive account - review required |
| wangwu | False | 2026-03-01 | 300 | Disable account |
| zhaoliu | True | （空） | （空） | No recorded logon - review required |
| chenqi | True | 2026-09-15 | 102 | Potential inactive account - review required |
| service01 | True | （空） | （空） | No recorded logon - review required |
| admin01 | True | 2026-06-01 | 208 | Potential inactive account - review required |
| svc_backup | True | （空） | （空） | No recorded logon - review required |

> `DaysSinceLastLogon` 随运行日期动态变化（示例运行于 2026-12-26）。示例数据编写于 2026-12，随时间推移，更多账号会逐步进入 90 天阈值 —— 这正是此类审计需要**定期运行**的原因。

### 高权限账号风险（模块五，`Privileged_Risk_*.csv`）

| SamAccountName | RiskType | SeveritySuggestion | RiskDetail |
|----------------|----------|--------------------|------------|
| lisi | 普通用户加入高权限组 | High | 非 IT 部门账号（Finance）出现在 High 级别组：Administrators |
| admin01 | 高权限账号长期未登录 | High | 高权限账号已经 208 天未登录（阈值 90 天） |
| wangwu | 已禁用但仍有权限记录 | Medium | 账号已禁用，但仍在高权限组中：Server Operators |
| service01 | 服务账号缺少负责人信息 | Medium | 服务账号 Owner 为空，无法确认责任归属 |
| svc_backup | 服务账号缺少负责人信息 | Medium | 服务账号 Owner 为空，无法确认责任归属 |

### 账号与资产核对（模块六，`Reconciliation_Findings_*.csv`）

| FindingType | SeveritySuggestion | 对象 | Details |
|-------------|--------------------|------|---------|
| 离职员工账号仍启用 | High | lisi | 员工 李四（E1002）状态为 Resigned，但其账号 lisi 仍为启用状态 |
| 账号没有对应员工 | Medium | zhaoliu | 账号 zhaoliu 的 EmployeeID 为空 |
| 账号与设备登记人员不一致 | Medium | LT-002 | 资产 LT-002 登记使用人为 王五，但员工 E1002 名下的账号为：lisi |
| 资产分配给未知员工 | Medium | LT-005 | 资产 LT-005（ThinkPad T14）登记给 E9999，但该员工不在员工名册中 |
| 一个员工拥有多个账号 | Low | zhangsan; admin01 | 员工 E1001（张三）名下有 2 个账号 |

### 统一风险报告（模块八，`Audit_Report.html`，基于纯模拟数据）

运行 `python3 scripts/08_Audit_Report_Generator.py --out-dir reports/summary` 后共 15 条发现：

| 级别 | 数量 | 代表发现 |
|------|------|----------|
| Critical | 1 | sysbackdoor：UID 0 非根账号（模拟后门账号） |
| High | 4 | lisi 普通用户加入高权限组；admin01 高权限长期未登录；lisi 离职仍启用；wangwu 禁用账号出现 4624 登录 |
| Medium | 7 | wangwu 禁用但有权限；service01 / svc_backup 服务账号缺负责人；zhaoliu 无对应员工；LT-002 账号设备不一致；LT-005 资产给未知员工；zhangsan 连续 5 次 4625 |
| Low | 1 | E1001 名下多账号（zhangsan + admin01） |
| Review | 2 | 高权限账号清单（信息项）；demo_admin sudo 组成员 |

报告含按模块统计表、按严重级别排序的风险明细表（含处置建议）与项目边界声明。

### Windows 事件统计（`data/sample_events.csv` 模拟数据演示格式）

汇总报告 `Event_Summary_<时间戳>.csv` 按事件 ID 聚合计数，格式如下：

| EventID | Count |
|---------|-------|
| 4624 | 7 |
| 4625 | 9 |
| 4720 | 1 |
| 4722 | 1 |
| 4725 | 1 |
| 4726 | 1 |

明细报告 `Windows_Security_Audit_<时间戳>.csv` 包含每条事件的 `TimeCreated`、`EventID`、`TargetUser`、`SubjectUser`、`IpAddress`、`LogonType`、`Status`、`SubStatus` 等字段。

> 登录事件中 `SubjectUser` 不一定就是实际登录的目标用户，应结合 `TargetUserName`、`IpAddress` 和 `LogonType` 分析。

### Linux 日志关键词

| 关键词 | 意义 |
|--------|------|
| `sudo` | 使用 sudo 的操作 |
| `sshd` | SSH 服务记录 |
| `Failed password` | SSH 密码认证失败 |
| `Accepted password` | SSH 密码认证成功 |
| `Accepted publickey` | SSH 公钥认证成功 |
| `Invalid user` | 使用不存在的账号尝试登录 |
| `authentication failure` | 认证失败 |

## 运行截图

以下截图在个人测试环境（本机 Windows + WSL2 Ubuntu）实际运行时截取，仅用于演示操作流程。

### V1.0

1. ![项目文件目录](./screenshots/01_project_structure.png)
2. ![运行账号审计脚本](./screenshots/02_account_audit_script.png)
3. ![账号审计 CSV 报告](./screenshots/03_account_audit_csv.png)
4. ![Windows 事件统计](./screenshots/04_windows_event_summary.png)
5. ![EVTX 原始日志导出](./screenshots/05_evtx_export.png)
6. ![Linux 认证日志审计](./screenshots/06_linux_auth_audit.png)

### V2.0

7. ![安全组权限审计](./screenshots/07_group_permission_audit.png)
8. ![高权限账号风险审计](./screenshots/08_privileged_risk_audit.png)
9. ![账号资产交叉核对](./screenshots/09_account_asset_reconciliation.png)
10. ![Linux 用户与 sudo 权限审计](./screenshots/10_linux_privilege_audit.png)
11. ![统一风险报告生成器](./screenshots/11_unified_report_generator.png)
12. ![HTML 统一审计报告](./screenshots/12_audit_report_html.png)

## 环境要求

- Windows 10/11 + PowerShell 5.1 / 7（模块一、二、四、五、六）
- 模块二：需以管理员身份读取 Security 日志；可通过 `auditpol /get /category:*` 检查审核策略
- 模块三、七：Ubuntu / WSL2，需存在 `/var/log/auth.log` 或 systemd journal
- 模块八：Python 3.8+（仅标准库，Windows / Linux 均可）
- AD 查询（`-UseActiveDirectory`）：需安装 RSAT Active Directory 模块，并在自己有权限的测试域中运行

## 常见问题

| 问题 | 可能原因 | 处理 |
|------|----------|------|
| `Get-ADUser` 无法识别 | 没有安装 AD 模块 | 安装 RSAT 或先用模拟 CSV |
| `Access is denied` | 没有读取权限 | 在个人测试环境使用授权账户 |
| `No events were found` | 没有对应事件或时间范围没有记录 | 检查审核策略和时间范围 |
| Security 日志无法读取 | 权限不足 | 在个人测试机以管理员身份运行 |
| `auth.log` 不存在 | Ubuntu 没有对应日志服务 | 尝试 journalctl |
| Linux 脚本不能执行 | 缺少执行权限 | `chmod +x` |
| CSV 中文乱码 | 编码或打开方式问题 | UTF-8 导出或通过 Excel 导入（V2.0 的 CSV 已带 BOM） |
| PowerShell 5.1 运行 V2.0 脚本报乱码/语法错误 | 文件被编辑工具去掉了 BOM | 确认 `.ps1` 为 UTF-8 with BOM |
| 模块 05/06 在 PS 5.1 报 `Argument types do not match` | 旧版本脚本使用泛型集合 | 已在 V2.0 修复，更新到最新代码 |
| 模块 07 提示 sudoers 无法读取 | 需要 root 或免密 sudo | 属预期行为，自动跳过不阻塞 |
| `python3` 未找到 | Windows 未安装 Python | 安装 Python 3.8+ 或使用 `python` 命令 |
| `LastLogonDate` 为空 | 没有记录或属性未更新 | 标记待复核 |

## 安全声明

- 所有测试均在个人电脑、虚拟机或自己有权限的测试环境进行。
- **禁止**在企业生产环境运行个人审计脚本；**禁止**擅自查询公司账号、收集日志；**禁止**导出公司真实账号、日志、IP、域名和资产信息；**禁止**将公司内部数据上传到个人 GitHub 或其他外部平台。
- `data/*.csv` 均为**模拟数据**：IP 地址使用 RFC 5737 文档保留地址段（`192.0.2.0/24`、`203.0.113.0/24`），不含任何真实信息。
- `reports/windows_logs`、`reports/linux_logs` 下的明细输出可能包含本机真实账号 / 主机信息，已通过 `.gitignore` 默认排除入库，仅保留统计性质示例与纯模拟数据生成的汇总报告。

## 项目边界（V2.0）

V1.0 已完成：账号信息盘点、账号启用 / 禁用状态查看、未活动账号初步筛选、Windows 登录和账号管理事件收集、Linux 认证日志收集、CSV / EVTX / LOG 输出。

V2.0 新增：安全组成员导出与高权限账号识别、高权限账号风险审计（四类规则）、账号-员工-资产三方交叉核对（五类规则）、Linux 用户与 sudo 权限只读审计、跨模块统一风险分级与 HTML 报告生成。

当前项目**不等于**完整 IAM 权限审计系统，尚未实现：业务系统实际权限（如数据库 / 云平台角色）、权限与岗位职责的自动匹配、权限申请 / 审批 / 复核 / 回收工作流、发现项自动处置（所有发现仅提示人工复核）、定时任务与告警通知。不能把本项目宣传成完整 IAM 权限审计平台。

## 当前进度

- [x] 目录结构 + 模拟账号 CSV
- [x] 模块一：Windows / AD 账号审计
- [x] 模块二：Windows 安全日志收集
- [x] 模块三：Linux 认证日志收集
- [x] README 完整版
- [x] InactiveDays 阈值练习（60 / 90 / 100）+ 启用且需复核账号导出
- [x] 运行截图（`screenshots/`，V1.0 六张 + V2.0 六张）
- [x] 模块四：AD 安全组权限审计（V2.0）
- [x] 模块五：高权限账号风险审计（V2.0）
- [x] 模块六：账号与资产交叉核对（V2.0）
- [x] 模块七：Linux 用户与 sudo 权限审计（V2.0）
- [x] 模块八：统一风险报告生成器 + HTML 报告（V2.0）
- [x] 共享模拟组织数据（账号 / 组 / 员工 / 资产 / 事件 / Linux 账号）
- [x] 测试用例文档 `TEST_CASES.md`（36 个用例全部通过）
- [x] 更新日志 `CHANGELOG.md`

## License

[MIT](./LICENSE)
