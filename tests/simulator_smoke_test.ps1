param([int]$Port = 18000)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$simulator = Join-Path $root 'tools\HSeries-Simulator.ps1'
$projectId = 'test-project'
$process = Start-Process powershell -ArgumentList @(
    '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $simulator,
    '-ListenPort', $Port, '-ProjectId', $projectId
) -WindowStyle Hidden -PassThru

function Get-Signature {
    param([string]$Timestamp, [string]$ProjectIdentifier)
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($Timestamp + $ProjectIdentifier)
    $md5 = [System.Security.Cryptography.MD5]::Create()
    try {
        $hex = -join ($md5.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') })
    }
    finally {
        $md5.Dispose()
    }
    return [Convert]::ToBase64String([System.Text.Encoding]::UTF8.GetBytes($hex))
}

function Invoke-OpenApi {
    param([string]$Endpoint, $Body = @{}, [string]$ProjectIdentifier = $projectId)
    $timestamp = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds().ToString()
    $envelope = [ordered]@{
        body = $Body
        sign = Get-Signature -Timestamp $timestamp -ProjectIdentifier $ProjectIdentifier
        pId = $ProjectIdentifier
        timeStamp = $timestamp
    }
    return Invoke-RestMethod -Method Post -Uri "http://127.0.0.1:$Port/open/api$Endpoint" `
        -ContentType 'application/json' -Body (ConvertTo-Json $envelope -Compress -Depth 20)
}

try {
    Start-Sleep -Milliseconds 800

    $device = Invoke-OpenApi '/device/readDetail'
    if ($device.status -ne 0 -or $device.body.modelId -ne 9009) { throw 'device/readDetail failed' }

    $screenList = Invoke-OpenApi '/screen/readList' @{ deviceId = 0 }
    $screenIds = @($screenList.body.screens | ForEach-Object { [int]$_.screenId })
    if ($screenIds.Count -ne 3 -or $screenIds[0] -ne 0 -or $screenIds[1] -ne 2 -or $screenIds[2] -ne 7) {
        throw 'screen/readList did not preserve non-sequential IDs'
    }

    $inputs = Invoke-OpenApi '/input/readList' @{ deviceId = 0 }
    if ($inputs.body.inputs.Count -ne 4 -or $inputs.body.inputs[0].slotId -ne 2) { throw 'input/readList failed' }

    $inputDetail = Invoke-OpenApi '/input/readDetail' @{ deviceId = 0; inputId = 8 }
    $verticalDetail = Invoke-OpenApi '/input/readDetail' @{ deviceId = 0; inputId = 13 }
    $fallbackDetail = Invoke-OpenApi '/input/readDetail' @{ deviceId = 0; inputId = 12 }
    if ($inputDetail.body.resolution.width -ne 1920 -or $inputDetail.body.resolution.height -ne 1080) {
        throw 'input/readDetail 1920x1080 failed'
    }
    if ($verticalDetail.body.resolution.width -ne 1080 -or $verticalDetail.body.resolution.height -ne 1920) {
        throw 'input/readDetail vertical failed'
    }
    if ($fallbackDetail.body.resolution.width -ne 0 -or $fallbackDetail.body.resolution.height -ne 0) {
        throw 'input/readDetail 0x0 fallback fixture failed'
    }

    $backgrounds = Invoke-OpenApi '/bkg/readAllList' @{ deviceId = 0 }
    if ($backgrounds.data.Count -ne 2 -or $backgrounds.data[0].bkgId -ne 3) { throw 'bkg/readAllList failed' }

    $rejectedCreate = Invoke-OpenApi '/layer/create' ([ordered]@{
        deviceId = 0; screenId = 0
        general = [ordered]@{ name = 'Bad'; sizeType = 0; type = 1; isBackground = $false; isFreeze = $false; flipType = 0; lock = 0 }
        source = [ordered]@{
            inputId = 8; slotId = 2; interfaceType = 27; sourceType = 1
            cropId = 255; connectCapacity = 0; name = 'HDMI 3-1'
        }
        window = [ordered]@{ x = 1005; y = 1005; width = 3840; height = 2160 }
    })
    if ($rejectedCreate.status -eq 0 -or $rejectedCreate.msg -notmatch 'audioStatus') {
        throw 'Strict create validation accepted a missing audioStatus'
    }

    $add = Invoke-OpenApi '/layer/create' ([ordered]@{
        deviceId = 0; screenId = 0
        audioStatus = [ordered]@{ isAvailable = 0; isOpen = 0 }
        general = [ordered]@{
            name = 'Main'; sizeType = 0; type = 1; isBackground = $false
            isFreeze = $false; flipType = 0; lock = 0
        }
        source = [ordered]@{
            inputId = 8; slotId = 2; interfaceType = 27; sourceType = 1
            cropId = 255; connectCapacity = 0; name = 'HDMI 3-1'
        }
        window = [ordered]@{ x = 1005; y = 1005; width = 3840; height = 2160 }
    })
    if ($add.status -ne 0 -or $add.body.id -ne 0) { throw 'layer/create failed' }

    $layers = Invoke-OpenApi '/layer/detailList' @{ deviceId = 0; screenId = 0 }
    if ($layers.body.screenLayers.Count -ne 1 -or $layers.body.screenLayers[0].window.x -ne 1005) {
        throw 'layer/detailList failed'
    }

    [void](Invoke-OpenApi '/layer/writeWindow' @{
        deviceId = 0; screenId = 0; layerId = 0; x = 1200; y = 1300; width = 1280; height = 720
    })
    $detail = Invoke-OpenApi '/screen/readDetail' @{ deviceId = 0; screenId = 0 }
    if ($detail.body.outputMode.size.x -ne 1005 -or $detail.body.screenLayers.screenLayers[0].window.width -ne 1280) {
        throw 'screen/readDetail geometry failed'
    }

    $badSource = Invoke-OpenApi '/layer/writeSource' @{
        deviceId = 0; screenId = 0; layerId = 0; sourceType = 1; inputId = 9
        cropId = 255; interfaceType = 27; slotId = 2; connectCapacity = 1
    }
    if ($badSource.status -eq 0 -or $badSource.msg -notmatch 'Undocumented field') {
        throw 'writeSource accepted create-only metadata'
    }
    $source = Invoke-OpenApi '/layer/writeSource' @{
        deviceId = 0; screenId = 0; layerId = 0; sourceType = 1; inputId = 9
        cropId = 255; interfaceType = 27; slotId = 2
    }
    if ($source.status -ne 0) { throw 'layer/writeSource failed' }

    $general = Invoke-OpenApi '/layer/writeGeneral' @{
        deviceId = 0; screenId = 0; layerId = 0; name = 'Renamed'; sizeType = 0; type = 1
        zorder = 0; isBackground = $false; isFreeze = $false; flipType = 3
    }
    if ($general.status -ne 0) { throw 'layer/writeGeneral failed' }
    [void](Invoke-OpenApi '/layer/writeZIndex' @{
        deviceId = 0; screenId = 0; layerId = 0; layersZOrderAct = 3
    })
    [void](Invoke-OpenApi '/layer/freeze' @{ deviceId = 0; screenId = 0; layerId = 0; enable = 1 })
    $layers = Invoke-OpenApi '/layer/detailList' @{ deviceId = 0; screenId = 0 }
    if ($layers.body.screenLayers[0].general.name -ne 'Renamed' -or
        $layers.body.screenLayers[0].general.flipType -ne 3 -or
        -not $layers.body.screenLayers[0].general.isFreeze -or
        $layers.body.screenLayers[0].source.inputId -ne 9) {
        throw 'Layer mutation endpoints failed'
    }

    $createdPreset = Invoke-OpenApi '/preset/createPreset' @{
        deviceId = 0; screenId = 0; name = 'Show'; overWrite = 0
    }
    if ($createdPreset.status -ne 0 -or $createdPreset.body.presetId -ne 0) { throw 'preset/createPreset failed' }
    $presets = Invoke-OpenApi '/preset/readList' @{ deviceId = 0; screenId = 0 }
    if ($presets.body.presets[0].name -ne 'Show') { throw 'preset/readList failed' }
    [void](Invoke-OpenApi '/preset/overWrite' @{
        deviceId = 0; screenId = 0; presetId = 0; name = 'Show Updated'; overWrite = 1
    })
    [void](Invoke-OpenApi '/preset/play' @{ deviceId = 0; screenId = 0; presetId = 0 })

    [void](Invoke-OpenApi '/screen/writeBKG' @{ deviceId = 0; screenId = 0; enable = 1; bkgId = 4 })
    [void](Invoke-OpenApi '/screen/ftb' @{ deviceId = 0; screenId = 0; type = 1; time = 0 })
    [void](Invoke-OpenApi '/screen/writeFreeze' @{ deviceId = 0; screenId = 0; enable = 1 })
    $detail = Invoke-OpenApi '/screen/readDetail' @{ deviceId = 0; screenId = 0 }
    if ($detail.body.Ftb.enable -ne 1 -or $detail.body.Freeze.enable -ne 1 -or
        $detail.body.Bkg.enable -ne 1 -or $detail.body.Bkg.bkgId -ne 4) {
        throw 'Screen state endpoints failed'
    }

    [void](Invoke-OpenApi '/preset/deletePreset' @{ deviceId = 0; screenId = 0; presetId = 0 })
    [void](Invoke-OpenApi '/layer/delete' @{ deviceId = 0; screenId = 0; layerId = 0 })
    $layers = Invoke-OpenApi '/layer/detailList' @{ deviceId = 0; screenId = 0 }
    $presets = Invoke-OpenApi '/preset/readList' @{ deviceId = 0; screenId = 0 }
    if ($layers.body.screenLayers.Count -ne 0 -or $presets.body.presets.Count -ne 0) {
        throw 'Delete endpoints failed'
    }

    $badAuth = Invoke-OpenApi '/screen/readList' @{ deviceId = 0 } 'wrong-project'
    if ($badAuth.status -eq 0) { throw 'invalid project ID was accepted' }

    Write-Host 'OpenAPI simulator smoke test: OK'
}
finally {
    if ($process -and -not $process.HasExited) { Stop-Process -Id $process.Id -Force }
}
