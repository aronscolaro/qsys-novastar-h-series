param(
  [string]$PluginDirectory = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'QSC\Q-Sys Designer\Plugins')
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$source = Join-Path $projectRoot 'Novastar_HSeries_OpenAPI.qplugx'
$destination = Join-Path $PluginDirectory 'Novastar_HSeries_OpenAPI.qplugx'
$plaintextDestination = Join-Path $PluginDirectory 'Novastar_HSeries_OpenAPI.qplug'
$archiveDirectory = Join-Path $projectRoot 'archive\previous-plugins'
$pluginId = '2a695b3a-91ca-4266-b557-5aeed83df03a'

if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
  throw "Encrypted plugin not found: $source. Run tools\Build-Qplugx.ps1 first."
}

if (-not (Test-Path -LiteralPath $PluginDirectory -PathType Container)) {
  throw "Q-SYS plugin directory not found: $PluginDirectory"
}

$sourceHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $source).Hash
if (Test-Path -LiteralPath $destination -PathType Leaf) {
  $previousHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $destination).Hash
  if ($previousHash -ne $sourceHash) {
    New-Item -ItemType Directory -Path $archiveDirectory -Force | Out-Null
    $previousArchive = Join-Path $archiveDirectory "Novastar_HSeries_OpenAPI_previous_$($previousHash.Substring(0, 12)).qplugx"
    if (Test-Path -LiteralPath $previousArchive -PathType Leaf) {
      if ((Get-FileHash -Algorithm SHA256 -LiteralPath $previousArchive).Hash -ne $previousHash) {
        throw "Archive collision for $previousArchive"
      }
      Remove-Item -LiteralPath $destination -Force
    }
    else {
      Move-Item -LiteralPath $destination -Destination $previousArchive
    }
  }
}

if (Test-Path -LiteralPath $plaintextDestination -PathType Leaf) {
  New-Item -ItemType Directory -Path $archiveDirectory -Force | Out-Null
  $plaintextHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $plaintextDestination).Hash
  $archiveName = "Novastar_HSeries_OpenAPI_plaintext_$($plaintextHash.Substring(0, 12)).qplug"
  $archivePath = Join-Path $archiveDirectory $archiveName
  if (Test-Path -LiteralPath $archivePath -PathType Leaf) {
    if ((Get-FileHash -Algorithm SHA256 -LiteralPath $archivePath).Hash -ne $plaintextHash) {
      throw "Archive collision for $archivePath"
    }
    Remove-Item -LiteralPath $plaintextDestination -Force
  }
  else {
    Move-Item -LiteralPath $plaintextDestination -Destination $archivePath
  }
}

Copy-Item -LiteralPath $source -Destination $destination -Force

$installedHash = (Get-FileHash -Algorithm SHA256 -LiteralPath $destination).Hash
if ($sourceHash -ne $installedHash) {
  throw "Installed plugin hash does not match the project file."
}

$plaintextMatches = @(Get-ChildItem -LiteralPath $PluginDirectory -Filter '*.qplug' |
  Where-Object { Select-String -LiteralPath $_.FullName -SimpleMatch $pluginId -Quiet })
$activeMatches = @(Get-ChildItem -LiteralPath $PluginDirectory -File |
  Where-Object { $_.Name -in @('Novastar_HSeries_OpenAPI.qplug', 'Novastar_HSeries_OpenAPI.qplugx') })

if ($activeMatches.Count -ne 1) {
  Write-Warning "Expected one active NovaStar plugin artifact; found $($activeMatches.Count)."
}
if ($plaintextMatches.Count -ne 0) {
  Write-Warning "Found $($plaintextMatches.Count) active plaintext plugin(s) with ID $pluginId."
}

[pscustomobject]@{
  InstalledFile = $destination
  SHA256 = $installedHash
  ActiveArtifacts = $activeMatches.Count
  ActiveFiles = ($activeMatches.Name -join ', ')
  ActivePlaintextPluginIdMatches = $plaintextMatches.Count
}
