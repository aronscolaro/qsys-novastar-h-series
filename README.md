# NovaStar H-Series OpenAPI for Q-SYS

<!-- current-main-package -->
**Developed by Aron Scolaro** · [GPLv3](LICENSE) · Version 2.0.4

[Download the current Q-SYS package](https://github.com/aronscolaro/qsys-novastar-h-series/raw/refs/heads/main/downloads/qsys-novastar-h-series.zip) · [SHA-256](downloads/SHA256SUMS.txt)

The panel layout assigns distinct drawing positions to stacked graphics so that repeated labels and groups stay visible in Designer 10.5.1.

Install the files in `Plugins/`. The archive includes the corresponding editable code in `Source/`. Install only one format for each plugin ID.

Geometry controls require a selected layer. A nudge or a direct control-pin edit with no target cannot create a geometry draft or change a different workspace.

Q-SYS plugin `2.0.4` for controlling NovaStar H-Series processors through the official HTTP OpenAPI.
The component requires Q-SYS Designer/Core `10.2+` and uses HTTP port `8000` by default.

Co-developed with **Jota Soares**, with support from
**Nova_XD Technology Experience** and **AVXP Experience**.

## Compatibility

- NovaStar H2, H5, H9, and other H-Series models using the same OpenAPI.
- OpenAPI projects with `Encryption` disabled.
- Physical inputs with `sourceType == 1`.
- Up to eight independent workspaces per plugin instance.
- Screens with non-sequential IDs, global origins, and different aspect ratios.

UDP, DES, Secret Key, IPC, mosaic, playlist, and crop support are not included in this version.

## Installation

Extract the .qplugx from the Plugins folder in the package above and copy it into the Q-SYS Designer plugins directory. `Novastar_HSeries_OpenAPI.qplug` is the editable source file. Restart Designer and enter your processor address and OpenAPI Project ID on Setup.

To generate a `.qplugx` package from the same source, run the manual **Package Q-SYS plugin** workflow or use `tools/Build-Qplugx.ps1` on Windows. Install one format per Plugin ID.

## OpenAPI Configuration

1. Open the processor IP address in a web browser.
2. Go to `Settings > OpenAPI Management`.
3. Create a project with encryption disabled.
4. Enter only the `Project ID` on the plugin Setup page.
5. Keep `HTTP Port = 8000` and ensure the Q-SYS Core clock/NTP is correct.
6. Click `Connect`, then `Refresh inventory`.

OpenAPI authenticates every request even when encryption is disabled. The plugin sends the
`Project ID`, timestamp, and `Base64(MD5 hexadecimal(timestamp + pId))` signature. The Secret Key
is never used, stored, or displayed.

## Workspaces

The `Screen Workspaces` property creates between one and eight tabs and defaults to two. The
`Screen 1 Tab Name` through `Screen 8 Tab Name` properties customize their visible names.

Each workspace provides:

- exclusive association with a real `screenId`;
- independent screen, layer, input, preset, and background selection;
- an independent SVG preview;
- local screen and layer preview colors;
- independent Aspect Lock and quick-bank state;
- layer, preset, background, blackout, and freeze commands.

Screens are automatically associated in the order returned by `/screen/readList`. A screen cannot
be assigned to two tabs in the same plugin instance. Workspaces without an available screen remain
`Unassigned`.

Workspace 1 preserves the existing public pin names, including `Screen`, `Layer`, `LayerX`, `Scene`,
and `Blackout`. Additional workspaces append their index: `Screen2`, `Layer2`, `LayerX2`, `Scene2`,
and `Blackout2`, through index 8.

## Preview

Each `CanvasPreview` uses one continuous SVG. It contains no cells, hotspots, or button grid. The
viewport preserves the screen's exact aspect ratio inside the fixed Q-SYS control area and adds
letterboxing when required.

Layers use global NovaStar coordinates. Rendering converts `layer.x - screen.originX` and
`layer.y - screen.originY`, clips content to the screen, and respects Z-order. Preview colors are
persistent local preferences and never generate HTTP requests.

## Geometry

X, Y, Width, and Height are editable through fields and steppers. The selected step can be `1`,
`10`, or `100`. Changes for the same layer are coalesced for 250 ms and send only the latest
`/layer/writeWindow` request.

- `Aspect Lock`: changing Width recalculates Height, and changing Height recalculates Width, using
  `/input/readDetail`.
- `Layer Full Screen`: applies the screen origin and full dimensions, ignoring Aspect Lock.
- `Center Native`: centers the layer at its native input resolution without upscaling smaller
  sources; larger sources are proportionally reduced to fit.
- Resolution `0x0`: uses a 16:9 fallback and reports that fallback in the status.

Changing the input does not automatically resize the layer.

## Quick Banks

Each workspace has eight input buttons and eight preset buttons, with previous/next navigation.

- A quick input changes the source of the selected layer and is disabled without a layer or when
  the input is offline.
- A quick preset loads the preset on the screen assigned to that tab.
- Add/Remove, Full Screen, Center Native, freeze, Z Top/Bottom, preset, BKG, blackout, and screen
  freeze commands are available on the same page.

Quick-bank buttons are internal and do not create hundreds of user pins.
The workspace page consolidates these banks and the main layer, preset, background, blackout, and
freeze commands in a compact, visually separated `Quick Access - Screen Shortcuts` panel.

## Plugin Limits

- One H-Series processor per plugin instance.
- One to eight independent screen workspaces, with exclusive screen assignment.
- Eight visible inputs and eight visible presets per quick-bank page; arrows expose the remaining items.
- Physical inputs only (`sourceType == 1`); offline inputs cannot create layers.
- Q-SYS Designer/Core 10.2 or later and OpenAPI projects with encryption disabled.
- Screen, layer, preset, background, and resolution limits are determined by processor model and firmware.
- The canvas is a preview; geometry editing uses the numeric controls and steppers.

## Endpoints

Read operations:

- `/device/readDetail`
- `/screen/readList`
- `/screen/readDetail`
- `/input/readList`
- `/input/readDetail`
- `/layer/detailList`
- `/preset/readList`
- `/bkg/readAllList`

Write operations:

- `/layer/create`, `/layer/delete`, `/layer/writeWindow`, `/layer/writeSource`
- `/layer/writeGeneral`, `/layer/writeZIndex`, `/layer/freeze`
- `/preset/createPreset`, `/preset/overWrite`, `/preset/play`, `/preset/deletePreset`
- `/screen/writeBKG`, `/screen/ftb`, `/screen/writeFreeze`

Writes are never retried automatically. Reads may receive one additional attempt after transport or
HTTP 5xx failures. After a successful write, the affected resource is read back from the processor.

## Diagnostics

`DiagnosticSnapshot` includes workspace/screen associations, geometry, input resolutions, aspect
fallback status, active banks, presets, and visual preferences. It never includes the Project ID,
signature, or Secret Key.

The Help page contains the complete OpenAPI setup procedure in English.

## Tests

```powershell
npx --yes luaparse Novastar_HSeries_OpenAPI.qplug
npx --yes --package=fengari-node-cli fengari tests/qsys_design_time_test.lua
npx --yes --package=fengari-node-cli fengari tests/qsys_runtime_test.lua
powershell -NoProfile -ExecutionPolicy Bypass -File tests\simulator_smoke_test.ps1 -Port 18004
```

The simulator validates strict payloads and provides 16:9, ultrawide, and vertical screens, plus
1920x1080, 3840x2160, vertical, and `0x0` input fixtures.

## References

- Q-SYS Dynamic Pages: https://help.qsys.com/DeveloperHelp/Content/Code_Examples/Dynamic_Pages.htm
- Q-SYS Plugin API: https://help.qsys.com/DeveloperHelp/Content/Standards_Definitions/Reserved_Functions.htm
- Q-SYS EzSVG: https://help.qsys.com/Content/Control_Scripting/Using_Lua_in_Q-Sys/EzSVG.htm
- NovaStar H-Series OpenAPI: https://openapi.novastar.tech/en/h/

## License

This project is licensed under the [GNU General Public License v3.0 only](LICENSE). See [NOTICE](NOTICE) for development attribution. When redistributing a version, preserve the notices and provide its corresponding source under GPLv3.
