# Deploy the Sentinel website to /home/vibe/Websites/sentinel.
# Only web files are uploaded. Nginx, cloudflared and the relay config are
# one-time setup steps documented in README.md.

[CmdletBinding()]
param(
    [switch]$DryRun,
    [switch]$Force
)

$ErrorActionPreference = 'Stop'

$siteRoot = $PSScriptRoot
$vault = 'D:\Projects\vault-runner.exe'
$remoteRoot = '/home/vibe/Websites/sentinel'

$exclude = '\\README\.md$|\\deploy\.ps1$|\\og-source\.html$|\\infra\\'
$files = Get-ChildItem $siteRoot -Recurse -File | Where-Object { $_.FullName -notmatch $exclude }

if (-not $files) {
    throw "no web files found under $siteRoot"
}

if (-not (Test-Path $vault)) {
    throw "vault-runner not found at $vault"
}

$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$stage = $remoteRoot + '_new_' + $stamp
$old = $remoteRoot + '_old_' + $stamp

$dirs = $files |
    ForEach-Object { $_.DirectoryName.Substring($siteRoot.Length).TrimStart('\').Replace('\', '/') } |
    Where-Object { $_ } |
    Sort-Object -Unique

$mkdirArgs = @($stage)
foreach ($dir in $dirs) {
    $mkdirArgs += ($stage + '/' + $dir)
}

function Invoke-Vault {
    param([string[]]$VaultArgs)

    if ($DryRun) {
        Write-Host ("vault-runner " + ($VaultArgs -join ' '))
        return
    }

    & $vault @VaultArgs
}

Write-Host "Source: $siteRoot"
Write-Host "Target: $remoteRoot"
Write-Host "Files:  $($files.Count)"
Write-Host "Stage:  $stage"
Write-Host ""

if (-not $DryRun -and -not $Force) {
    $answer = Read-Host "Type DEPLOY to continue"
    if ($answer -ne 'DEPLOY') {
        throw 'Deploy cancelled.'
    }
}

Invoke-Vault -VaultArgs @('status')

Write-Host ""
Write-Host "Creating staging directories"
Invoke-Vault -VaultArgs (@('run', ('mkdir -p ' + ($mkdirArgs -join ' '))))
Invoke-Vault -VaultArgs @('run', "chown -R vibe:vibe $stage")

Write-Host ""
Write-Host "Uploading and verifying"

foreach ($file in $files) {
    $rel = $file.FullName.Substring($siteRoot.Length).TrimStart('\').Replace('\', '/')
    $remote = $stage + '/' + $rel
    $localHash = (Get-FileHash $file.FullName -Algorithm SHA256).Hash.ToLower()

    Invoke-Vault -VaultArgs @('put', $file.FullName, $remote)

    if (-not $DryRun) {
        $remoteOut = Invoke-Vault -VaultArgs @('run', "sha256sum $remote") | Out-String
        if ($remoteOut -match '([a-fA-F0-9]{64})') {
            $remoteHash = $matches[1].ToLower()
        }
        else {
            throw "could not read remote hash for $remote"
        }
        if ($remoteHash -ne $localHash) {
            throw "hash mismatch for $remote"
        }
    }

    Write-Host ("  ok  {0}" -f $rel)
}

Write-Host ""
Write-Host "Swapping the live tree"
Invoke-Vault -VaultArgs @('run', "mv $remoteRoot $old")
Invoke-Vault -VaultArgs @('run', "mv $stage $remoteRoot")

if ($DryRun) {
    Write-Host ""
    Write-Host "Dry run complete. Nothing was changed."
    exit 0
}

Write-Host ""
Write-Host "Live checks"

$checks = @(
    @{ Name = 'landing'; Url = "https://sentinel2fa.xyz/" },
    @{ Name = 'docs'; Url = "https://sentinel2fa.xyz/docs/" },
    @{ Name = 'og'; Url = "https://sentinel2fa.xyz/assets/img/og.png" },
    @{ Name = 'relay'; Url = "https://relay.sentinel2fa.xyz/api/v1/health" }
)

foreach ($check in $checks) {
    $code = curl.exe -s -o NUL -w "%{http_code}" --max-time 25 $check.Url
    Write-Host ("  {0}  {1}  {2}" -f $code, $check.Name, $check.Url)
}

$landing = curl.exe -s --max-time 25 https://sentinel2fa.xyz/
if ($landing -match 'Your PC' -and $landing -match 'within reach') {
    Write-Host ""
    Write-Host "Landing copy check: OK"
}
else {
    Write-Warning "Landing copy not found on the live domain. Check nginx and the site root."
}

$health = curl.exe -s --max-time 25 https://relay.sentinel2fa.xyz/api/v1/health
if ($health -match '"ok"') {
    Write-Host "Relay API check: OK"
}
else {
    Write-Warning "Relay API check failed. Check nginx relay proxy and sentinel.service."
}

Write-Host ""
Write-Host "Rollback:"
Write-Host ("  vault-runner run `"mv {0} {1}_failed_{2}`"" -f $remoteRoot, $remoteRoot, $stamp)
Write-Host ("  vault-runner run `"mv {0} {1}`"" -f $old, $remoteRoot)
Write-Host ""
Write-Host "If the HTML is cached, purge https://sentinel2fa.xyz/ in Cloudflare."
