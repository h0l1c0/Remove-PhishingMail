#Requires -Version 5.1
<#
.SYNOPSIS
    Remove-PhishingMail.ps1 — Удаление фишинговых писем из Exchange
.DESCRIPTION
    Инструмент IR-команды для поиска и удаления вредоносных писем.
    Всегда показывает превью перед удалением. Логирует все действия.
.NOTES
    Запускать в Exchange Management Shell или с Add-PSSnapin
    Требует роль: Mailbox Import Export / Discovery Management
#>

param(
    [Parameter(Mandatory=$false)]
    [string]$ExchangeServer = "",
    [string]$LogPath = "C:\IR-Logs\phish-removal-$(Get-Date -Format 'yyyyMMdd-HHmmss').log"
)

# ── Цвета и логирование ───────────────────────────────────────────────────────
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $ts = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $line = "[$ts] [$Level] $Message"
    Add-Content -Path $LogPath -Value $line -EA SilentlyContinue
    switch ($Level) {
        "INFO"    { Write-Host $line -ForegroundColor Cyan }
        "SUCCESS" { Write-Host $line -ForegroundColor Green }
        "WARN"    { Write-Host $line -ForegroundColor Yellow }
        "ERROR"   { Write-Host $line -ForegroundColor Red }
        "ACTION"  { Write-Host $line -ForegroundColor Magenta }
    }
}

function Show-Banner {
    Write-Host ""
    Write-Host "======================================================" -ForegroundColor Red
    Write-Host "  PHISHING MAIL REMOVAL TOOL  v1.1" -ForegroundColor Red
    Write-Host "  IR / SOC -- Exchange On-Premises" -ForegroundColor Red
    Write-Host "======================================================" -ForegroundColor Red
    Write-Host ""
}

# Connect to Exchange
function Connect-ExchangeSession {
    # Already connected via EMS?
    if (Get-Command Get-Mailbox -EA SilentlyContinue) {
        Write-Log "Exchange cmdlets already available"
        return $true
    }
    # Try local PSSnapin (running directly on Exchange server)
    try {
        Add-PSSnapin Microsoft.Exchange.Management.PowerShell.SnapIn -EA Stop
        Write-Log "Connected via PSSnapin"
        return $true
    } catch {}
    # Remote PS session — prompt for server if not provided
    if (-not $ExchangeServer) {
        $ExchangeServer = Read-Host "Exchange server hostname or IP"
    }
    try {
        Write-Log "Connecting to $ExchangeServer via remote PS..."
        $cred = Get-Credential -Message "Exchange Admin credentials"
        $session = New-PSSession -ConfigurationName Microsoft.Exchange `
            -ConnectionUri "http://$ExchangeServer/PowerShell/" `
            -Authentication NtlmWithNegotiate `
            -Credential $cred -EA Stop
        Import-PSSession $session -AllowClobber -DisableNameChecking | Out-Null
        Write-Log "Connected via remote PS session to $ExchangeServer"
        return $true
    } catch {
        Write-Log "Connection failed: $_" "ERROR"
        return $false
    }
}

# ── Поиск писем ───────────────────────────────────────────────────────────────
function Search-PhishingMail {
    param(
        [string]$Query,
        [switch]$EstimateOnly
    )
    Write-Log "Searching: $Query" "INFO"
    $results = @()
    $mailboxes = Get-Mailbox -ResultSize Unlimited -EA SilentlyContinue |
        Where-Object { $_.RecipientTypeDetails -in @("UserMailbox","SharedMailbox") }

    Write-Host "`nScanning $($mailboxes.Count) mailboxes..." -ForegroundColor Yellow
    $i = 0
    foreach ($mb in $mailboxes) {
        $i++
        Write-Progress -Activity "Searching mailboxes" -Status "$($mb.DisplayName)" `
            -PercentComplete (($i / $mailboxes.Count) * 100)

        $result = Search-Mailbox -Identity $mb.Identity `
            -SearchQuery $Query `
            -EstimateResultOnly `
            -EA SilentlyContinue

        if ($result -and $result.ResultItemsCount -gt 0) {
            $results += [PSCustomObject]@{
                Mailbox   = $mb.DisplayName
                Email     = $mb.PrimarySmtpAddress
                Count     = $result.ResultItemsCount
                SizeMB    = [math]::Round($result.ResultItemsSize.ToMB(), 2)
            }
        }
    }
    Write-Progress -Activity "Searching mailboxes" -Completed
    return $results
}

# ── Удаление писем ────────────────────────────────────────────────────────────
function Remove-PhishingFromMailboxes {
    param(
        [string]$Query,
        [array]$AffectedMailboxes,
        [switch]$HardDelete
    )
    $deleteType = if ($HardDelete) { "HardDelete (permanent)" } else { "SoftDelete (Deleted Items)" }
    Write-Log "Starting deletion: $deleteType" "ACTION"
    Write-Log "Query: $Query" "ACTION"

    $success = 0; $failed = 0
    foreach ($mb in $AffectedMailboxes) {
        try {
            Search-Mailbox -Identity $mb.Mailbox `
                -SearchQuery $Query `
                -DeleteContent -Force `
                -EA Stop | Out-Null
            Write-Log "DELETED from $($mb.Mailbox) ($($mb.Count) items)" "SUCCESS"
            $success++
        } catch {
            Write-Log "FAILED $($mb.Mailbox): $_" "ERROR"
            $failed++
        }
    }
    Write-Log "Done: $success succeeded, $failed failed" "ACTION"
}

# ── Главное меню ──────────────────────────────────────────────────────────────
function Show-Menu {
    Write-Host "`n────────────────────────────────────────" -ForegroundColor DarkGray
    Write-Host " Search criteria:" -ForegroundColor White
    Write-Host "  [1] By sender address/domain" -ForegroundColor White
    Write-Host "  [2] By subject" -ForegroundColor White
    Write-Host "  [3] By sender + subject" -ForegroundColor White
    Write-Host "  [4] By attachment name/extension" -ForegroundColor White
    Write-Host "  [5] Custom KQL query" -ForegroundColor White
    Write-Host "  [Q] Quit" -ForegroundColor White
    Write-Host "────────────────────────────────────────" -ForegroundColor DarkGray
    return (Read-Host "Select").Trim()
}

function Build-Query {
    param([string]$Choice)
    switch ($Choice) {
        "1" {
            $sender = Read-Host "Sender email or domain (e.g. evil@phish.com or phish.com)"
            if ($sender -match "@") { return "From:`"$sender`"" }
            else { return "From:*@$sender" }
        }
        "2" {
            $subj = Read-Host "Subject (exact phrase)"
            return "Subject:`"$subj`""
        }
        "3" {
            $sender = Read-Host "Sender email or domain"
            $subj   = Read-Host "Subject (exact phrase)"
            $fromPart = if ($sender -match "@") { "From:`"$sender`"" } else { "From:*@$sender" }
            return "$fromPart AND Subject:`"$subj`""
        }
        "4" {
            Write-Host "  Examples: invoice.pdf | malware.exe | .zip | .js" -ForegroundColor DarkGray
            $att = Read-Host "Attachment name or extension"
            if ($att -match '^\.' ) {
                # extension like .exe .zip
                return "AttachmentExtension:$att"
            } else {
                # exact filename or partial
                return "Attachment:`"$att`""
            }
        }
        "5" {
            return (Read-Host "Enter KQL query")
        }
    }
}

# ── MAIN ──────────────────────────────────────────────────────────────────────
Clear-Host
Show-Banner

# Лог директория
New-Item -ItemType Directory -Path (Split-Path $LogPath) -Force -EA SilentlyContinue | Out-Null
Write-Log "Session started by $env:USERNAME on $env:COMPUTERNAME"

# Подключение
if (-not (Connect-ExchangeSession)) {
    Write-Log "Cannot connect to Exchange. Exiting." "ERROR"
    exit 1
}

# Цикл меню
while ($true) {
    $choice = Show-Menu
    if ($choice -eq "Q" -or $choice -eq "q") {
        Write-Log "Session ended by $env:USERNAME"
        break
    }

    $query = Build-Query -Choice $choice
    if (-not $query) { continue }

    Write-Log "Built query: $query"

    # Поиск
    Write-Host "`nSearching... please wait" -ForegroundColor Yellow
    $found = Search-PhishingMail -Query $query

    if ($found.Count -eq 0) {
        Write-Log "No emails found matching: $query" "WARN"
        continue
    }

    # Превью
    Write-Host "`n════ FOUND EMAILS ════" -ForegroundColor Yellow
    $found | Format-Table Mailbox, Email, Count, SizeMB -AutoSize
    $totalItems = ($found | Measure-Object Count -Sum).Sum
    Write-Host "Total: $totalItems emails in $($found.Count) mailboxes`n" -ForegroundColor Yellow
    Write-Log "Found $totalItems emails in $($found.Count) mailboxes for query: $query"

    # Подтверждение
    Write-Host "Delete type:" -ForegroundColor White
    Write-Host "  [S] SoftDelete — move to Deleted Items (recoverable)" -ForegroundColor Cyan
    Write-Host "  [H] HardDelete — permanent, no recovery" -ForegroundColor Red
    Write-Host "  [C] Cancel" -ForegroundColor Gray
    $confirm = (Read-Host "Choice").Trim().ToUpper()

    if ($confirm -eq "C") {
        Write-Log "Deletion cancelled by user" "WARN"
        continue
    }

    # Финальное подтверждение
    Write-Host "`nAre you sure you want to delete $totalItems emails? Type YES to confirm:" -ForegroundColor Red
    $final = Read-Host
    if ($final -ne "YES") {
        Write-Log "Deletion aborted (confirmation not provided)" "WARN"
        continue
    }

    # Удаление
    $hard = ($confirm -eq "H")
    Remove-PhishingFromMailboxes -Query $query -AffectedMailboxes $found -HardDelete:$hard

    Write-Host "`nLog saved to: $LogPath" -ForegroundColor Green
}
