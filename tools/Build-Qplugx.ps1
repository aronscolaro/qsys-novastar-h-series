param(
  [string]$PluginToolDirectory = ''
)

$ErrorActionPreference = 'Stop'

$projectRoot = Split-Path -Parent $PSScriptRoot
$source = Join-Path $projectRoot 'Novastar_HSeries_OpenAPI.qplug'
$output = Join-Path $projectRoot 'Novastar_HSeries_OpenAPI.qplugx'
$pinnedCommit = 'a3e0917ce61afb8d122bd17765027f712d514df7'
$expectedToolHash = '11F4D11029E0E4C8D47AC7EC2993148B01EB949D742589B6B5C9A3BA6C2BD03B'

if ([string]::IsNullOrWhiteSpace($PluginToolDirectory)) {
  $PluginToolDirectory = Join-Path $env:LOCALAPPDATA "QSysPluginEncryptionTool\$pinnedCommit\release"
}

$tool = Join-Path $PluginToolDirectory 'plugin_tool_release.exe'
if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
  throw "Plugin source not found: $source"
}
if (-not (Test-Path -LiteralPath $tool -PathType Leaf)) {
  throw "Q-SYS Plugin Encryption Tool not found: $tool"
}

$toolHash = (Get-FileHash -LiteralPath $tool -Algorithm SHA256).Hash
if ($toolHash -ne $expectedToolHash) {
  throw "Unexpected encryption tool SHA-256. Expected $expectedToolHash, received $toolHash."
}

Push-Location $PluginToolDirectory
try {
  & $tool encrypt $source $output
  if ($LASTEXITCODE -ne 0) {
    throw "Q-SYS plugin encryption failed with exit code $LASTEXITCODE."
  }
}
finally {
  Pop-Location
}

if (-not (Test-Path -LiteralPath $output -PathType Leaf)) {
  throw "Encrypted plugin was not generated: $output"
}

$outputBytes = [IO.File]::ReadAllBytes($output)
if ($outputBytes.Length -eq 0) {
  throw 'Generated qplugx is empty.'
}

$decoded = [Text.Encoding]::UTF8.GetString($outputBytes)
if ($decoded.Contains('PluginInfo') -or $decoded.Contains('2a695b3a-91ca-4266-b557-5aeed83df03a')) {
  throw 'Generated qplugx still exposes plaintext plugin source markers.'
}

[pscustomobject]@{
  GeneratedFile = $output
  Bytes = $outputBytes.Length
  SHA256 = (Get-FileHash -LiteralPath $output -Algorithm SHA256).Hash
  EncryptionToolSHA256 = $toolHash
}
