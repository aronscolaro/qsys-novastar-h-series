Reflect = nil
Controls = nil
dofile("Novastar_HSeries_OpenAPI.qplug")

Properties = {}
for _, property in ipairs(GetProperties()) do Properties[property.Name] = { Value = property.Value } end
Properties["Screen Workspaces"].Value = 3

Controls = {}
local function newControl(definition)
  return {
    String = type(definition.DefaultValue) == "string" and definition.DefaultValue or "",
    Value = type(definition.DefaultValue) == "number" and definition.DefaultValue or 0,
    Boolean = type(definition.DefaultValue) == "boolean" and definition.DefaultValue or false,
    Choices = {}, Color = "#00000000", Legend = "", IsDisabled = false
  }
end
for _, definition in ipairs(GetControls(Properties)) do Controls[definition.Name] = newControl(definition) end

local decoded, encoded = {}, {}
package.preload["rapidjson"] = function()
  return {
    encode = function(value)
      if type(value) == "table" and value.IconData then return "svg:" .. tostring(value.IconData) end
      table.insert(encoded, value)
      return "json:" .. tostring(#encoded)
    end,
    decode = function(value)
      if decoded[value] == nil then return nil, "invalid fixture " .. tostring(value) end
      return decoded[value]
    end
  }
end

package.preload["EzSVG"] = function()
  local svg = {}
  local function node(kind, values, style) return { kind = kind, values = values, style = style or {} } end
  function svg.Rect(x, y, width, height, rx, ry, style)
    return node("rect", { x = x, y = y, width = width, height = height }, style)
  end
  function svg.Text(value, x, y, style) return node("text", { value = value, x = x, y = y }, style) end
  function svg.Document(width, height, background)
    local doc = { width = width, height = height, background = background, children = {} }
    function doc:add(child) table.insert(self.children, child) end
    function doc:toString()
      local result = { "<svg>" }
      for _, child in ipairs(self.children) do
        if child.kind == "text" then table.insert(result, tostring(child.values.value)) end
      end
      table.insert(result, "</svg>")
      return table.concat(result)
    end
    svg.lastDocument = doc
    return doc
  end
  return svg
end

Crypto = {
  MD5Compute = function(value) Crypto.lastMd5Input = value; return "md5(" .. value .. ")" end,
  Base64Encode = function(value)
    if tostring(value):find("<svg>", 1, true) then return "encoded-svg" end
    return "b64(" .. value .. ")"
  end
}

local delayed = {}
Timer = {
  New = function()
    return {
      Start = function(self, seconds) self.running, self.seconds = true, seconds end,
      Stop = function(self) self.running = false end
    }
  end,
  Now = function() return 123.456 end,
  CallAfter = function(callback, seconds)
    if tonumber(seconds) == 0.25 then table.insert(delayed, callback) else callback() end
  end
}
local function flushDelayed()
  local pending = delayed
  delayed = {}
  for _, callback in ipairs(pending) do callback() end
end

HttpClient = { requests = {} }
function HttpClient.Post(request) table.insert(HttpClient.requests, request); HttpClient.last = request end

dofile("Novastar_HSeries_OpenAPI.qplug")

local function resetTransport()
  NovaState.active = true
  NovaState.processingResponse = false
  NovaState.queue, NovaState.queuedKeys = {}, {}
  NovaState.inFlight = nil
  HttpClient.last = nil
end

local function capture(action)
  resetTransport()
  action()
  assert(NovaState.inFlight, "Action did not dispatch an OpenAPI request")
  return NovaState.inFlight.endpoint, NovaState.inFlight.body, NovaState.inFlight
end

assert(PluginInfo.Version == "2.0.3", "Wrong runtime version")
for w = 1, 3 do
  UpdateSelectedLayerControls(w)
  for _, axis in ipairs({ "LayerX", "LayerY", "LayerWidth", "LayerHeight" }) do
    local control = WControl(axis, w)
    local initial = control.Value
    assert(control.IsDisabled and WControl(axis .. "Plus", w).IsDisabled)
    AdjustGeometry(w, control, 10)
    assert(control.Value == initial and not EnsureWorkspaceState(w).geometryDraft)
    control.Value = 123
    control.EventHandler()
    assert(control.Value == initial and not EnsureWorkspaceState(w).geometryDraft)
  end
end
Controls.OpenApiProjectId.String = " test\226\128\168-project \r\n"
assert(NormalizeProjectId(Controls.OpenApiProjectId.String) == "test-project", "Project ID normalization failed")
local envelope = assert(BuildOpenApiEnvelope({ deviceId = 0 }, "123456"))
assert(envelope.sign == "b64(md5(123456test-project))", "OpenAPI signature changed")

ParseScreenList({ screens = {
  { screenId = 0, name = "Main" }, { screenId = 2, name = "Wide" }, { screenId = 7, name = "Portrait" }
} })
assert(EnsureWorkspaceState(1).screenId == 0 and EnsureWorkspaceState(2).screenId == 2
  and EnsureWorkspaceState(3).screenId == 7, "Screens were not auto-associated in returned order")
assert(Controls.Screen.String:find("ID:0", 1, true) and Controls.Screen2.String:find("ID:2", 1, true),
  "Workspace screen controls were not synchronized")
Controls.Screen2.String = "2"
SelectedScreenChanged(2)
assert(EnsureWorkspaceState(2).screenId == 2, "Numeric screen ID from a public pin was rejected")

ParseInputList({ inputs = {
  { inputId = 8, interfaceType = 27, slotId = 2, sourceType = 1, online = 1,
    general = { name = "HDMI 3-1", connectCapacity = 0 } },
  { inputId = 9, interfaceType = 27, slotId = 2, sourceType = 1, online = 1,
    general = { name = "HDMI 3-2", connectCapacity = 1 } },
  { inputId = 12, interfaceType = 8, slotId = 3, sourceType = 1, online = 1,
    general = { name = "DP 4-1", connectCapacity = 2 } },
  { inputId = 20, interfaceType = 99, slotId = 5, sourceType = 2, online = 1,
    general = { name = "IPC", connectCapacity = 0 } }
} })
assert(#NovaState.inputs == 3, "Only physical inputs should be exposed")
ParseInputDetails({ inputId = 8, resolution = { width = 1920, height = 1080, refresh = 60 } },
  { body = { inputId = 8 } })
ParseInputDetails({ inputId = 9, resolution = { width = 3840, height = 2160 } },
  { body = { inputId = 9 } })
ParseInputDetails({ inputId = 12, resolution = { width = 0, height = 0 } },
  { body = { inputId = 12 } })
assert(NovaState.inputDetails[8].width == 1920 and NovaState.inputDetails[12].fallback,
  "Input detail resolution cache failed")

NovaState.inputDetails[8] = nil
resetTransport()
local firstDetailCallback, secondDetailCallback = 0, 0
local requestsBeforeDetail = #HttpClient.requests
QueueInputDetail(8, function() firstDetailCallback = firstDetailCallback + 1 end)
local detailEntry = NovaState.inFlight
QueueInputDetail(8, function() secondDetailCallback = secondDetailCallback + 1 end)
assert(#HttpClient.requests == requestsBeforeDetail + 1, "Duplicate input detail request was not coalesced")
ParseInputDetails({ inputId = 8, resolution = { width = 1920, height = 1080 } }, detailEntry)
InvokeEntryCallback(detailEntry, {}, true, nil, {})
assert(firstDetailCallback == 1 and secondDetailCallback == 1,
  "Coalesced input detail callbacks were not fanned out")

local details = {
  [0] = { x = 1005, y = 1005, width = 1920, height = 1080 },
  [2] = { x = 5000, y = 900, width = 3840, height = 1080 },
  [7] = { x = 9200, y = 500, width = 1080, height = 1920 }
}
for screenId, size in pairs(details) do
  ParseScreenDetails({ screenId = screenId, general = { name = "Screen " .. screenId },
    outputMode = { offset = { x = size.x + 100, y = size.y + 100 }, size = size },
    Ftb = { enable = 0 }, Freeze = { enable = 0 }, Bkg = { enable = 0, bkgId = 3 } })
end
assert(FindScreen(2).originX == 5000 and FindScreen(7).height == 1920,
  "Per-screen dimensions/origins failed")
Properties["FTB Active Type"].Value = "0"
ParseScreenDetails({ screenId = 0, Ftb = { enable = 0 },
  outputMode = { size = details[0] } })
assert(FindScreen(0).blackout == true, "Inverted FTB read profile failed")
Properties["FTB Active Type"].Value = "1"
ParseScreenDetails({ screenId = 0, Ftb = { enable = 0 },
  outputMode = { size = details[0] } })
assert(FindScreen(0).blackout == false, "Default FTB read profile failed")

ParseLayerList({ screenId = 0, screenLayers = {
  { layerId = 1, general = { name = "Main Layer", zorder = 1, flipType = 0, sizeType = 0, type = 1 },
    source = { inputId = 9, name = "HDMI 3-2" }, window = { x = 1005, y = 1005, width = 1920, height = 1080 } }
} })
ParseLayerList({ screenId = 2, screenLayers = {
  { layerId = 4, general = { name = "Left", zorder = 1, flipType = 0, sizeType = 0, type = 1 },
    source = { inputId = 8, name = "HDMI 3-1" }, window = { x = 5000, y = 900, width = 1920, height = 1080 } },
  { layerId = 9, general = { name = "Top", zorder = 8, flipType = 1, sizeType = 0, type = 1 },
    source = { inputId = 9, name = "HDMI 3-2" }, window = { x = 5480, y = 900, width = 960, height = 540 } }
} })
ParseLayerList({ screenId = 7, screenLayers = {
  { layerId = 14, general = { name = "Portrait Layer", zorder = 1, flipType = 0, sizeType = 0, type = 1 },
    source = { inputId = 12, name = "DP 4-1" }, window = { x = 9200, y = 500, width = 1080, height = 608 } }
} })
ParsePresetList({ screenId = 2, presets = { { presetId = 11, name = "Show" }, { presetId = 12, name = "Break" } } })
RebuildLayerChoices(1, 1)
RebuildLayerChoices(2, 9)
RebuildLayerChoices(3, 14)
RebuildInputChoices(2, 8)
RebuildInputChoices(3, 12)
RebuildSceneChoices(2, 11)

local viewport = CanvasMetrics(FindScreen(2))
assert(math.abs(viewport.width - 520) < 0.001 and math.abs(viewport.height - 146.25) < 0.001,
  "Ultrawide preview aspect ratio failed")
local portrait = CanvasMetrics(FindScreen(7))
assert(math.abs(portrait.height - 293) < 0.001 and portrait.x > 177 and portrait.x < 178,
  "Portrait preview aspect ratio failed")
local rect = CanvasLayerRect(FindScreen(2), FindScreen(2).layers[1], viewport)
assert(math.abs(rect.width - 260) < 0.001 and rect.x == 0, "Global origin conversion failed")
RenderCanvas(2)
assert(Controls.CanvasPreview2.Legend == "svg:encoded-svg"
  and Controls.CanvasStatus2.String:find("3840x1080", 1, true)
  and Controls.CanvasStatus.String:find("1920x1080", 1, true),
  "Workspace previews are not independent")

local requestsBeforeColor = #HttpClient.requests
ApplyLayerPreviewColor(2, "abcdef")
ApplyCanvasBackgroundColor(2, "112233")
assert(Controls.LayerPreviewColor2.String == "#ABCDEF" and Controls.CanvasBackgroundColor2.String == "#112233",
  "Workspace appearance colors failed")
assert(Controls.CanvasBackgroundColor3.String == DEFAULT_CANVAS_BACKGROUND, "Screen color leaked between workspaces")
assert(#HttpClient.requests == requestsBeforeColor, "Preview colors touched OpenAPI")
RenderCanvas(2)
local customLayer, customScreen = false, false
for _, child in ipairs(EzSVG.lastDocument.children) do
  if child.kind == "rect" and child.style.fill == "#ABCDEF" then
    customLayer = true
    assert(child.style.fill_opacity == 0.82, "Layer opacity changed")
  elseif child.kind == "rect" and child.style.fill == "#112233" then customScreen = true end
end
assert(customLayer and customScreen and EzSVG.lastDocument.background == "#202224", "SVG colors/letterbox failed")

Controls.AspectLock2.Boolean = true
Controls.LayerWidth2.Value = 1600
resetTransport()
ScheduleLayerGeometry(2, "width")
assert(Controls.LayerHeight2.Value == 900 and NovaState.inFlight == nil, "Aspect lock width calculation/debounce failed")
Controls.LayerWidth2.Value = 1800
ScheduleLayerGeometry(2, "width")
assert(Controls.LayerHeight2.Value == 1013, "Latest aspect edit was not applied")
flushDelayed()
assert(NovaState.inFlight and NovaState.inFlight.endpoint == ENDPOINT.Geometry,
  "Geometry debounce did not dispatch")
assert(NovaState.inFlight.body.width == 1800 and NovaState.inFlight.body.height == 1013,
  "Geometry coalescing payload is wrong")

resetTransport()
LayerFullScreen(2)
assert(Controls.LayerX2.Value == 5000 and Controls.LayerY2.Value == 900
  and Controls.LayerWidth2.Value == 3840 and Controls.LayerHeight2.Value == 1080,
  "Full Screen did not ignore Aspect Lock")
flushDelayed()
assert(NovaState.inFlight.body.width == 3840 and NovaState.inFlight.body.height == 1080,
  "Full Screen geometry payload failed")

resetTransport()
LayerCenterNative(2)
assert(Controls.LayerX2.Value == 5960 and Controls.LayerY2.Value == 900
  and Controls.LayerWidth2.Value == 1920 and Controls.LayerHeight2.Value == 1080,
  "Center Native resized or positioned the 1920x1080 input incorrectly")
flushDelayed()
assert(NovaState.inFlight.body.x == 5960, "Center Native write failed")

resetTransport()
LayerCenterNative(3)
assert(Controls.LayerWidth3.Value == 1080 and Controls.LayerHeight3.Value == 608
  and Controls.LayerY3.Value == 1156, "0x0 Center Native fallback is wrong")
assert(Controls.InputAspectStatus3.String:find("fallback", 1, true), "0x0 fallback was not reported")
flushDelayed()

Controls.LayerName2.String = "New Layer"
local endpoint, body, entry = capture(function() AddLayer(2) end)
assert(endpoint == ENDPOINT.AddLayer and body.screenId == 2, "Wrong layer/create endpoint")
assert(body.window.x == 5000 and body.window.width == 3840 and body.window.height == 1080,
  "New layer is not full-screen in global coordinates")
assert(body.audioStatus.isAvailable == 0 and body.general.lock == 0 and body.general.zorder == nil,
  "Create layer general payload is invalid")
assert(body.source.inputId == 8 and body.source.slotId == 2 and body.source.connectCapacity == 0,
  "Create layer source metadata is incomplete")

endpoint, body = capture(function() SwitchLayerInput(2) end)
assert(endpoint == ENDPOINT.SwitchInput and body.inputId == 8 and body.connectCapacity == nil,
  "writeSource contract is wrong")
endpoint, body = capture(function() SetLayerZOrder(2, 3) end)
assert(endpoint == ENDPOINT.ZOrder and body.layersZOrderAct == 3, "Z-order contract is wrong")
endpoint, body = capture(function() SetLayerFreeze(2, true) end)
assert(endpoint == ENDPOINT.FreezeLayer and body.enable == 1, "Layer freeze contract is wrong")

Controls.SceneName2.String = "New Show"
endpoint, body = capture(function() CreateScene(2) end)
assert(endpoint == ENDPOINT.CreatePreset and body.presetId == nil and body.overWrite == 0, "Preset create contract is wrong")
endpoint, body = capture(function() SaveScene(2) end)
assert(endpoint == ENDPOINT.SavePreset and body.presetId == 11 and body.overWrite == 1, "Preset overwrite contract is wrong")
endpoint, body = capture(function() LoadScene(2) end)
assert(endpoint == ENDPOINT.LoadPreset and body.presetId == 11, "Preset play contract is wrong")

Controls.BackgroundEnable2.Boolean = true
Controls.BackgroundId2.Value = 3
endpoint, body = capture(function() ApplyBackground(2) end)
assert(endpoint == ENDPOINT.Background and body.screenId == 2 and body.enable == 1, "Background contract is wrong")
endpoint, body = capture(function() SetBlackout(2, true) end)
assert(endpoint == ENDPOINT.Blackout and body.type == 1, "FTB contract is wrong")
endpoint, body = capture(function() SetScreenFreeze(2, true) end)
assert(endpoint == ENDPOINT.FreezeScreen and body.enable == 1, "Screen freeze contract is wrong")

resetTransport()
local before = #HttpClient.requests
WControl("QuickInput1", 2).Boolean = true
WControl("QuickInput1", 2).EventHandler(WControl("QuickInput1", 2))
assert(#HttpClient.requests == before + 1 and NovaState.inFlight.body.inputId == 8,
  "Quick input did not switch the active layer")
resetTransport()
WControl("QuickPreset1", 2).Boolean = true
WControl("QuickPreset1", 2).EventHandler(WControl("QuickPreset1", 2))
assert(NovaState.inFlight.endpoint == ENDPOINT.LoadPreset and NovaState.inFlight.body.presetId == 11,
  "Quick preset did not load the selected screen")

NovaState.suppressEvents = true
Controls.Screen2.String = Controls.Screen.String
NovaState.suppressEvents = false
SelectedScreenChanged(2)
assert(EnsureWorkspaceState(2).screenId == nil, "Exclusive screen assignment was not enforced")
EnsureWorkspaceState(2).screenId = 2
RebuildAllScreenChoices()

decoded.success = { status = 0, msg = "", sign = "remove-me", body = { screens = {
  { screenId = 0, name = "Main" }, { screenId = 2, name = "Wide" }, { screenId = 7, name = "Portrait" }
} } }
resetTransport()
QueueRead(ENDPOINT.ScreenList, {}, "Read screens")
HttpClient.last.EventHandler({}, 200, "success", nil)
assert(NovaState.connected and NovaState.lastHttpCode == 200 and NovaState.lastApiStatus == 0,
  "Successful response was not applied")
assert(decoded.success.sign == nil, "Response signature was retained")

decoded.encrypted = { status = 0, msg = "", body = "ciphertext" }
resetTransport()
QueueRead(ENDPOINT.ScreenList, {}, "Encrypted")
HttpClient.last.EventHandler({}, 200, "encrypted", nil)
assert(Controls.LastError.String:find("disable encryption", 1, true), "Encrypted response was not detected")

UpdateDiagnosticSnapshot()
local snapshot = BuildDiagnosticSnapshot()
assert(#snapshot.workspaces == 3 and snapshot.inputs[1].width == 1920,
  "Workspace/input detail diagnostics are incomplete")
assert(not Controls.DiagnosticSnapshot.String:find("test%-project"), "Diagnostics exposed credentials")

print("Q-SYS 2.0.3 workspace runtime tests: OK")
