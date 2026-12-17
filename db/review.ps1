param(
    [Parameter(Mandatory)]
    [ValidateSet('list','review','approve','reject','export')]
    [string]$Action,
    [guid]$Id
)
$ErrorActionPreference = 'Stop'
$token = [Environment]::GetEnvironmentVariable('GULKEY_REVIEW_TOKEN')
if (!$token) {
    $encryptedPath = Join-Path (Split-Path -Parent $PSScriptRoot) '.env.review-admin'
    if (!(Test-Path -LiteralPath $encryptedPath)) {
        throw 'Set GULKEY_REVIEW_TOKEN in the operator environment.'
    }
    $secure = Get-Content -Raw -LiteralPath $encryptedPath | ConvertTo-SecureString
    $token = [System.Net.NetworkCredential]::new('', $secure).Password
}
$payload = @{ action = $Action }
if ($Action -in @('approve','reject')) {
    if ($Id -eq [guid]::Empty) { throw 'Pass the reviewed record ID with -Id.' }
    $payload.id = $Id.ToString()
}
$result = Invoke-RestMethod -Uri 'https://gulkey--fast.expo.app/review' -Method Post -TimeoutSec 30 `
    -Headers @{ Authorization = "Bearer $token" } -ContentType 'application/json' `
    -Body ($payload | ConvertTo-Json -Compress)
$result | ConvertTo-Json -Depth 8
