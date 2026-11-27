param(
    [Parameter(Mandatory = $true)]
    [string]$EnvPath
)

# Sets the SDK settings in the prepared .env and removes any SDK login left in it
# (the login now comes from the AWS secret proacc/tenant/<TENANT_CODE>/sdkConnections).
$wanted = [ordered]@{
    'SqlAccSdk__AllowLiveCom'      = 'true'
    'SqlAccSdk__RecordWrites'      = 'Sdk'
    'SqlAccSdk__CredentialSource'  = 'SecretsManager'
    'SalesOrderWrite__Provider'    = 'Sdk'
    'StockTransferWrite__Provider' = 'Sdk'
}

$keys = ($wanted.Keys | ForEach-Object { [regex]::Escape($_) }) -join '|'
$kept = @(Get-Content -LiteralPath $EnvPath | Where-Object {
    $_ -notmatch "^\s*($keys)\s*=" -and
    $_ -notmatch '^\s*PROACC_SQLACC_SDK_' -and
    $_ -ne '# SQL Account SDK (set by the deploy script)'
})

$lines = $kept + '# SQL Account SDK (set by the deploy script)' +
    ($wanted.GetEnumerator() | ForEach-Object { "$($_.Key)=$($_.Value)" })

# UTF-8 without BOM, so the first key is read correctly.
[System.IO.File]::WriteAllLines($EnvPath, [string[]]$lines)
