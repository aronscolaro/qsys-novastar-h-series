Reflect = nil
Controls = nil
dofile("Novastar_HSeries_OpenAPI.qplug")

local function properties(workspaceCount)
  local props = {}
  for _, property in ipairs(GetProperties()) do props[property.Name] = { Value = property.Value } end
  props["Screen Workspaces"].Value = workspaceCount
  return props
end

local function controlsFor(props)
  local controls = {}
  for _, definition in ipairs(GetControls(props)) do
    assert(not controls[definition.Name], "Duplicate control: " .. definition.Name)
    controls[definition.Name] = definition
  end
  return controls
end

assert(PluginInfo.Version == "2.0.4", "Unexpected plugin version")
assert(PluginInfo.Id == "2a695b3a-91ca-4266-b557-5aeed83df03a", "Unexpected Plugin ID")
assert(PluginInfo.Author:find("Aron Scolaro", 1, true)
  and PluginInfo.Author:find("Jota Soares", 1, true)
  and PluginInfo.Author:find("Support: Nova_XD Technology Experience and AVXP Experience", 1, true),
  "Plugin credits are incomplete")
assert(#NOVA_XD_LOGO_BASE64 > 1000 and #NOVASTAR_LOGO_BASE64 > 1000, "Embedded logos are missing")

local defaultWorkspaceCount
for _, property in ipairs(GetProperties()) do
  if property.Name == "Screen Workspaces" then defaultWorkspaceCount = property.Value end
end
assert(defaultWorkspaceCount == 2, "Default workspace count must be two")

for _, count in ipairs({ 1, 3, 8 }) do
  local props = properties(count)
  local controls = controlsFor(props)
  local pages = GetPages(props)
  assert(#pages == count + 3, "Wrong dynamic page count for " .. tostring(count))
  assert(pages[1].name == "Setup" and pages[#pages - 1].name == "Diagnostics"
    and pages[#pages].name == "Help", "Global page order changed")

  for workspaceIndex = 1, count do
    local suffix = workspaceIndex == 1 and "" or tostring(workspaceIndex)
    local page = pages[workspaceIndex + 1]
    assert(page.name == "Screen " .. tostring(workspaceIndex), "Workspace tab fallback is wrong")
    for _, base in ipairs({
      "Screen", "ScreenDimensions", "Input", "InputOnline", "InputResolution", "InputAspectStatus",
      "Layer", "LayerName", "LayerX", "LayerY", "LayerWidth", "LayerHeight", "GeometryStep",
      "AddLayer", "RemoveLayer", "SwitchInput", "LayerTop", "LayerBottom", "LayerFlip", "LayerFreeze",
      "AspectLock", "LayerFullScreen", "LayerCenterNative", "CanvasPreview", "CanvasStatus",
      "LayerPreviewColor", "CanvasBackgroundColor", "Scene", "SceneSlot", "SceneName",
      "CreateScene", "SaveScene", "LoadScene", "DeleteScene", "Background", "BackgroundEnable",
      "ApplyBackground", "Blackout", "ScreenFreeze", "QuickInput1", "QuickPreset1"
    }) do
      assert(controls[base .. suffix], "Missing workspace control " .. base .. suffix)
    end
  end

  assert(controls.CanvasAppearanceState and not controls.CanvasAppearanceState2,
    "Appearance state must be one shared internal control")
  for name in pairs(controls) do
    assert(not name:find("CanvasCell", 1, true), "Canvas grid control returned: " .. name)
    assert(name ~= "CanvasAction", "CanvasAction returned")
  end

  for pageIndex, page in ipairs(pages) do
    props.page_index = { Value = pageIndex }
    local layout, graphics = GetControlLayout(props)
    assert(type(layout) == "table" and next(layout), "Empty layout for " .. page.name)
    assert(type(graphics) == "table" and #graphics > 0, "Empty graphics for " .. page.name)
    for name, item in pairs(layout) do
      assert(controls[name], page.name .. " references unknown control " .. name)
      assert(type(item.ZOrder) == "number", page.name .. ": " .. name .. " has no ZOrder")
      if item.Style == "Text" or item.Style == "ComboBox" then
        assert((item.FontSize or 0) >= 10, page.name .. ": text is too small")
        assert(type(item.Fill) == "table" and item.Fill[1] < 100, page.name .. ": input is not dark")
        assert(type(item.TextColor) == "table" and item.TextColor[1] > 200, page.name .. ": text is not light")
      end
    end
    local logoCount = 0
    local graphicText, positions = {}, {}
    for _, item in ipairs(graphics) do
      assert(type(item.ZOrder) == "number", "Graphic has no ZOrder")
      assert(not positions[item.ZOrder], "duplicate graphic order on " .. page.name)
      positions[item.ZOrder] = true
      if item.Type == "Image" then logoCount = logoCount + 1 end
      if type(item.Text) == "string" then graphicText[#graphicText + 1] = item.Text end
    end
    assert(logoCount >= 1, page.name .. " is missing NOVA_XD branding")
    if pageIndex == 1 then assert(logoCount >= 2, "Setup is missing NovaStar branding") end
    if pageIndex >= 2 and pageIndex <= count + 1 then
      local suffix = pageIndex == 2 and "" or tostring(pageIndex - 1)
      assert(layout["CanvasPreview" .. suffix], "Workspace preview missing")
      assert(layout["CanvasPreview" .. suffix].Size[1] == 520
        and layout["CanvasPreview" .. suffix].Size[2] == 293, "Preview dimensions changed")
      assert(layout["QuickInput1" .. suffix] and layout["QuickPreset8" .. suffix], "Quick banks are incomplete")
      assert(layout["QuickInput1" .. suffix].Size[2] == 30
        and layout["AddLayer" .. suffix].Size[2] == 24, "Quick Access controls are not compact")
      assert(table.concat(graphicText, "\n"):find("QUICK ACCESS - SCREEN SHORTCUTS", 1, true),
        "Workspace is missing the Quick Access divider")
    end
    if page.name == "Help" then
      local helpText = table.concat(graphicText, "\n")
      assert(helpText:find("Aron Scolaro and Jota Soares", 1, true), "Help is missing developer credits")
      assert(helpText:find("Nova_XD Technology Experience | AVXP Experience", 1, true),
        "Help is missing support credits")
      assert(helpText:find("1 to 8 independent workspaces", 1, true), "Help is missing screen limits")
      assert(helpText:find("processor model and firmware", 1, true), "Help is missing hardware limits")
      assert(not helpText:find("Configurar", 1, true) and not helpText:find("processadora", 1, true),
        "Help contains untranslated Portuguese text")
    end
  end
end

local named = properties(3)
named["Screen 1 Tab Name"].Value = "Sala"
named["Screen 2 Tab Name"].Value = "Sala"
named["Screen 3 Tab Name"].Value = ""
local namedPages = GetPages(named)
assert(namedPages[2].name == "Sala", "Custom tab name was lost")
assert(namedPages[3].name == "Screen 2" and namedPages[4].name == "Screen 3",
  "Duplicate/empty tab names did not fall back")

local rectified = RectifyProperties(properties(3))
assert(rectified["Screen 3 Tab Name"].IsHidden == false and rectified["Screen 4 Tab Name"].IsHidden == true,
  "Workspace tab properties were not hidden correctly")

print("Q-SYS 2.0.4 dynamic design-time structure: OK")
