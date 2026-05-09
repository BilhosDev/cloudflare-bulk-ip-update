<#
.SYNOPSIS
    Interactive PowerShell tool that bulk-replaces an IP across all Cloudflare A records.

.DESCRIPTION
    Two modes:
      * Interactive (default): a guided wizard asks for language, API token,
        validates the token live, then asks for the old/new IP and confirms
        before applying changes.
      * Non-interactive (CI/automation): pass -ApiToken, -OldIp and -NewIp to
        skip the prompts. Add -NonInteractive to fail fast if any required
        input is missing.

    The script preserves each record's existing TTL and proxied flag, writes a
    timestamped CSV log of every change, and works with both user-scoped
    (cfut_*) and account-scoped (cfat_*) tokens.

.PARAMETER ApiToken
    Cloudflare API token with 'Zone:Read' and 'DNS:Edit' permissions.
    Falls back to the CLOUDFLARE_API_TOKEN env var if not supplied.

.PARAMETER OldIp
    The IPv4 address to search for in A records. Prompted if not provided.

.PARAMETER NewIp
    The IPv4 address that will replace OldIp. Prompted if not provided.

.PARAMETER AccountId
    (Optional) Account ID for account-scoped (cfat_*) tokens. Falls back to
    the CLOUDFLARE_ACCOUNT_ID env var.

.PARAMETER Lang
    UI language. 'en' or 'tr'. Prompted on start if not supplied.

.PARAMETER DryRun
    Show what would change without making any API writes.

.PARAMETER NonInteractive
    Disable all prompts. Useful for CI. Missing required input will abort.

.EXAMPLE
    # Fully interactive
    .\Update-CloudflareIP.ps1

.EXAMPLE
    # Non-interactive (env var carries the token)
    $env:CLOUDFLARE_API_TOKEN = 'cfut_...'
    .\Update-CloudflareIP.ps1 -OldIp 203.0.113.10 -NewIp 198.51.100.20 -NonInteractive
#>

[CmdletBinding()]
param(
    [string]$ApiToken  = $env:CLOUDFLARE_API_TOKEN,
    [string]$OldIp,
    [string]$NewIp,
    [string]$AccountId = $env:CLOUDFLARE_ACCOUNT_ID,
    [ValidateSet('en','tr')] [string]$Lang,
    [switch]$DryRun,
    [switch]$NonInteractive
)

$ErrorActionPreference = 'Stop'
$ProgressPreference    = 'SilentlyContinue'

# TLS 1.2 (may be required on Windows PowerShell 5.1)
try {
    [Net.ServicePointManager]::SecurityProtocol =
        [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
} catch {}

# UTF-8 output (so TR characters render correctly)
try { [Console]::OutputEncoding = [Text.Encoding]::UTF8 } catch {}

# ---------------- i18n ----------------
$Strings = @{
    en = @{
        title         = 'Cloudflare Bulk IP Update'
        subtitle      = 'Replace an IP across all A records in your Cloudflare account.'
        chooseLang    = 'Choose language / Dil seçin'
        langOpts      = '  [1] English   [2] Türkçe'
        langPrompt    = '  Selection / Seçim'
        invalidChoice = 'Invalid choice. Please enter 1 or 2.'
        step1         = 'Step 1 of 4 - API Token'
        tokenHint     = "Required permissions: Zone:Read + DNS:Edit. Input is hidden as you type."
        tokenPrompt   = 'Paste your Cloudflare API token'
        tokenEmpty    = 'Token cannot be empty.'
        tokenChecking = 'Verifying token...'
        tokenInvalid  = 'Token is invalid or rejected by Cloudflare. Please try again.'
        tokenOk       = 'Token is valid.'
        zonesLoading  = 'Loading zones accessible to this token...'
        zonesFound    = 'Token has access to {0} zone(s).'
        zonesNone     = 'Token did not return any zones. It probably lacks Zone:Read permission.'
        step2         = 'Step 2 of 4 - IP addresses'
        oldIpPrompt   = 'Old IP (the one to search and replace)'
        newIpPrompt   = 'New IP (the value to write)'
        invalidIp     = '"{0}" is not a valid IPv4 address.'
        sameIp        = 'Old IP and New IP cannot be the same.'
        scanning      = 'Scanning {0} zone(s) for "{1}"...'
        matchCount    = 'Found {0} matching A record(s) across {1} zone(s).'
        noMatches     = 'No A records found with that IP. Nothing to update.'
        step3         = 'Step 3 of 4 - Confirmation'
        plan          = 'The following A records will be updated:'
        confirmPrompt = 'Apply these changes? (y/N)'
        cancelled     = 'Cancelled by user. No changes were made.'
        step4         = 'Step 4 of 4 - Applying changes'
        summary       = 'Summary'
        sumMatched    = 'Matched : {0}'
        sumUpdated    = 'Updated : {0}'
        sumFailed     = 'Failed  : {0}'
        logSaved      = 'Log file: {0}'
        dryNote       = 'DRY-RUN mode: no changes were applied.'
        bye           = 'Done.'
        yesPattern    = '^(y|yes)$'
    }
    tr = @{
        title         = 'Cloudflare Toplu IP Guncelleme'
        subtitle      = "Cloudflare hesabinizdaki tum A kayitlarinda IP'yi toplu olarak degistirin."
        chooseLang    = 'Choose language / Dil secin'
        langOpts      = '  [1] English   [2] Turkce'
        langPrompt    = '  Selection / Secim'
        invalidChoice = 'Gecersiz secim. Lutfen 1 veya 2 girin.'
        step1         = 'Adim 1 / 4 - API Token'
        tokenHint     = 'Gerekli izinler: Zone:Read + DNS:Edit. Yazdiginiz karakterler ekranda gorunmez.'
        tokenPrompt   = 'Cloudflare API token bilgisini yapistirin'
        tokenEmpty    = 'Token bos olamaz.'
        tokenChecking = 'Token dogrulaniyor...'
        tokenInvalid  = 'Token gecersiz veya Cloudflare tarafindan reddedildi. Lutfen tekrar deneyin.'
        tokenOk       = 'Token gecerli.'
        zonesLoading  = 'Bu token ile erisilebilen zone listesi aliniyor...'
        zonesFound    = 'Token {0} zone uzerinde yetkili.'
        zonesNone     = 'Token hicbir zone dondurmedi. Muhtemelen Zone:Read izni eksik.'
        step2         = 'Adim 2 / 4 - IP adresleri'
        oldIpPrompt   = 'Eski IP (aranip degistirilecek)'
        newIpPrompt   = 'Yeni IP (yazilacak deger)'
        invalidIp     = '"{0}" gecerli bir IPv4 adresi degil.'
        sameIp        = 'Eski IP ile Yeni IP ayni olamaz.'
        scanning      = '"{1}" icin {0} zone taraniyor...'
        matchCount    = '{0} A kaydi, {1} zone icinde eslesti.'
        noMatches     = 'Bu IP icin eslesen A kaydi bulunamadi. Yapilacak islem yok.'
        step3         = 'Adim 3 / 4 - Onay'
        plan          = 'Asagidaki A kayitlari guncellenecek:'
        confirmPrompt = 'Bu degisiklikleri uygula? (e/H)'
        cancelled     = 'Kullanici iptal etti. Hicbir degisiklik yapilmadi.'
        step4         = 'Adim 4 / 4 - Degisiklikler uygulaniyor'
        summary       = 'Ozet'
        sumMatched    = 'Eslesen     : {0}'
        sumUpdated    = 'Guncellenen : {0}'
        sumFailed     = 'Hatali      : {0}'
        logSaved      = 'Log dosyasi : {0}'
        dryNote       = 'DRY-RUN modu: hicbir degisiklik uygulanmadi.'
        bye           = 'Tamamlandi.'
        yesPattern    = '^(e|evet|y|yes)$'
    }
}

function T {
    param([string]$Key)
    $val = $Strings[$script:Lang][$Key]
    if ($null -eq $val) { return $Key }
    return $val
}

# ---------------- UI helpers ----------------
function Write-Banner {
    param([string]$Text, [ConsoleColor]$Color = 'Cyan')
    $line = '=' * 60
    Write-Host ''
    Write-Host $line -ForegroundColor DarkCyan
    Write-Host ('  ' + $Text) -ForegroundColor $Color
    Write-Host $line -ForegroundColor DarkCyan
}
function Write-Step {
    param([string]$Text)
    Write-Host ''
    Write-Host ('--- ' + $Text + ' ---') -ForegroundColor Yellow
}
function Write-Ok   { param([string]$T) Write-Host ('  + ' + $T) -ForegroundColor Green }
function Write-Bad  { param([string]$T) Write-Host ('  ! ' + $T) -ForegroundColor Red }
function Write-Info { param([string]$T) Write-Host ('  > ' + $T) -ForegroundColor Gray }

# ---------------- Validation ----------------
function Test-IPv4 {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $false }
    return $Value -match '^(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)$'
}

# ---------------- Cloudflare API ----------------
function New-CFHeaders {
    param([string]$Token)
    return @{
        'Authorization' = "Bearer $Token"
        'Content-Type'  = 'application/json'
    }
}

function Invoke-CF {
    param(
        [Parameter(Mandatory)] [string]$Method,
        [Parameter(Mandatory)] [string]$Uri,
        [Parameter(Mandatory)] [hashtable]$Headers,
        [object]$Body
    )
    $params = @{
        Method  = $Method
        Uri     = $Uri
        Headers = $Headers
    }
    if ($null -ne $Body) {
        $params.Body = ($Body | ConvertTo-Json -Depth 10 -Compress)
    }
    try {
        return Invoke-RestMethod @params
    } catch {
        $msg = $_.Exception.Message
        if ($_.ErrorDetails -and $_.ErrorDetails.Message) { $msg = $_.ErrorDetails.Message }
        throw "Cloudflare API error ($Method $Uri): $msg"
    }
}

function Test-CFToken {
    param([string]$Token, [string]$Account)
    $headers = New-CFHeaders -Token $Token
    $isAccount = $Token.StartsWith('cfat_')
    $uri = if ($isAccount -and $Account) {
        "https://api.cloudflare.com/client/v4/accounts/$Account/tokens/verify"
    } else {
        'https://api.cloudflare.com/client/v4/user/tokens/verify'
    }
    try {
        $r = Invoke-CF -Method GET -Uri $uri -Headers $headers
        return [bool]$r.success
    } catch {
        return $false
    }
}

function Get-CFZones {
    param([string]$Token, [string]$Account)
    $headers = New-CFHeaders -Token $Token
    $zones = New-Object System.Collections.Generic.List[object]
    $page = 1
    $per  = 50
    $accountFilter = if ($Account) { "&account.id=$Account" } else { '' }
    while ($true) {
        $uri = "https://api.cloudflare.com/client/v4/zones?per_page=$per&page=$page$accountFilter"
        $r = Invoke-CF -Method GET -Uri $uri -Headers $headers
        if (-not $r.success) { throw 'Failed to list zones.' }
        foreach ($z in $r.result) { [void]$zones.Add($z) }
        $tp = $r.result_info.total_pages
        if ($page -ge $tp -or $r.result.Count -eq 0) { break }
        $page++
    }
    return $zones
}

function Get-CFMatchingARecords {
    param([string]$Token, [string]$ZoneId, [string]$Ip)
    $headers = New-CFHeaders -Token $Token
    $records = New-Object System.Collections.Generic.List[object]
    $page = 1
    $per  = 100
    while ($true) {
        $uri = "https://api.cloudflare.com/client/v4/zones/$ZoneId/dns_records?type=A&content=$Ip&per_page=$per&page=$page"
        $r = Invoke-CF -Method GET -Uri $uri -Headers $headers
        if (-not $r.success) { throw 'Failed to list DNS records.' }
        foreach ($rec in $r.result) { [void]$records.Add($rec) }
        $tp = $r.result_info.total_pages
        if ($page -ge $tp -or $r.result.Count -eq 0) { break }
        $page++
    }
    return $records
}

function Update-CFARecord {
    param(
        [string]$Token,
        [string]$ZoneId,
        [object]$Record,
        [string]$NewIp
    )
    $headers = New-CFHeaders -Token $Token
    $body = @{
        type    = 'A'
        name    = $Record.name
        content = $NewIp
        ttl     = $Record.ttl
        proxied = $Record.proxied
    }
    if ($Record.PSObject.Properties.Name -contains 'comment' -and $Record.comment) {
        $body.comment = $Record.comment
    }
    $uri = "https://api.cloudflare.com/client/v4/zones/$ZoneId/dns_records/$($Record.id)"
    $r = Invoke-CF -Method PUT -Uri $uri -Headers $headers -Body $body
    if (-not $r.success) {
        throw "Update failed: $($r.errors | ConvertTo-Json -Compress)"
    }
}

# ---------------- Prompts ----------------
function Read-SecretToken {
    param([string]$Prompt)
    $secure = Read-Host -Prompt $Prompt -AsSecureString
    $bstr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
    try {
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($bstr)
    } finally {
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($bstr)
    }
}

# ---------------- Main ----------------
$Interactive = -not $NonInteractive

# Step 0: Language
if (-not $Lang) {
    if ($Interactive) {
        Write-Host ''
        Write-Host ('=' * 60) -ForegroundColor DarkCyan
        Write-Host '  Cloudflare Bulk IP Update' -ForegroundColor Cyan
        Write-Host ('=' * 60) -ForegroundColor DarkCyan
        Write-Host ''
        Write-Host '  Choose language / Dil secin'
        Write-Host '    [1] English'
        Write-Host '    [2] Turkce'
        Write-Host ''
        while ($true) {
            $ans = Read-Host '  Selection / Secim'
            if ($ans -eq '1') { $script:Lang = 'en'; break }
            if ($ans -eq '2') { $script:Lang = 'tr'; break }
            Write-Host '  ! Invalid choice. / Gecersiz secim.' -ForegroundColor Red
        }
    } else {
        $script:Lang = 'en'
    }
} else {
    $script:Lang = $Lang
}

Write-Banner (T 'title')
Write-Host ('  ' + (T 'subtitle')) -ForegroundColor Gray
if ($DryRun) { Write-Host '  [DRY-RUN]' -ForegroundColor Magenta }

# Step 1: Token (with live verification, retry loop)
Write-Step (T 'step1')
while ($true) {
    if ([string]::IsNullOrWhiteSpace($ApiToken)) {
        if (-not $Interactive) { throw 'ApiToken is required (param or CLOUDFLARE_API_TOKEN).' }
        Write-Info (T 'tokenHint')
        $ApiToken = Read-SecretToken ('  ' + (T 'tokenPrompt'))
        if ([string]::IsNullOrWhiteSpace($ApiToken)) {
            Write-Bad (T 'tokenEmpty')
            continue
        }
    }
    Write-Info (T 'tokenChecking')
    if (Test-CFToken -Token $ApiToken -Account $AccountId) {
        Write-Ok (T 'tokenOk')
        break
    }
    Write-Bad (T 'tokenInvalid')
    if (-not $Interactive) { exit 1 }
    $ApiToken = $null
}

Write-Info (T 'zonesLoading')
$zones = Get-CFZones -Token $ApiToken -Account $AccountId
if ($zones.Count -eq 0) {
    Write-Bad (T 'zonesNone')
    exit 1
}
Write-Ok ((T 'zonesFound') -f $zones.Count)

# Step 2: Old IP, scan, then New IP
Write-Step (T 'step2')
while (-not (Test-IPv4 $OldIp)) {
    if (-not $Interactive) { throw 'OldIp must be a valid IPv4 address.' }
    if ($OldIp) { Write-Bad ((T 'invalidIp') -f $OldIp) }
    $OldIp = Read-Host ('  ' + (T 'oldIpPrompt'))
}

Write-Info ((T 'scanning') -f $zones.Count, $OldIp)
$plan = New-Object System.Collections.Generic.List[object]
foreach ($z in $zones) {
    $found = @(Get-CFMatchingARecords -Token $ApiToken -ZoneId $z.id -Ip $OldIp)
    foreach ($m in $found) {
        $plan.Add([pscustomobject]@{ Zone = $z; Record = $m })
    }
}

$matchedZones = @($plan | ForEach-Object { $_.Zone.id } | Sort-Object -Unique).Count
if ($plan.Count -eq 0) {
    Write-Bad (T 'noMatches')
    exit 0
}
Write-Ok ((T 'matchCount') -f $plan.Count, $matchedZones)

while (-not (Test-IPv4 $NewIp) -or $NewIp -eq $OldIp) {
    if (-not $Interactive) {
        throw 'NewIp must be a valid IPv4 address different from OldIp.'
    }
    if ($NewIp -and -not (Test-IPv4 $NewIp)) {
        Write-Bad ((T 'invalidIp') -f $NewIp)
    } elseif ($NewIp -eq $OldIp) {
        Write-Bad (T 'sameIp')
    }
    $NewIp = Read-Host ('  ' + (T 'newIpPrompt'))
}

# Step 3: Confirmation
Write-Step (T 'step3')
Write-Host ('  ' + (T 'plan')) -ForegroundColor Gray
foreach ($p in $plan) {
    $proxiedStr = if ($p.Record.proxied) { 'proxied ' } else { 'dns-only' }
    Write-Host ('    [{0}] {1,-42} {2} -> {3}' -f $proxiedStr, $p.Record.name, $OldIp, $NewIp)
}
Write-Host ''
$proceed = $true
if ($Interactive -and -not $DryRun) {
    $ans = Read-Host ('  ' + (T 'confirmPrompt'))
    $proceed = $ans -match (T 'yesPattern')
}
if (-not $proceed) {
    Write-Bad (T 'cancelled')
    exit 0
}

# Step 4: Apply
Write-Step (T 'step4')
$summary = New-Object System.Collections.Generic.List[object]
$ok = 0
$fail = 0
$total = $plan.Count
$i = 0
foreach ($p in $plan) {
    $i++
    $label = ('  [{0,3}/{1,-3}] {2,-42}' -f $i, $total, $p.Record.name)
    Write-Host $label -NoNewline
    if ($DryRun) {
        Write-Host '   dry-run' -ForegroundColor Magenta
        $summary.Add([pscustomobject]@{ Zone=$p.Zone.name; Name=$p.Record.name; Status='dry-run' })
        continue
    }
    try {
        Update-CFARecord -Token $ApiToken -ZoneId $p.Zone.id -Record $p.Record -NewIp $NewIp
        Write-Host '   OK' -ForegroundColor Green
        $ok++
        $summary.Add([pscustomobject]@{ Zone=$p.Zone.name; Name=$p.Record.name; Status='updated' })
    } catch {
        Write-Host ('   FAIL: ' + $_.Exception.Message) -ForegroundColor Red
        $fail++
        $summary.Add([pscustomobject]@{ Zone=$p.Zone.name; Name=$p.Record.name; Status='failed'; Error=$_.Exception.Message })
    }
}

# Summary
Write-Banner (T 'summary') 'Yellow'
Write-Host ('  ' + ((T 'sumMatched') -f $plan.Count))
Write-Host ('  ' + ((T 'sumUpdated') -f $ok)) -ForegroundColor Green
$failColor = if ($fail -gt 0) { 'Red' } else { 'DarkGray' }
Write-Host ('  ' + ((T 'sumFailed') -f $fail)) -ForegroundColor $failColor
if ($DryRun) {
    Write-Host ''
    Write-Host ('  ' + (T 'dryNote')) -ForegroundColor Magenta
}

if ($summary.Count -gt 0) {
    $logPath = Join-Path $PSScriptRoot ("cf-update-{0}.csv" -f (Get-Date -Format 'yyyyMMdd-HHmmss'))
    $summary | Export-Csv -Path $logPath -NoTypeInformation -Encoding UTF8
    Write-Host ''
    Write-Host ('  ' + ((T 'logSaved') -f $logPath)) -ForegroundColor DarkCyan
}

Write-Host ''
Write-Ok (T 'bye')
Write-Host ''
