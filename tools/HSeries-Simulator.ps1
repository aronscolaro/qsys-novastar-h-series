param(
    [int]$ListenPort = 18000,
    [string]$ProjectId = 'test-project',
    [ValidateSet(0, 1)]
    [int]$FtbActiveType = 1
)

$ErrorActionPreference = 'Stop'

function New-LayerList {
    return ,([System.Collections.ArrayList]::new())
}

$screens = @{
    0 = @{
        Name = 'Main 16x9'; Width = 3840; Height = 2160; OriginX = 1005; OriginY = 1005
        Blackout = 0; Frozen = 0; BackgroundEnable = 1; BackgroundId = 3
        Layers = New-LayerList; Presets = [System.Collections.ArrayList]@()
    }
    2 = @{
        Name = 'Wide'; Width = 3840; Height = 1080; OriginX = 5000; OriginY = 900
        Blackout = 0; Frozen = 0; BackgroundEnable = 0; BackgroundId = 3
        Layers = New-LayerList; Presets = [System.Collections.ArrayList]@()
    }
    7 = @{
        Name = 'Portrait'; Width = 1080; Height = 1920; OriginX = 9200; OriginY = 500
        Blackout = 0; Frozen = 0; BackgroundEnable = 0; BackgroundId = 4
        Layers = New-LayerList; Presets = [System.Collections.ArrayList]@()
    }
}

$inputs = @(
    [ordered]@{
        inputId = 8; interfaceId = 0; interfaceType = 27; slotId = 2; sourceType = 1; online = 1
        name = 'HDMI 3-1'; general = [ordered]@{ name = 'HDMI 3-1'; connectCapacity = 0 }; crops = @()
    },
    [ordered]@{
        inputId = 9; interfaceId = 1; interfaceType = 27; slotId = 2; sourceType = 1; online = 1
        name = 'HDMI 3-2'; general = [ordered]@{ name = 'HDMI 3-2'; connectCapacity = 1 }
        crops = @([ordered]@{ inputId = 9; cropId = 0; name = 'HDMI 3-2 crop 0' })
    },
    [ordered]@{
        inputId = 12; interfaceId = 0; interfaceType = 8; slotId = 3; sourceType = 1; online = 2
        name = 'DP 4-1'; general = [ordered]@{ name = 'DP 4-1'; connectCapacity = 2 }; crops = @()
    },
    [ordered]@{
        inputId = 13; interfaceId = 1; interfaceType = 8; slotId = 3; sourceType = 1; online = 1
        name = 'DP 4-2 Vertical'; general = [ordered]@{ name = 'DP 4-2 Vertical'; connectCapacity = 3 }; crops = @()
    }
)

$inputDetails = @{
    8 = [ordered]@{ inputId = 8; iSignal = 1; resolution = [ordered]@{ width = 1920; height = 1080; refresh = 60; isInterlace = 0 } }
    9 = [ordered]@{ inputId = 9; iSignal = 1; resolution = [ordered]@{ width = 3840; height = 2160; refresh = 60; isInterlace = 0 } }
    12 = [ordered]@{ inputId = 12; iSignal = 0; resolution = [ordered]@{ width = 0; height = 0; refresh = 0; isInterlace = 0 } }
    13 = [ordered]@{ inputId = 13; iSignal = 1; resolution = [ordered]@{ width = 1080; height = 1920; refresh = 60; isInterlace = 0 } }
}

$backgrounds = @(
    [ordered]@{
        bkgId = 3; name = 'Corporate'; general = [ordered]@{ name = 'Corporate' }
        data = [ordered]@{ image = [ordered]@{ width = 3840; height = 2160; imgUrl = '/data/BKGImage/corporate.jpg' } }
    },
    [ordered]@{
        bkgId = 4; name = 'Fallback'; general = [ordered]@{ name = 'Fallback' }
        data = [ordered]@{ image = [ordered]@{ width = 1920; height = 1080; imgUrl = '/data/BKGImage/fallback.jpg' } }
    }
)

function Get-OpenApiSignature {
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

function New-SuccessBody {
    param($Body)
    return [ordered]@{ body = $Body; msg = ''; sign = ''; status = 0 }
}

function New-SuccessData {
    param($Data = @{})
    return [ordered]@{ data = $Data; msg = ''; status = 0 }
}

function New-ApiError {
    param([int]$Status, [string]$Message)
    return [ordered]@{ body = ''; msg = $Message; status = $Status }
}

function Get-Screen {
    param($Body)
    $screenId = [int]$Body.screenId
    if (-not $screens.ContainsKey($screenId)) { return $null }
    return $screens[$screenId]
}

function Get-Layer {
    param($Screen, [int]$LayerId)
    return $Screen.Layers | Where-Object { [int]$_.layerId -eq $LayerId } | Select-Object -First 1
}

function Get-NextId {
    param($Items, [string]$Property)
    if ($Items.Count -eq 0) { return 0 }
    return 1 + (($Items | ForEach-Object { [int]$_.$Property } | Measure-Object -Maximum).Maximum)
}

function Test-RequiredFields {
    param($Object, [string[]]$Fields)
    if ($null -eq $Object) { return 'Object is missing' }
    $names = @($Object.PSObject.Properties.Name)
    foreach ($field in $Fields) {
        if ($field -notin $names -or $null -eq $Object.$field) { return "Missing required field: $field" }
    }
    return $null
}

function Test-AllowedFields {
    param($Object, [string[]]$Fields)
    if ($null -eq $Object) { return 'Object is missing' }
    foreach ($name in @($Object.PSObject.Properties.Name)) {
        if ($name -notin $Fields) { return "Undocumented field: $name" }
    }
    return $null
}

function Get-PhysicalInput {
    param([int]$InputId)
    return $inputs | Where-Object { [int]$_.inputId -eq $InputId -and [int]$_.sourceType -eq 1 } |
        Select-Object -First 1
}

function Get-ScreenDetail {
    param([int]$ScreenId, $Screen)
    return [ordered]@{
        deviceId = 0
        screenId = $ScreenId
        general = [ordered]@{ name = $Screen.Name }
        Ftb = [ordered]@{ enable = $Screen.Blackout }
        Freeze = [ordered]@{ enable = $Screen.Frozen }
        Bkg = [ordered]@{ enable = $Screen.BackgroundEnable; bkgId = $Screen.BackgroundId }
        outputMode = [ordered]@{
            offset = [ordered]@{ x = $Screen.OriginX; y = $Screen.OriginY }
            size = [ordered]@{
                x = $Screen.OriginX; y = $Screen.OriginY
                width = $Screen.Width; height = $Screen.Height
            }
        }
        screenLayers = [ordered]@{
            deviceId = 0; screenId = $ScreenId; screenLayers = @($Screen.Layers)
        }
    }
}

function Invoke-OpenApiEndpoint {
    param([string]$Path, $Body)

    switch ($Path) {
        '/open/api/device/readDetail' {
            return New-SuccessBody ([ordered]@{
                deviceId = 0; name = 'H-Series Simulator'; modelId = 9009; protoVersion = 'OpenAPI-SIM-1.0'
            })
        }
        '/open/api/screen/readList' {
            $list = @(
                foreach ($id in ($screens.Keys | Sort-Object)) {
                    [ordered]@{ screenId = [int]$id; name = $screens[$id].Name; createTime = '0' }
                }
            )
            return New-SuccessBody ([ordered]@{ deviceId = 0; screens = $list })
        }
        '/open/api/input/readList' {
            return New-SuccessBody ([ordered]@{ deviceId = 0; inputs = $inputs })
        }
        '/open/api/input/readDetail' {
            $inputId = [int]$Body.inputId
            if (-not $inputDetails.ContainsKey($inputId)) { return New-ApiError 2014 'Input not found' }
            $detail = [ordered]@{ deviceId = 0 }
            foreach ($property in $inputDetails[$inputId].GetEnumerator()) { $detail[$property.Key] = $property.Value }
            return New-SuccessBody $detail
        }
        '/open/api/bkg/readAllList' {
            return New-SuccessData $backgrounds
        }
        '/open/api/screen/readDetail' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            return New-SuccessBody (Get-ScreenDetail -ScreenId ([int]$Body.screenId) -Screen $screen)
        }
        '/open/api/layer/detailList' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            return New-SuccessBody ([ordered]@{
                deviceId = 0; screenId = [int]$Body.screenId; screenLayers = @($screen.Layers)
            })
        }
        '/open/api/preset/readList' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            return New-SuccessBody ([ordered]@{
                deviceId = 0; screenId = [int]$Body.screenId; presets = @($screen.Presets)
            })
        }
        '/open/api/layer/create' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            $errorMessage = Test-RequiredFields $Body @('deviceId', 'screenId', 'audioStatus', 'general', 'source', 'window')
            if (-not $errorMessage) {
                $errorMessage = Test-AllowedFields $Body @('deviceId', 'screenId', 'audioStatus', 'general', 'source', 'window')
            }
            if (-not $errorMessage) {
                $errorMessage = Test-RequiredFields $Body.audioStatus @('isAvailable', 'isOpen')
            }
            if (-not $errorMessage) {
                $errorMessage = Test-AllowedFields $Body.audioStatus @('isAvailable', 'isOpen')
            }
            if (-not $errorMessage) {
                $errorMessage = Test-RequiredFields $Body.general @(
                    'name', 'sizeType', 'type', 'isBackground', 'isFreeze', 'flipType', 'lock'
                )
            }
            if (-not $errorMessage) {
                $errorMessage = Test-AllowedFields $Body.general @(
                    'name', 'sizeType', 'type', 'isBackground', 'isFreeze', 'flipType', 'lock'
                )
            }
            if (-not $errorMessage) {
                $errorMessage = Test-RequiredFields $Body.source @(
                    'sourceType', 'inputId', 'interfaceType', 'slotId', 'cropId', 'connectCapacity', 'name'
                )
            }
            if (-not $errorMessage) {
                $errorMessage = Test-AllowedFields $Body.source @(
                    'sourceType', 'inputId', 'interfaceType', 'slotId', 'cropId', 'connectCapacity', 'name'
                )
            }
            if (-not $errorMessage) {
                $errorMessage = Test-RequiredFields $Body.window @('x', 'y', 'width', 'height')
            }
            if (-not $errorMessage) {
                $errorMessage = Test-AllowedFields $Body.window @('x', 'y', 'width', 'height')
            }
            $physicalInput = if (-not $errorMessage) { Get-PhysicalInput ([int]$Body.source.inputId) } else { $null }
            if (-not $errorMessage -and -not $physicalInput) { $errorMessage = 'Physical input not found' }
            if (-not $errorMessage -and [int]$Body.source.sourceType -ne 1) { $errorMessage = 'sourceType must be 1' }
            if (-not $errorMessage -and [int]$Body.source.cropId -ne 255) { $errorMessage = 'cropId must be 255' }
            if (-not $errorMessage -and [int]$Body.general.lock -ne 0) { $errorMessage = 'general.lock must be 0' }
            if (-not $errorMessage -and (
                [int]$Body.source.slotId -ne [int]$physicalInput.slotId -or
                [int]$Body.source.interfaceType -ne [int]$physicalInput.interfaceType -or
                [int]$Body.source.connectCapacity -ne [int]$physicalInput.general.connectCapacity
            )) { $errorMessage = 'Physical input routing metadata does not match input/readList' }
            if (-not $errorMessage -and (
                [int]$Body.window.x -ne [int]$screen.OriginX -or
                [int]$Body.window.y -ne [int]$screen.OriginY -or
                [int]$Body.window.width -ne [int]$screen.Width -or
                [int]$Body.window.height -ne [int]$screen.Height
            )) { $errorMessage = 'Initial layer window must fill the selected screen' }
            if ($errorMessage) { return New-ApiError 3001 $errorMessage }

            $layerId = Get-NextId -Items $screen.Layers -Property 'layerId'
            [void]$screen.Layers.Add([ordered]@{
                deviceId = 0; screenId = [int]$Body.screenId; layerId = $layerId
                general = [ordered]@{
                    layerId = $layerId; name = [string]$Body.general.name
                    zorder = $screen.Layers.Count; isFreeze = $false
                    flipType = [int]$Body.general.flipType; sizeType = [int]$Body.general.sizeType
                    type = [int]$Body.general.type; isBackground = [bool]$Body.general.isBackground
                    lock = [int]$Body.general.lock
                }
                source = $Body.source
                window = $Body.window
            })
            # H5 firmware returns the created layer ID in body.id.
            return New-SuccessBody ([ordered]@{ id = $layerId })
        }
        '/open/api/layer/delete' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            $layer = Get-Layer -Screen $screen -LayerId ([int]$Body.layerId)
            if (-not $layer) { return New-ApiError 3004 'Layer not found' }
            [void]$screen.Layers.Remove($layer)
            return New-SuccessData
        }
        '/open/api/layer/writeWindow' {
            $screen = Get-Screen $Body
            $layer = if ($screen) { Get-Layer -Screen $screen -LayerId ([int]$Body.layerId) }
            if (-not $layer) { return New-ApiError 3004 'Layer not found' }
            $errorMessage = Test-RequiredFields $Body @('deviceId', 'screenId', 'layerId', 'x', 'y', 'width', 'height')
            if (-not $errorMessage) {
                $errorMessage = Test-AllowedFields $Body @('deviceId', 'screenId', 'layerId', 'x', 'y', 'width', 'height')
            }
            if ($errorMessage) { return New-ApiError 3001 $errorMessage }
            $layer.window = [ordered]@{
                x = [int]$Body.x; y = [int]$Body.y
                width = [int]$Body.width; height = [int]$Body.height; lockRatio = 0
            }
            return New-SuccessData
        }
        '/open/api/layer/writeSource' {
            $screen = Get-Screen $Body
            $layer = if ($screen) { Get-Layer -Screen $screen -LayerId ([int]$Body.layerId) }
            if (-not $layer) { return New-ApiError 3004 'Layer not found' }
            $sourceFields = @('deviceId', 'screenId', 'layerId', 'sourceType', 'inputId', 'cropId', 'interfaceType', 'slotId')
            $errorMessage = Test-RequiredFields $Body $sourceFields
            if (-not $errorMessage) { $errorMessage = Test-AllowedFields $Body $sourceFields }
            $physicalInput = if (-not $errorMessage) { Get-PhysicalInput ([int]$Body.inputId) } else { $null }
            if (-not $errorMessage -and -not $physicalInput) { $errorMessage = 'Physical input not found' }
            if (-not $errorMessage -and [int]$Body.sourceType -ne 1) { $errorMessage = 'sourceType must be 1' }
            if (-not $errorMessage -and [int]$Body.cropId -ne 255) { $errorMessage = 'cropId must be 255' }
            if (-not $errorMessage -and (
                [int]$Body.slotId -ne [int]$physicalInput.slotId -or
                [int]$Body.interfaceType -ne [int]$physicalInput.interfaceType
            )) { $errorMessage = 'Physical input routing metadata does not match input/readList' }
            if ($errorMessage) { return New-ApiError 3001 $errorMessage }
            $layer.source = [ordered]@{
                sourceType = [int]$Body.sourceType; inputId = [int]$Body.inputId
                cropId = [int]$Body.cropId; interfaceType = [int]$Body.interfaceType
                slotId = [int]$Body.slotId; name = [string]$physicalInput.name
            }
            return New-SuccessData
        }
        '/open/api/layer/writeGeneral' {
            $screen = Get-Screen $Body
            $layer = if ($screen) { Get-Layer -Screen $screen -LayerId ([int]$Body.layerId) }
            if (-not $layer) { return New-ApiError 3004 'Layer not found' }
            $generalFields = @(
                'deviceId', 'screenId', 'layerId', 'name', 'sizeType', 'type',
                'zorder', 'isBackground', 'isFreeze', 'flipType'
            )
            $errorMessage = Test-RequiredFields $Body $generalFields
            if (-not $errorMessage) { $errorMessage = Test-AllowedFields $Body $generalFields }
            if ($errorMessage) { return New-ApiError 3001 $errorMessage }
            foreach ($key in @('name', 'sizeType', 'type', 'zorder', 'isBackground', 'isFreeze', 'flipType')) {
                if ($null -ne $Body.$key) { $layer.general.$key = $Body.$key }
            }
            return New-SuccessData
        }
        '/open/api/layer/writeZIndex' {
            $screen = Get-Screen $Body
            $layer = if ($screen) { Get-Layer -Screen $screen -LayerId ([int]$Body.layerId) }
            if (-not $layer) { return New-ApiError 3004 'Layer not found' }
            $action = [int]$Body.layersZOrderAct
            if ($action -eq 1) { $layer.general.zorder = [int]$layer.general.zorder + 1 }
            if ($action -eq 2) { $layer.general.zorder = [Math]::Max(0, [int]$layer.general.zorder - 1) }
            if ($action -eq 3) { $layer.general.zorder = 999 }
            if ($action -eq 4) { $layer.general.zorder = 0 }
            return New-SuccessData
        }
        '/open/api/layer/freeze' {
            $screen = Get-Screen $Body
            $layer = if ($screen) { Get-Layer -Screen $screen -LayerId ([int]$Body.layerId) }
            if (-not $layer) { return New-ApiError 3004 'Layer not found' }
            $layer.general.isFreeze = ([int]$Body.enable -eq 1)
            return New-SuccessData
        }
        '/open/api/preset/createPreset' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            $presetId = Get-NextId -Items $screen.Presets -Property 'presetId'
            [void]$screen.Presets.Add([ordered]@{ presetId = $presetId; name = [string]$Body.name })
            return New-SuccessBody ([ordered]@{ deviceId = 0; screenId = [int]$Body.screenId; presetId = $presetId; name = [string]$Body.name })
        }
        '/open/api/preset/overWrite' {
            $screen = Get-Screen $Body
            $preset = if ($screen) { $screen.Presets | Where-Object { [int]$_.presetId -eq [int]$Body.presetId } | Select-Object -First 1 }
            if (-not $preset) { return New-ApiError 4004 'Preset not found' }
            $preset.name = [string]$Body.name
            return New-SuccessData
        }
        '/open/api/preset/play' {
            $screen = Get-Screen $Body
            $preset = if ($screen) { $screen.Presets | Where-Object { [int]$_.presetId -eq [int]$Body.presetId } | Select-Object -First 1 }
            if (-not $preset) { return New-ApiError 4004 'Preset not found' }
            return New-SuccessData
        }
        '/open/api/preset/deletePreset' {
            $screen = Get-Screen $Body
            $preset = if ($screen) { $screen.Presets | Where-Object { [int]$_.presetId -eq [int]$Body.presetId } | Select-Object -First 1 }
            if (-not $preset) { return New-ApiError 4004 'Preset not found' }
            [void]$screen.Presets.Remove($preset)
            return New-SuccessData
        }
        '/open/api/screen/writeBKG' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            $screen.BackgroundEnable = [int]$Body.enable
            if ([int]$Body.enable -eq 1) { $screen.BackgroundId = [int]$Body.bkgId }
            return New-SuccessData
        }
        '/open/api/screen/ftb' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            $screen.Blackout = if ([int]$Body.type -eq $FtbActiveType) { 1 } else { 0 }
            return New-SuccessData
        }
        '/open/api/screen/writeFreeze' {
            $screen = Get-Screen $Body
            if (-not $screen) { return New-ApiError 2004 'Screen not found' }
            $screen.Frozen = [int]$Body.enable
            return New-SuccessData
        }
        default {
            return New-ApiError 4040 "Unknown endpoint: $Path"
        }
    }
}

function Read-HttpRequest {
    param([System.Net.Sockets.TcpClient]$Client)
    $stream = $Client.GetStream()
    $reader = [System.IO.StreamReader]::new($stream, [System.Text.Encoding]::UTF8, $false, 4096, $true)
    $requestLine = $reader.ReadLine()
    if (-not $requestLine) { return $null }
    $parts = $requestLine.Split(' ')
    $headers = @{}
    while (($line = $reader.ReadLine()) -ne '') {
        $separator = $line.IndexOf(':')
        if ($separator -gt 0) {
            $headers[$line.Substring(0, $separator).Trim().ToLowerInvariant()] = $line.Substring($separator + 1).Trim()
        }
    }
    $length = if ($headers.ContainsKey('content-length')) { [int]$headers['content-length'] } else { 0 }
    $buffer = [char[]]::new($length)
    $read = 0
    while ($read -lt $length) {
        $count = $reader.Read($buffer, $read, $length - $read)
        if ($count -le 0) { break }
        $read += $count
    }
    return [ordered]@{ Method = $parts[0]; Path = $parts[1]; Body = -join $buffer[0..([Math]::Max(0, $read - 1))]; Stream = $stream; Reader = $reader }
}

function Write-HttpResponse {
    param($Request, $Response)
    $json = ConvertTo-Json -InputObject $Response -Compress -Depth 30
    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($json)
    $header = "HTTP/1.1 200 OK`r`nContent-Type: application/json; charset=utf-8`r`nContent-Length: $($bodyBytes.Length)`r`nConnection: close`r`n`r`n"
    $headerBytes = [System.Text.Encoding]::ASCII.GetBytes($header)
    $Request.Stream.Write($headerBytes, 0, $headerBytes.Length)
    $Request.Stream.Write($bodyBytes, 0, $bodyBytes.Length)
    $Request.Stream.Flush()
}

$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, $ListenPort)
$listener.Start()
Write-Host "NovaStar H-Series OpenAPI simulator listening on http://127.0.0.1:$ListenPort"

try {
    while ($true) {
        $client = $listener.AcceptTcpClient()
        try {
            $request = Read-HttpRequest -Client $client
            if (-not $request) { continue }
            try {
                $envelope = ConvertFrom-Json -InputObject $request.Body
                $expectedSign = Get-OpenApiSignature -Timestamp ([string]$envelope.timeStamp) -ProjectIdentifier ([string]$envelope.pId)
                if ([string]$envelope.pId -ne $ProjectId) {
                    $response = New-ApiError 1001 'Invalid project ID'
                }
                elseif ([string]$envelope.sign -ne $expectedSign) {
                    $response = New-ApiError 1002 'Invalid signature'
                }
                elseif ($envelope.body -is [string]) {
                    $response = New-ApiError 1003 'Encrypted requests are not supported by this project'
                }
                else {
                    $response = Invoke-OpenApiEndpoint -Path $request.Path -Body $envelope.body
                }
            }
            catch {
                $response = New-ApiError 9000 $_.Exception.Message
            }
            Write-HttpResponse -Request $request -Response $response
        }
        finally {
            if ($request -and $request.Reader) { $request.Reader.Dispose() }
            $client.Dispose()
        }
    }
}
finally {
    $listener.Stop()
}
