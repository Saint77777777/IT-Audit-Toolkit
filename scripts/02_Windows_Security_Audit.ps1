param(
    [string]$OutputDir = "$HOME\IT-Audit-Toolkit\reports\windows_logs",
    [int]$Days = 7,
    [int[]]$EventIds = @(4624, 4625, 4720, 4722, 4725, 4726),
    [int]$MaxEvents = 10000,
    [switch]$ExportRawEvtx
)

$ErrorActionPreference = "Stop"

New-Item -ItemType Directory -Force -Path $OutputDir | Out-Null

$StartTime = (Get-Date).AddDays(-$Days)

$Timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

Write-Host "Collecting Windows Security events..."

$Events = Get-WinEvent -FilterHashtable @{
    LogName = "Security"
    Id = $EventIds
    StartTime = $StartTime
} -MaxEvents $MaxEvents -ErrorAction SilentlyContinue

$Report = foreach ($Event in $Events) {

    $Xml = [xml]$Event.ToXml()

    $EventData = @{}

    foreach ($Item in $Xml.Event.EventData.Data) {
        $EventData[[string]$Item.Name] = [string]$Item.'#text'
    }

    [PSCustomObject]@{
        TimeCreated = $Event.TimeCreated
        EventID = $Event.Id
        MachineName = $Event.MachineName
        RecordID = $Event.RecordId
        Provider = $Event.ProviderName
        TargetUser = $EventData["TargetUserName"]
        TargetDomain = $EventData["TargetDomainName"]
        SubjectUser = $EventData["SubjectUserName"]
        SubjectDomain = $EventData["SubjectDomainName"]
        IpAddress = $EventData["IpAddress"]
        LogonType = $EventData["LogonType"]
        Status = $EventData["Status"]
        SubStatus = $EventData["SubStatus"]
    }
}

$CsvPath = Join-Path $OutputDir "Windows_Security_Audit_$Timestamp.csv"

$Report |
    Export-Csv $CsvPath -NoTypeInformation -Encoding UTF8

$Summary = $Report |
    Group-Object EventID |
    Select-Object @{
        Name = "EventID"
        Expression = { [int]$_.Name }
    }, @{
        Name = "Count"
        Expression = { $_.Count }
    }

$SummaryPath = Join-Path $OutputDir "Event_Summary_$Timestamp.csv"

$Summary |
    Export-Csv $SummaryPath -NoTypeInformation -Encoding UTF8

if ($ExportRawEvtx) {

    $EvtxPath = Join-Path $OutputDir "Security_$Timestamp.evtx"

    & wevtutil.exe epl Security $EvtxPath "/q:*[System[TimeCreated[timediff(@SystemTime) <= $($Days * 86400000)]]]"

    if ($LASTEXITCODE -ne 0) {
        Write-Warning "EVTX export failed. Check permissions and event log availability."
    }
    else {
        Write-Host "Raw EVTX: $EvtxPath"
    }
}

Write-Host ""
Write-Host "===== Windows Security Audit Summary ====="
Write-Host "Start time: $StartTime"
Write-Host "Events collected: $($Report.Count)"
Write-Host "Event IDs: $($EventIds -join ', ')"
Write-Host ""
$Summary | Format-Table -AutoSize
Write-Host "CSV report: $CsvPath"
Write-Host "Summary: $SummaryPath"
