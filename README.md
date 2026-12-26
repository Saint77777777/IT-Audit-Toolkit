# IT Account & Security Log Audit Toolkit

> 企业 IT 账号与安全日志审计工具集 · V1.0
>
> A personal toolkit for Windows/AD account inventory and security log collection on Windows & Linux — built with PowerShell and Bash.

个人学习项目：用 PowerShell 和 Bash 搭建 Windows/AD 账号信息盘点与 Windows/Linux 安全日志收集工具集。

> 仅用于个人学习与简历展示，使用模拟数据和本地虚拟机，不涉及任何企业生产环境。

## 目录结构

```
IT-Audit-Toolkit/
├── scripts/
│   ├── 01_AD_Account_Audit.ps1        # 模块一：Windows / AD 账号审计
│   ├── 02_Windows_Security_Audit.ps1  # 模块二：Windows 安全日志收集
│   └── 03_Linux_Auth_Audit.sh         # 模块三：Linux 认证日志收集
├── data/
│   ├── sample_accounts.csv            # 模拟账号数据（6 个测试账号）
│   └── sample_events.csv              # 模拟 Windows 安全事件（14 条）
├── reports/
│   ├── accounts/                      # 账号审计报告输出目录
│   ├── windows_logs/                  # Windows 日志报告输出目录
│   └── linux_logs/                    # Linux 日志报告输出目录
├── screenshots/                       # 运行截图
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

## 技术栈

PowerShell、Active Directory PowerShell Module、Windows Event Log、Windows 安全审核策略（auditpol）、Bash、Ubuntu / WSL2、journalctl、CSV / EVTX。

## 快速开始

### 0. 克隆项目

```powershell
git clone https://github.com/Saint77777777/IT-Audit-Toolkit.git
cd IT-Audit-Toolkit
```

> 脚本默认输入 / 输出路径为 `$HOME\IT-Audit-Toolkit`（Windows）与 `$HOME/IT-Audit-Toolkit`（Linux）。
> 克隆到其他位置时，可通过参数显式指定路径。

### 1. 账号审计（模拟数据，无需 AD 域，开箱即用）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\01_AD_Account_Audit.ps1
```

修改未活动天数阈值为 60 天：

```powershell
.\scripts\01_AD_Account_Audit.ps1 -InactiveDays 60
```

指定其他输入 CSV：

```powershell
.\scripts\01_AD_Account_Audit.ps1 -InputCsv ".\data\sample_accounts.csv" -InactiveDays 90
```

### 2. Windows 安全日志收集（需在**管理员** PowerShell 中运行）

```powershell
powershell -ExecutionPolicy Bypass -File .\scripts\02_Windows_Security_Audit.ps1 -Days 7
```

最近 30 天并导出原始 EVTX：

```powershell
.\scripts\02_Windows_Security_Audit.ps1 -Days 30 -ExportRawEvtx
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

收集最近 30 天：

```bash
./scripts/03_Linux_Auth_Audit.sh "$HOME/IT-Audit-Toolkit/reports/linux_logs" 30
```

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

## 示例输出

### 账号审计报告（基于 `data/sample_accounts.csv`）

完整报告 `Account_Audit_<时间戳>.csv` 包含全部账号，复核报告 `Accounts_Review_<时间戳>.csv` 只包含需要人工复核的账号：

| SamAccountName | Enabled | LastLogonDate | DaysSinceLastLogon | AuditRemark |
|----------------|---------|---------------|--------------------|-------------|
| zhangsan | True | 2026-12-10 | 13 | Normal |
| lisi | True | 2026-08-01 | 144 | Potential inactive account - review required |
| wangwu | False | 2026-03-01 | 297 | Disable account |
| zhaoliu | True | （空） | （空） | No recorded logon - review required |
| chenqi | True | 2026-09-15 | 99 | Potential inactive account - review required |
| service01 | True | （空） | （空） | No recorded logon - review required |

> `DaysSinceLastLogon` 随运行日期动态变化（示例运行于 2026-12-23）。示例数据编写于 2026-12，随时间推移，`chenqi` 等账号会逐步进入 90 天阈值 —— 这正是此类审计需要**定期运行**的原因。

判定逻辑：

| 条件 | AuditRemark |
|------|-------------|
| `Enabled = False` | Disable account |
| 无登录记录 | No recorded logon - review required |
| 未活动天数 ≥ 阈值 | Potential inactive account - review required |
| 其他 | Normal |

> 超过 90 天未登录只是**初步筛选**，不代表可以直接删除账号，筛选结果应交由业务负责人确认账号用途和实际使用情况。

### Windows 事件统计（`data/sample_events.csv` 模拟数据演示格式）

汇总报告 `Event_Summary_<时间戳>.csv` 按事件 ID 聚合计数，格式如下：

| EventID | Count |
|---------|-------|
| 4624 | 6 |
| 4625 | 4 |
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

### 1. 项目文件目录

![项目文件目录](./screenshots/01_project_structure.png)

### 2. PowerShell 运行账号审计脚本

![运行账号审计脚本](./screenshots/02_account_audit_script.png)

### 3. 账号审计 CSV 报告

![账号审计 CSV 报告](./screenshots/03_account_audit_csv.png)

### 4. Windows 事件统计

![Windows 事件统计](./screenshots/04_windows_event_summary.png)

### 5. EVTX 原始日志导出

![EVTX 原始日志导出](./screenshots/05_evtx_export.png)

### 6. WSL2 Ubuntu 认证日志审计

![Linux 认证日志审计](./screenshots/06_linux_auth_audit.png)

## 环境要求

- Windows 10/11 + PowerShell 5.1 / 7（模块一、二）
- 模块二：需以管理员身份读取 Security 日志；可通过 `auditpol /get /category:*` 检查审核策略
- 模块三：Ubuntu / WSL2，需存在 `/var/log/auth.log` 或 systemd journal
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
| CSV 中文乱码 | 编码或打开方式问题 | UTF-8 导出或通过 Excel 导入 |
| `LastLogonDate` 为空 | 没有记录或属性未更新 | 标记待复核 |

## 安全声明

- 所有测试均在个人电脑、虚拟机或自己有权限的测试环境进行。
- **禁止**在企业生产环境运行个人审计脚本；**禁止**擅自查询公司账号、收集日志；**禁止**导出公司真实账号、日志、IP、域名和资产信息；**禁止**将公司内部数据上传到个人 GitHub 或其他外部平台。
- `data/*.csv` 均为**模拟数据**：IP 地址使用 RFC 5737 文档保留地址段（`192.0.2.0/24`、`203.0.113.0/24`），不含任何真实信息。
- `reports/windows_logs`、`reports/linux_logs` 下的明细输出可能包含本机真实账号 / 主机信息，已通过 `.gitignore` 默认排除入库，仅保留统计性质示例。

## 项目边界（V1.0）

V1.0 已完成：账号信息盘点、账号启用 / 禁用状态查看、未活动账号初步筛选、Windows 登录和账号管理事件收集、Linux 认证日志收集、CSV / EVTX / LOG 输出。

当前项目**不等于**完整 IAM 权限审计系统，尚未实现：用户所属安全组、高权限组成员资格、业务系统实际权限、权限与岗位职责匹配、权限申请 / 审批 / 复核 / 回收流程。不能把本项目宣传成完整 IAM 权限审计平台。

## V2.0 后续扩展

1. AD 安全组成员导出
2. 特权账号和管理员组成员检查
3. 账号、部门、组成员关系交叉核对
4. Windows / Linux 日志统计
5. 异常登录趋势分析
6. HTML 自动审计报告
7. 脚本执行时间、结果和错误记录
8. 日志轮转处理和严格时间过滤（当前 `03_Linux_Auth_Audit.sh` 在 auth.log 存在时读取整个文件，未严格按天数过滤）
9. 对报告进行自动化汇总

## 当前进度（V1.0）

- [x] 目录结构 + 模拟账号 CSV
- [x] 模块一：Windows / AD 账号审计
- [x] 模块二：Windows 安全日志收集
- [x] 模块三：Linux 认证日志收集
- [x] README 完整版
- [x] InactiveDays 阈值练习（60 / 90 / 100）+ 启用且需复核账号导出
- [x] 运行截图（`screenshots/`，6 张）

## License

[MIT](./LICENSE)
