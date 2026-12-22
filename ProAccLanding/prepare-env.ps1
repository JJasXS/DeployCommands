param(
    [Parameter(Mandatory = $true)][string]$EnvPath,
    [Parameter(Mandatory = $true)][ValidateSet('validate', 'manage', 'service')][string]$Action,
    [string]$DataDir = '',
    [string]$AppDir = '',
    [string]$Service = ''
)

# Reads the ProAcc Landing CMS settings file (.env) kept OUTSIDE the app folder,
# so it survives every redeploy. Secret values are never printed.

if (-not (Test-Path -LiteralPath $EnvPath)) {
    Write-Host "ERROR: settings file missing: $EnvPath"
    exit 2
}

$map = [ordered]@{}
Get-Content -LiteralPath $EnvPath | ForEach-Object {
    if ($_ -match '^\s*#') { return }
    if ($_ -match '^\s*([A-Za-z0-9_]+)\s*=\s*(.*)\s*$') {
        $map[$matches[1]] = $matches[2].Trim().Trim('"')
    }
}

function Test-Filled($key) {
    return $map.Contains($key) -and -not [string]::IsNullOrWhiteSpace($map[$key])
}

if ($Action -eq 'validate') {
    $need = @('PROACC_HOSTS', 'AWS_REGION', 'AWS_ACCESS_KEY_ID', 'AWS_SECRET_ACCESS_KEY', 'TENANT_BOOTSTRAP_API_URL')
    $bad = @($need | Where-Object { -not (Test-Filled $_) })
    if ($bad.Count -gt 0) {
        Write-Host ("ERROR: missing/empty in settings file: " + ($bad -join ', '))
        Write-Host "File: $EnvPath"
        exit 3
    }
    if ($map['PROACC_HOSTS'] -match '\*|\s') {
        Write-Host "ERROR: PROACC_HOSTS must be comma-separated real hostnames, no spaces or wildcard."
        exit 3
    }
    # Django needs a persistent secret key (50+ chars). Create it once and keep it.
    if (-not (Test-Filled 'PROACC_SECRET_KEY') -or $map['PROACC_SECRET_KEY'].Length -lt 50) {
        $bytes = New-Object byte[] 48
        [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
        $key = ([Convert]::ToBase64String($bytes)) -replace '[^A-Za-z0-9]', 'x'
        $lines = @(Get-Content -LiteralPath $EnvPath | Where-Object { $_ -notmatch '^\s*PROACC_SECRET_KEY\s*=' })
        $lines += "PROACC_SECRET_KEY=$key"
        Set-Content -LiteralPath $EnvPath -Value $lines -Encoding UTF8
        Write-Host "  Generated a persistent PROACC_SECRET_KEY (stored in the settings file)."
    }
    Write-Host "  Settings file OK."
    exit 0
}

# Environment shared by the management commands and the Windows service.
$hosts = $map['PROACC_HOSTS']
if ($hosts -notmatch '(^|,)127\.0\.0\.1(,|$)') { $hosts = "$hosts,127.0.0.1" }
$envPairs = [ordered]@{
    PYTHONUNBUFFERED = '1'
    PROACC_PRODUCTION = '1'
    PROACC_DATA = $DataDir
    PROACC_LIKES_DB = (Join-Path $DataDir 'likes.sqlite3')
}
foreach ($k in $map.Keys) { $envPairs[$k] = $map[$k] }
$envPairs['PROACC_HOSTS'] = $hosts

if ($Action -eq 'manage') {
    foreach ($k in $envPairs.Keys) { Set-Item -Path "Env:$k" -Value $envPairs[$k] }
    $py = Join-Path $AppDir '.venv\Scripts\python.exe'
    Set-Location -LiteralPath $AppDir
    foreach ($cmd in @(@('migrate', '--noinput'), @('seed_site'), @('collectstatic', '--noinput', '-v', '0'), @('check'))) {
        Write-Host ("  manage.py " + ($cmd -join ' '))
        & $py manage.py @cmd
        if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: manage.py $($cmd[0]) failed."; exit 4 }
    }
    exit 0
}

if ($Action -eq 'service') {
    $pairs = @($envPairs.Keys | ForEach-Object { "$_=$($envPairs[$_])" })
    & nssm set $Service AppEnvironmentExtra @pairs | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host "ERROR: could not set the service environment."; exit 5 }
    Write-Host ("  Service environment set (" + $pairs.Count + " values).")
    exit 0
}
