param(
    [Parameter(Mandatory = $true)]
    [string]$EnvPath
)

if (-not (Test-Path -LiteralPath $EnvPath)) {
    Write-Host "ERROR: .env file missing: $EnvPath"
    exit 2
}

$map = @{}
Get-Content -LiteralPath $EnvPath | ForEach-Object {
    $line = $_
    if ($line -match '^\s*#') { return }
    if ($line -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)\s*$') {
        $map[$matches[1]] = $matches[2].Trim().Trim('"')
    }
}

# Firebird__User / Firebird__Password: required since ABS-T04 (no automatic SYSDBA/masterkey fallback)
$need = @('TENANT_CODE', 'AWS_REGION', 'AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY', 'Firebird__User', 'Firebird__Password')
$bad = @()
foreach ($k in $need) {
    if (-not $map.ContainsKey($k) -or [string]::IsNullOrWhiteSpace($map[$k])) {
        $bad += $k
    }
}

$tenantApiUrl = ''
if ($map.ContainsKey('TENANT_BOOTSTRAP_API_URL') -and -not [string]::IsNullOrWhiteSpace($map['TENANT_BOOTSTRAP_API_URL'])) {
    $tenantApiUrl = $map['TENANT_BOOTSTRAP_API_URL'].Trim()
} elseif ($map.ContainsKey('TenantBootstrap__AwsApiBaseUrl') -and -not [string]::IsNullOrWhiteSpace($map['TenantBootstrap__AwsApiBaseUrl'])) {
    $tenantApiUrl = $map['TenantBootstrap__AwsApiBaseUrl'].Trim()
}
if ([string]::IsNullOrWhiteSpace($tenantApiUrl)) {
    $bad += 'TENANT_BOOTSTRAP_API_URL'
}

if ($bad.Count -gt 0) {
    Write-Host ("ERROR: missing/empty: " + ($bad -join ', '))
    exit 3
}

Write-Host ("OK: TENANT_CODE=" + $map['TENANT_CODE'] + "  TENANT_API_URL set  AWS_REGION=" + $map['AWS_REGION'])
exit 0
