<#
.SYNOPSIS
    模块 05：高权限账号风险审计（V2.0）

.DESCRIPTION
    在模块 04 的组数据基础上，按统一规则识别高权限账号中的风险情况：
      R1 普通用户加入高权限组      （非 IT 部门账号出现在 High 级别组中）
      R2 高权限账号长期未登录      （LastLogonDate 距今超过 -InactiveDays）
      R3 已禁用但仍有权限记录      （Enabled=False 却仍在高权限组中）
      R4 服务账号缺少负责人信息    （匹配服务账号特征且 Owner 为空）

    输出：
      Privileged_Risk_<时间戳>.csv —— 风险清单 + 人工复核建议

    本脚本只读分析，不修改任何账号或组。

.PARAMETER AccountsCsv
    账号盘点 CSV（data/sample_accounts.csv，需含 Enabled/LastLogonDate/Department/Description/Owner 列）。

.PARAMETER MembershipCsv
    组成员关系 CSV（SamAccountName / GroupName）。

.PARAMETER GroupCatalogCsv
    安全组目录 CSV（GroupName / PrivilegeLevel）。

.PARAMETER OutputDir
    报告输出目录。

.PARAMETER InactiveDays
    高权限账号“长期未登录”的天数阈值，默认 90。

.PARAMETER ServiceAccountPattern
    服务账号识别模式（匹配 SamAccountName 或 Description），逗号分隔通配符。

.PARAMETER PrivilegedLevels
    视为“高权限”的级别，逗号分隔，默认 "High,Medium"。

.EXAMPLE
    .\scripts\05_Privileged_Account_Risk_Audit.ps1
    使用模拟数据运行。

.EXAMPLE
    .\scripts\05_Privileged_Account_Risk_Audit.ps1 -InactiveDays 60
    把长期未登录阈值收紧为 60 天。
#>
param(
    [string]$AccountsCsv = "$HOME\IT-Audit-Toolkit\data\sample_accounts.csv",
    [string]$MembershipCsv = "$HOME\IT-Audit-Toolkit\data\sample_group_members.csv",
    [string]$GroupCatalogCsv = "$HOME\IT-Audit-Toolkit\data\sample_groups.csv",
    [string]$OutputDir = "$HOME\IT-Audit-Toolkit\reports\accounts",
    [int]$InactiveDays = 90,
    [string]$ServiceAccountPattern = "svc*,*service*,*服务*",
    [string]$PrivilegedLevels = "High,Medium"
)

$ErrorActionPreference = "Stop"

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

foreach ($Path in @($AccountsCsv, $MembershipCsv, $GroupCatalogCsv)) {
    if (!(Test-Path $Path)) { throw "找不到输入文件：$Path" }
}

$PrivilegedLevelList = $PrivilegedLevels -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }
$ServicePatterns = $ServiceAccountPattern -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }

$Now = Get-Date

# ---------- 数据装载 ----------

$Accounts = Import-Csv $AccountsCsv
$Membership = Import-Csv $MembershipCsv

$LevelCatalog = @{}
foreach ($Group in (Import-Csv $GroupCatalogCsv)) {
    $LevelCatalog[$Group.GroupName] = $Group.PrivilegeLevel
}

# 账号 → 高权限组列表
$PrivGroupsByAccount = @{}
foreach ($Member in $Membership) {

    $Level = 'Low'
    if ($LevelCatalog.ContainsKey($Member.GroupName)) { $Level = $LevelCatalog[$Member.GroupName] }

    if ($PrivilegedLevelList -contains $Level) {
        if (!$PrivGroupsByAccount.ContainsKey($Member.SamAccountName)) {
            $PrivGroupsByAccount[$Member.SamAccountName] = @()
        }
        $PrivGroupsByAccount[$Member.SamAccountName] += $Member.GroupName
    }
}

function Test-ServiceAccount {
    param($Account)

    foreach ($Pattern in $ServicePatterns) {
        if ($Account.SamAccountName -like $Pattern) { return $true }
        if ([string]$Account.Description -like $Pattern) { return $true }
    }
    return $false
}

function Get-DaysSinceLogon {
    param($Account)

    $Value = $Account.LastLogonDate
    if ($null -eq $Value -or [string]::IsNullOrWhiteSpace([string]$Value)) { return $null }

    if ($Value -is [datetime]) { return [math]::Floor(($Now - $Value).TotalDays) }

    $Parsed = [datetime]::MinValue
    if ([datetime]::TryParse([string]$Value, [ref]$Parsed)) {
        return [math]::Floor(($Now - $Parsed).TotalDays)
    }
    return $null
}

# ---------- 规则评估 ----------

$Findings = foreach ($Account in $Accounts) {

    $PrivGroups = @()
    if ($PrivGroupsByAccount.ContainsKey($Account.SamAccountName)) {
        $PrivGroups = @($PrivGroupsByAccount[$Account.SamAccountName])
    }

    $DaysSinceLogon = Get-DaysSinceLogon -Account $Account
    $IsPrivileged = ($PrivGroups.Count -gt 0)
    $IsServiceAccount = Test-ServiceAccount -Account $Account
    $Owner = [string]$Account.Owner

    # R1 普通用户加入高权限组（非 IT 部门 + High 级别组）
    if ($IsPrivileged -and ($Account.Department -ne 'IT') -and (@($PrivGroups | Where-Object { $LevelCatalog[$_] -eq 'High' }).Count -gt 0)) {
        [PSCustomObject]@{
            SamAccountName   = $Account.SamAccountName
            DisplayName      = $Account.DisplayName
            Enabled          = $Account.Enabled
            Department       = $Account.Department
            LastLogonDate    = $Account.LastLogonDate
            DaysSinceLastLogon = $DaysSinceLogon
            PrivilegedGroups = ($PrivGroups -join '; ')
            RiskType         = '普通用户加入高权限组'
            RiskDetail       = "非 IT 部门账号（$($Account.Department)）出现在 High 级别组：$(@($PrivGroups | Where-Object { $LevelCatalog[$_] -eq 'High' }) -join '; ')"
            SeveritySuggestion = 'High'
            ReviewSuggestion = '确认是否为临时授权；若无需保留，按权限回收流程移出高权限组并记录审批依据。'
        }
    }

    # R2 高权限账号长期未登录
    if ($IsPrivileged -and ($null -ne $DaysSinceLogon) -and ($DaysSinceLogon -ge $InactiveDays)) {
        [PSCustomObject]@{
            SamAccountName   = $Account.SamAccountName
            DisplayName      = $Account.DisplayName
            Enabled          = $Account.Enabled
            Department       = $Account.Department
            LastLogonDate    = $Account.LastLogonDate
            DaysSinceLastLogon = $DaysSinceLogon
            PrivilegedGroups = ($PrivGroups -join '; ')
            RiskType         = '高权限账号长期未登录'
            RiskDetail       = "高权限账号已经 $DaysSinceLogon 天未登录（阈值 $InactiveDays 天）"
            SeveritySuggestion = 'High'
            ReviewSuggestion = '核实账号用途与离岗情况；确认无需保留后禁用或删除，遵循最小权限原则。'
        }
    }

    # R3 已禁用但仍有权限记录
    if ($IsPrivileged -and ($Account.Enabled -eq 'False' -or $Account.Enabled -eq $false)) {
        [PSCustomObject]@{
            SamAccountName   = $Account.SamAccountName
            DisplayName      = $Account.DisplayName
            Enabled          = $Account.Enabled
            Department       = $Account.Department
            LastLogonDate    = $Account.LastLogonDate
            DaysSinceLastLogon = $DaysSinceLogon
            PrivilegedGroups = ($PrivGroups -join '; ')
            RiskType         = '已禁用但仍有权限记录'
            RiskDetail       = "账号已禁用，但仍在高权限组中：$($PrivGroups -join '; ')"
            SeveritySuggestion = 'Medium'
            ReviewSuggestion = '确认权限是否需要保留；建议清理组成员关系，避免禁用账号残留权限被重新启用后滥用。'
        }
    }

    # R4 服务账号缺少负责人信息
    if ($IsServiceAccount -and [string]::IsNullOrWhiteSpace($Owner)) {
        $PrivNote = ''
        if ($IsPrivileged) { $PrivNote = "（该服务账号具有高权限组：$($PrivGroups -join '; '))" }

        [PSCustomObject]@{
            SamAccountName   = $Account.SamAccountName
            DisplayName      = $Account.DisplayName
            Enabled          = $Account.Enabled
            Department       = $Account.Department
            LastLogonDate    = $Account.LastLogonDate
            DaysSinceLastLogon = $DaysSinceLogon
            PrivilegedGroups = ($PrivGroups -join '; ')
            RiskType         = '服务账号缺少负责人信息'
            RiskDetail       = "服务账号 Owner 为空，无法确认责任归属$PrivNote"
            SeveritySuggestion = 'Medium'
            ReviewSuggestion = '补充负责人和用途说明，建立服务账号台账；优先核查具备高权限的服务账号。'
        }
    }
}

# ---------- 输出 ----------

$Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

$RiskReport = Join-Path $OutputDir "Privileged_Risk_$Timestamp.csv"
$Findings | Export-Csv $RiskReport -NoTypeInformation -Encoding UTF8

Write-Host ""
Write-Host "===== Privileged Account Risk Audit Summary ====="
Write-Host "Total accounts checked: $($Accounts.Count)"
Write-Host "Privileged accounts: $(@($PrivGroupsByAccount.Keys).Count)"
Write-Host "Risk findings: $(@($Findings).Count)"
Write-Host ""
Write-Host "Findings by risk type:"
@($Findings) | Group-Object RiskType |
    Sort-Object Count -Descending |
    ForEach-Object { Write-Host ("  {0}: {1}" -f $_.Name, $_.Count) }
Write-Host ""
Write-Host "Risk report: $RiskReport"
Write-Host ""
Write-Host "注意：以上为初步筛选结果，需人工复核后再执行任何账号或权限变更。"
