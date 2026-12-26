<#
.SYNOPSIS
    模块 04：AD 安全组权限审计（V2.0）

.DESCRIPTION
    获取用户账号与安全组的对应关系，识别 Domain Admins、Enterprise Admins、
    Administrators 等高权限组中的账号，输出：
      1. Group_Membership_<时间戳>.csv   —— 账号 × 安全组完整对应关系
      2. Privileged_Accounts_<时间戳>.csv —— 高权限账号清单（按最高权限级别标注）

    支持两种数据来源：
      - 默认：模拟 CSV（data/sample_group_members.csv + data/sample_groups.csv），无需 AD 域。
      - -UseActiveDirectory：真实 AD 查询（需 RSAT ActiveDirectory 模块和有权限的测试域）。

.PARAMETER AccountsCsv
    账号盘点 CSV（与模块 01 的 data/sample_accounts.csv 同格式）。

.PARAMETER GroupCatalogCsv
    安全组目录 CSV（GroupName / GroupType / PrivilegeLevel / Description）。

.PARAMETER MembershipCsv
    组成员关系 CSV（SamAccountName / GroupName）。

.PARAMETER OutputDir
    报告输出目录。

.PARAMETER PrivilegedLevels
    视为“高权限”的级别，逗号分隔，默认 "High,Medium"。

.PARAMETER UseActiveDirectory
    使用真实 AD 查询替代模拟 CSV。

.PARAMETER AdHighGroups
    AD 模式下视为 High 的组（CSV 目录中未定义时兜底）。

.PARAMETER AdMediumGroups
    AD 模式下视为 Medium 的组。

.EXAMPLE
    .\scripts\04_AD_Group_Permission_Audit.ps1
    使用模拟数据运行，输出到 reports\accounts。

.EXAMPLE
    .\scripts\04_AD_Group_Permission_Audit.ps1 -PrivilegedLevels High
    只把 High 级别组视为高权限。

.EXAMPLE
    .\scripts\04_AD_Group_Permission_Audit.ps1 -UseActiveDirectory
    在有权限的测试域中查询真实 AD。
#>
param(
    [string]$AccountsCsv = "$HOME\IT-Audit-Toolkit\data\sample_accounts.csv",
    [string]$GroupCatalogCsv = "$HOME\IT-Audit-Toolkit\data\sample_groups.csv",
    [string]$MembershipCsv = "$HOME\IT-Audit-Toolkit\data\sample_group_members.csv",
    [string]$OutputDir = "$HOME\IT-Audit-Toolkit\reports\accounts",
    [string]$PrivilegedLevels = "High,Medium",
    [switch]$UseActiveDirectory,
    [string[]]$AdHighGroups = @('Domain Admins', 'Enterprise Admins', 'Administrators', 'Account Operators'),
    [string[]]$AdMediumGroups = @('Backup Operators', 'Server Operators')
)

$ErrorActionPreference = "Stop"

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$PrivilegedLevelList = $PrivilegedLevels -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }

if ($PrivilegedLevelList.Count -eq 0) {
    throw "参数 -PrivilegedLevels 不能为空，例如：High,Medium"
}

# ---------- 数据来源 ----------

$LevelCatalog = @{}
$TypeCatalog = @{}

if ($UseActiveDirectory) {

    Import-Module ActiveDirectory

    Write-Host "Querying Active Directory users and groups..."

    $AdUsers = Get-ADUser -Filter * -Properties `
        MemberOf, Enabled, LastLogonDate, Department, DisplayName, Description

    $Accounts = foreach ($User in $AdUsers) {
        [PSCustomObject]@{
            SamAccountName = $User.SamAccountName
            DisplayName    = $User.DisplayName
            Enabled        = $User.Enabled
            LastLogonDate  = $User.LastLogonDate
            Department     = $User.Department
            EmployeeID     = ''
            Description    = $User.Description
            Owner          = ''
        }
    }

    # MemberOf 只返回 DN，提取 CN= 作为组名；组类型通过 Get-ADGroup 补全
    $Membership = foreach ($User in $AdUsers) {
        foreach ($Dn in $User.MemberOf) {
            if ($Dn -match '^CN=([^,]+)') {
                [PSCustomObject]@{
                    SamAccountName = $User.SamAccountName
                    GroupName      = $Matches[1]
                }
            }
        }
    }

    foreach ($Group in (Get-ADGroup -Filter * -Properties GroupType)) {
        $TypeCatalog[$Group.Name] = if ($Group.GroupType -lt 0) { 'Security' } else { 'Distribution' }
    }
}
else {

    if (!(Test-Path $AccountsCsv))    { throw "找不到账号盘点文件：$AccountsCsv" }
    if (!(Test-Path $GroupCatalogCsv)) { throw "找不到安全组目录文件：$GroupCatalogCsv" }
    if (!(Test-Path $MembershipCsv))   { throw "找不到组成员关系文件：$MembershipCsv" }

    $Accounts    = Import-Csv $AccountsCsv
    $Membership  = Import-Csv $MembershipCsv

    foreach ($Group in (Import-Csv $GroupCatalogCsv)) {
        $LevelCatalog[$Group.GroupName] = $Group.PrivilegeLevel
        $TypeCatalog[$Group.GroupName]  = $Group.GroupType
    }
}

function Get-GroupPrivilegeLevel {
    param([string]$GroupName)

    if ($LevelCatalog.ContainsKey($GroupName)) { return $LevelCatalog[$GroupName] }
    if ($AdHighGroups -contains $GroupName)    { return 'High' }
    if ($AdMediumGroups -contains $GroupName)  { return 'Medium' }
    return 'Low'
}

function Get-GroupType {
    param([string]$GroupName)

    if ($TypeCatalog.ContainsKey($GroupName)) { return $TypeCatalog[$GroupName] }
    return 'Security'
}

# ---------- 账号 × 组对应关系 ----------

$AccountIndex = @{}
foreach ($Account in $Accounts) {
    $AccountIndex[$Account.SamAccountName] = $Account
}

$Rows = foreach ($Member in $Membership) {

    $Account = $AccountIndex[$Member.SamAccountName]

    [PSCustomObject]@{
        SamAccountName = $Member.SamAccountName
        DisplayName    = if ($null -ne $Account) { $Account.DisplayName } else { '' }
        Enabled        = if ($null -ne $Account) { $Account.Enabled } else { '' }
        Department     = if ($null -ne $Account) { $Account.Department } else { '' }
        GroupName      = $Member.GroupName
        GroupType      = Get-GroupType -GroupName $Member.GroupName
        PrivilegeLevel = Get-GroupPrivilegeLevel -GroupName $Member.GroupName
        AccountFound   = ($null -ne $Account)
    }
}

# ---------- 高权限账号清单 ----------

$PrivilegedRows = $Rows | Where-Object { $PrivilegedLevelList -contains $_.PrivilegeLevel }

$PrivilegedAccounts = foreach ($Grouping in ($PrivilegedRows | Group-Object SamAccountName)) {

    $Levels = @($Grouping.Group | ForEach-Object { $_.PrivilegeLevel } | Sort-Object -Unique)

    $Highest = 'Low'
    if ($Levels -contains 'High')   { $Highest = 'High' }
    elseif ($Levels -contains 'Medium') { $Highest = 'Medium' }

    $First = $Grouping.Group | Select-Object -First 1

    [PSCustomObject]@{
        SamAccountName   = $Grouping.Name
        DisplayName      = $First.DisplayName
        Enabled          = $First.Enabled
        Department       = $First.Department
        HighestPrivilege = $Highest
        PrivilegedGroups = (@($Grouping.Group | ForEach-Object { $_.GroupName }) -join '; ')
        AccountFound     = $First.AccountFound
    }
}

# ---------- 输出 ----------

$Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

$MembershipReport = Join-Path $OutputDir "Group_Membership_$Timestamp.csv"
$Rows | Export-Csv $MembershipReport -NoTypeInformation -Encoding UTF8

$PrivilegedReport = Join-Path $OutputDir "Privileged_Accounts_$Timestamp.csv"
$PrivilegedAccounts | Export-Csv $PrivilegedReport -NoTypeInformation -Encoding UTF8

$MissingAccounts = @($Rows | Where-Object { -not $_.AccountFound })
if ($MissingAccounts.Count -gt 0) {
    Write-Warning "组成员关系引用了账号盘点表中不存在的账号：$(@($MissingAccounts | ForEach-Object { $_.SamAccountName } | Sort-Object -Unique) -join ', ')"

    $MissingReport = Join-Path $OutputDir "Missing_Accounts_$Timestamp.csv"
    $MissingAccounts |
        Sort-Object SamAccountName -Unique |
        Export-Csv $MissingReport -NoTypeInformation -Encoding UTF8
}

Write-Host ""
Write-Host "===== AD Group Permission Audit Summary ====="
Write-Host "Data source: $(if ($UseActiveDirectory) { 'Active Directory' } else { 'CSV (simulated)' })"
Write-Host "Total accounts: $($Accounts.Count)"
Write-Host "Total memberships: $($Rows.Count)"
Write-Host "Privileged accounts ($($PrivilegedLevelList -join '/')): $(@($PrivilegedAccounts).Count)"
Write-Host ""
Write-Host "Memberships by privilege level:"
$Rows | Group-Object PrivilegeLevel |
    Sort-Object Name |
    ForEach-Object { Write-Host ("  {0}: {1}" -f $_.Name, $_.Count) }
Write-Host ""
Write-Host "Membership report: $MembershipReport"
Write-Host "Privileged report: $PrivilegedReport"
