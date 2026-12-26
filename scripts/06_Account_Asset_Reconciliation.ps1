<#
.SYNOPSIS
    模块 06：账号与资产交叉核对（V2.0）

.DESCRIPTION
    关联员工名册、账号盘点和设备资产三类数据，识别：
      R1 离职员工账号仍启用        （EmploymentStatus=Resigned 且账号 Enabled=True）
      R2 账号没有对应员工          （EmployeeID 为空或不在员工名册中；服务账号除外）
      R3 账号与设备登记人员不一致  （资产 AssignedEmployeeID 对应的员工，与资产登记使用人不一致）
      R4 资产分配给未知员工        （AssignedEmployeeID 不在员工名册中）
      R5 一个员工拥有多个账号      （同一 EmployeeID 名下多个启用的普通账号）

    输出：
      Reconciliation_Findings_<时间戳>.csv —— 异常数据清单 + 复核建议

    本脚本只读分析，不修改任何数据。

.PARAMETER AccountsCsv
    账号盘点 CSV（需含 SamAccountName/Enabled/Department/EmployeeID/Description 列）。

.PARAMETER EmployeesCsv
    员工名册 CSV（EmployeeID/DisplayName/Department/EmploymentStatus/Title）。

.PARAMETER AssetsCsv
    资产台账 CSV（AssetTag/DeviceName/AssignedEmployeeID/AssignedTo/Status）。

.PARAMETER OutputDir
    报告输出目录。

.PARAMETER ServiceAccountPattern
    服务账号识别模式，逗号分隔通配符；服务账号不参与“员工 ↔ 账号”核对。

.EXAMPLE
    .\scripts\06_Account_Asset_Reconciliation.ps1
    使用模拟数据运行。

.EXAMPLE
    .\scripts\06_Account_Asset_Reconciliation.ps1 -AccountsCsv .\data\sample_accounts.csv -EmployeesCsv .\data\sample_employees.csv -AssetsCsv .\data\sample_assets.csv
    显式指定三个输入文件。
#>
param(
    [string]$AccountsCsv = "$HOME\IT-Audit-Toolkit\data\sample_accounts.csv",
    [string]$EmployeesCsv = "$HOME\IT-Audit-Toolkit\data\sample_employees.csv",
    [string]$AssetsCsv = "$HOME\IT-Audit-Toolkit\data\sample_assets.csv",
    [string]$OutputDir = "$HOME\IT-Audit-Toolkit\reports\accounts",
    [string]$ServiceAccountPattern = "svc*,*service*,*服务*"
)

$ErrorActionPreference = "Stop"

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

foreach ($Path in @($AccountsCsv, $EmployeesCsv, $AssetsCsv)) {
    if (!(Test-Path $Path)) { throw "找不到输入文件：$Path" }
}

$ServicePatterns = $ServiceAccountPattern -split ',' | ForEach-Object { $_.Trim() } | Where-Object { $_ }

# ---------- 数据装载 ----------

$Accounts  = Import-Csv $AccountsCsv
$Employees = Import-Csv $EmployeesCsv
$Assets    = Import-Csv $AssetsCsv

$EmployeeIndex = @{}
foreach ($Employee in $Employees) {
    $EmployeeIndex[$Employee.EmployeeID] = $Employee
}

function Test-ServiceAccount {
    param($Account)

    foreach ($Pattern in $ServicePatterns) {
        if ($Account.SamAccountName -like $Pattern) { return $true }
        if ([string]$Account.Description -like $Pattern) { return $true }
    }
    return $false
}

function New-Finding {
    param(
        [string]$FindingType,
        [string]$Severity,
        [string]$SamAccountName,
        [string]$EmployeeID,
        [string]$EmployeeName,
        [string]$AssetTag,
        [string]$Details,
        [string]$Suggestion
    )

    [PSCustomObject]@{
        FindingType      = $FindingType
        SeveritySuggestion = $Severity
        SamAccountName   = $SamAccountName
        EmployeeID       = $EmployeeID
        EmployeeName     = $EmployeeName
        AssetTag         = $AssetTag
        Details          = $Details
        ReviewSuggestion = $Suggestion
    }
}

# ---------- 规则评估 ----------

$Findings = @()

# R1 离职员工账号仍启用 + R2 账号没有对应员工
foreach ($Account in $Accounts) {

    $IsService = Test-ServiceAccount -Account $Account
    $EmployeeId = [string]$Account.EmployeeID
    $Employee = $null
    if ($EmployeeIndex.ContainsKey($EmployeeId)) { $Employee = $EmployeeIndex[$EmployeeId] }

    # R1 离职员工账号仍启用
    if ($null -ne $Employee -and $Employee.EmploymentStatus -eq 'Resigned' `
        -and ($Account.Enabled -eq 'True' -or $Account.Enabled -eq $true)) {

        $Findings += New-Finding `
            -FindingType '离职员工账号仍启用' -Severity 'High' `
            -SamAccountName $Account.SamAccountName -EmployeeID $EmployeeId `
            -EmployeeName $Employee.DisplayName -AssetTag '' `
            -Details "员工 $($Employee.DisplayName)（$EmployeeId）状态为 Resigned，但其账号 $($Account.SamAccountName) 仍为启用状态" `
            -Suggestion '与部门负责人确认离职日期，按离职流程禁用/回收账号，并检查该账号近期登录记录。'
    }

    # R2 账号没有对应员工（服务账号除外）
    if (-not $IsService -and ($null -eq $Employee)) {

        $Detail = if ([string]::IsNullOrWhiteSpace($EmployeeId)) {
            "账号 $($Account.SamAccountName) 的 EmployeeID 为空"
        } else {
            "账号 $($Account.SamAccountName) 的 EmployeeID（$EmployeeId）不在员工名册中"
        }

        $Findings += New-Finding `
            -FindingType '账号没有对应员工' -Severity 'Medium' `
            -SamAccountName $Account.SamAccountName -EmployeeID $EmployeeId `
            -EmployeeName '' -AssetTag '' `
            -Details $Detail `
            -Suggestion '核实账号实际使用人；补录 EmployeeID 或确认后回收无主账号。'
    }
}

# R3 / R4：资产 ↔ 员工 ↔ 账号核对
$AccountsByEmployee = @{}
foreach ($Account in $Accounts) {

    if (Test-ServiceAccount -Account $Account) { continue }

    $EmployeeId = [string]$Account.EmployeeID
    if ([string]::IsNullOrWhiteSpace($EmployeeId)) { continue }

    if (!$AccountsByEmployee.ContainsKey($EmployeeId)) {
        $AccountsByEmployee[$EmployeeId] = @()
    }
    $AccountsByEmployee[$EmployeeId] += $Account
}

foreach ($Asset in $Assets) {

    $EmployeeId = [string]$Asset.AssignedEmployeeID
    $Employee = $null
    if ($EmployeeIndex.ContainsKey($EmployeeId)) { $Employee = $EmployeeIndex[$EmployeeId] }

    # R4 资产分配给未知员工
    if ($null -eq $Employee) {

        $Findings += New-Finding `
            -FindingType '资产分配给未知员工' -Severity 'Medium' `
            -SamAccountName '' -EmployeeID $EmployeeId `
            -EmployeeName '' -AssetTag $Asset.AssetTag `
            -Details "资产 $($Asset.AssetTag)（$($Asset.DeviceName)）登记给 $EmployeeId，但该员工不在员工名册中" `
            -Suggestion '核对资产交接记录，更新资产台账或补录员工信息。'
        continue
    }

    # R3 账号与设备登记人员不一致
    $ExpectedAccounts = @()
    if ($AccountsByEmployee.ContainsKey($EmployeeId)) {
        $ExpectedAccounts = @($AccountsByEmployee[$EmployeeId])
    }

    if ($ExpectedAccounts.Count -gt 0) {

        $Matched = $ExpectedAccounts | Where-Object {
            $_.SamAccountName -eq $Asset.AssignedTo -or $_.DisplayName -eq $Asset.AssignedTo
        }

        if ($null -eq $Matched) {

            $ExpectedNames = (@($ExpectedAccounts | ForEach-Object { "$($_.SamAccountName)($($_.DisplayName))" }) -join ', ')

            $Findings += New-Finding `
                -FindingType '账号与设备登记人员不一致' -Severity 'Medium' `
                -SamAccountName $Asset.AssignedTo -EmployeeID $EmployeeId `
                -EmployeeName $Employee.DisplayName -AssetTag $Asset.AssetTag `
                -Details "资产 $($Asset.AssetTag) 登记使用人为 $($Asset.AssignedTo)，但员工 $EmployeeId 名下的账号为：$ExpectedNames" `
                -Suggestion '核对设备实际使用人与交接记录，确认后更新资产台账或账号归属。'
        }
    }
}

# R5 一个员工拥有多个账号
foreach ($EmployeeId in $AccountsByEmployee.Keys) {

    $AccountsOfEmployee = @($AccountsByEmployee[$EmployeeId])
    if ($AccountsOfEmployee.Count -gt 1) {

        $AccountNames = (@($AccountsOfEmployee | ForEach-Object { $_.SamAccountName }) -join ', ')
        $Employee = $EmployeeIndex[$EmployeeId]

        $Findings += New-Finding `
            -FindingType '一个员工拥有多个账号' -Severity 'Low' `
            -SamAccountName $AccountNames -EmployeeID $EmployeeId `
            -EmployeeName $Employee.DisplayName -AssetTag '' `
            -Details "员工 $EmployeeId（$($Employee.DisplayName)）名下有 $($AccountsOfEmployee.Count) 个账号：$AccountNames" `
            -Suggestion '确认多账号是否为岗位职责所需（如管理员账号与日常账号分离）；清理不再使用的账号。'
    }
}

# ---------- 输出 ----------

$Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

$ReconReport = Join-Path $OutputDir "Reconciliation_Findings_$Timestamp.csv"
$Findings | Export-Csv $ReconReport -NoTypeInformation -Encoding UTF8

Write-Host ""
Write-Host "===== Account & Asset Reconciliation Summary ====="
Write-Host "Accounts: $($Accounts.Count) | Employees: $($Employees.Count) | Assets: $($Assets.Count)"
Write-Host "Findings: $(@($Findings).Count)"
Write-Host ""
Write-Host "Findings by type:"
@($Findings) | Group-Object FindingType |
    Sort-Object Count -Descending |
    ForEach-Object { Write-Host ("  {0}: {1}" -f $_.Name, $_.Count) }
Write-Host ""
Write-Host "Reconciliation report: $ReconReport"
