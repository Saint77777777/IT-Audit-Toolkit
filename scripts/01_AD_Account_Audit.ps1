param(
    [string]$InputCsv = "$HOME\IT-Audit-Toolkit\data\sample_accounts.csv",
    [string]$OutputDir = "$HOME\IT-Audit-Toolkit\reports\accounts",
    [int]$InactiveDays = 90,
    [switch]$UseActiveDirectory
)

$ErrorActionPreference = "Stop"

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$Now = Get-Date

if ($UseActiveDirectory) {

    Import-Module ActiveDirectory

    $Accounts = Get-ADUser -Filter * -Properties `
        Enabled, `
        LastLogonDate, `
        PasswordLastSet, `
        WhenCreated, `
        Department, `
        Description

    $Data = foreach ($Account in $Accounts) {
        [PSCustomObject]@{
            SamAccountName = $Account.SamAccountName
            DisplayName = $Account.Name
            Enabled = $Account.Enabled
            LastLogonDate = $Account.LastLogonDate
            PasswordLastSet = $Account.PasswordLastSet
            WhenCreated = $Account.WhenCreated
            Department = $Account.Department
            Description = $Account.Description
        }
    }
}
else {

    if (!(Test-Path $InputCsv)) {
        throw "找不到输入文件：$InputCsv"
    }

    $Data = Import-Csv $InputCsv
}

$Report = foreach ($Account in $Data) {

    $LastLogon = $null
    $DaysInactive = $null

    if (![string]::IsNullOrWhiteSpace([string]$Account.LastLogonDate)) {
        $LastLogon = [datetime]$Account.LastLogonDate
        $DaysInactive = [math]::Floor(($Now - $LastLogon).TotalDays)
    }

    if ($Account.Enabled -eq "False" -or $Account.Enabled -eq $false) {
        $Remark = "Disable account"
    }
    elseif ($null -eq $LastLogon) {
        $Remark = "No recorded logon - review required"
    }
    elseif ($DaysInactive -ge $InactiveDays) {
        $Remark = "Potential inactive account - review required"
    }
    else {
        $Remark = "Normal"
    }

    [PSCustomObject]@{
        SamAccountName = $Account.SamAccountName
        DisplayName = $Account.DisplayName
        Enabled = $Account.Enabled
        LastLogonDate = $LastLogon
        DaysSinceLastLogon = $DaysInactive
        PasswordLastSet = $Account.PasswordLastSet
        WhenCreated = $Account.WhenCreated
        Department = $Account.Department
        AuditRemark = $Remark
    }
}

$Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

$FullReport = Join-Path $OutputDir "Account_Audit_$Timestamp.csv"

$Report |
    Export-Csv $FullReport -NoTypeInformation -Encoding UTF8

$ReviewReport = Join-Path $OutputDir "Accounts_Review_$Timestamp.csv"

$Report |
    Where-Object {
        $_.AuditRemark -ne "Normal"
    } |
    Export-Csv $ReviewReport -NoTypeInformation -Encoding UTF8

Write-Host ""
Write-Host "===== Account Audit Summary ====="
Write-Host "Total accounts: $($Report.Count)"
Write-Host "Enabled accounts: $(@($Report | Where-Object {$_.Enabled -eq 'True'}).Count)"
Write-Host "Disable accounts: $(@($Report | Where-Object {$_.Enabled -eq 'False'}).Count)"
Write-Host "Review required: $(@($Report | Where-Object {$_.AuditRemark -ne 'Normal'}).Count)"
Write-Host ""
Write-Host "Full report: $FullReport"
Write-Host "Review report: $ReviewReport"
