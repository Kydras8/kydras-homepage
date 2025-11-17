param(
  [string] $RepoRoot = (Get-Location).Path,
  [string] $WebProjectRel = "src\KydrasStorage.Web",
  [string] $SqliteRelPath = "App_Data\kydras.db",
  [switch] $NoDevFile,
  [switch] $Force
)

$ErrorActionPreference = "Stop"

function Backup-IfExists {
  param([string]$Path)
  if (Test-Path $Path) {
    $ts = Get-Date -Format "yyyyMMdd-HHmmss"
    $bak = "$Path.bak.$ts"
    Copy-Item -LiteralPath $Path -Destination $bak -Force
    Write-Host "  • Backup created: $bak"
  }
}

# Resolve paths
$WebDir = Join-Path $RepoRoot $WebProjectRel
if (-not (Test-Path $WebDir)) { throw "Web project directory not found: $WebDir" }

# Ensure App_Data exists
$DataDir = Join-Path $WebDir (Split-Path $SqliteRelPath -Parent)
New-Item -ItemType Directory -Force -Path $DataDir | Out-Null
Write-Host "Ensured data folder: $DataDir"

# File targets
$appsettingsPath = Join-Path $WebDir "appsettings.json"
$appsettingsDevPath = Join-Path $WebDir "appsettings.Development.json"

# JSON payloads
$baseJson = @"
{
  "ConnectionStrings": {
    "Default": "Data Source=$SqliteRelPath"
  },
  "Logging": {
    "LogLevel": {
      "Default": "Information",
      "Microsoft": "Warning",
      "Microsoft.AspNetCore": "Warning"
    }
  },
  "AllowedHosts": "*"
}
"@

$devJson = @"
{
  "Logging": {
    "LogLevel": {
      "Default": "Debug",
      "Microsoft": "Information",
      "Microsoft.AspNetCore": "Information"
    }
  }
}
"@

# Write appsettings.json (with backup if overwriting)
if (Test-Path $appsettingsPath) {
  if ($Force) { Backup-IfExists $appsettingsPath }
  else { Write-Host "appsettings.json exists. Use -Force to overwrite. Skipping."; $skipBase = $true }
}

if (-not $skipBase) {
  $baseJson | Set-Content -NoNewline -Encoding UTF8 $appsettingsPath
  Write-Host "Wrote: $appsettingsPath"
}

# Write appsettings.Development.json
if (-not $NoDevFile) {
  if (Test-Path $appsettingsDevPath) {
    if ($Force) { Backup-IfExists $appsettingsDevPath }
    else { Write-Host "appsettings.Development.json exists. Use -Force to overwrite. Skipping."; $skipDev = $true }
  }
  if (-not $skipDev) {
    $devJson | Set-Content -NoNewline -Encoding UTF8 $appsettingsDevPath
    Write-Host "Wrote: $appsettingsDevPath"
  }
}

# Optional: ensure .gitignore ignores the SQLite file if present
$gitIgnore = Join-Path $RepoRoot ".gitignore"
$ignoreLines = @(
  "src/KydrasStorage.Web/App_Data/",
  "src\KydrasStorage.Web\App_Data/"
)
if (Test-Path $gitIgnore) {
  $gi = Get-Content $gitIgnore -Raw
  $changed = $false
  foreach ($ln in $ignoreLines) {
    if ($gi -notmatch [regex]::Escape($ln)) {
      Add-Content $gitIgnore "`n$ln"
      $changed = $true
    }
  }
  if ($changed) { Write-Host "Updated .gitignore with App_Data/ entries." }
} else {
  ($ignoreLines -join "`n") | Set-Content -Encoding UTF8 $gitIgnore
  Write-Host "Created .gitignore with App_Data/ entries."
}

# Verify
$verify = @(
  [PSCustomObject]@{ File = "appsettings.json";                Exists = (Test-Path $appsettingsPath);                Size = (Get-Item $appsettingsPath).Length },
  [PSCustomObject]@{ File = "appsettings.Development.json";    Exists = (Test-Path $appsettingsDevPath);            Size = (Test-Path $appsettingsDevPath) ? (Get-Item $appsettingsDevPath).Length : 0 },
  [PSCustomObject]@{ File = "App_Data folder";                 Exists = (Test-Path $DataDir);                       Size = "" }
)
$verify | Format-Table -AutoSize