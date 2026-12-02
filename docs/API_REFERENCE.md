# SUBSTRATUM SDK — Unified API Reference

> **Tested against:** Apotheosis Engine 1.6 (LÖVE 11.5) · **SDK API:** `1.2.3` · Windows / Linux / macOS / Android
**License:** GPL-3.0 · **Requires:** a legitimate Steam copy of the game

One API (`game.mods`) on every platform. Platform differences live in §2 and §15 only.

**Notation.** `fn(a, b[, c])` — `[, c]` optional. Types: `string`, `number`,
`integer`, `boolean`, `table`, `function`, `nil`. Ranges `0..1`; enums `"a" | "b"`.
Colors as tables are `{r, g, b[, a]}` floats `0..1`; as strings `"#RRGGBB"`.

---

## 1. Mod anatomy & lifecycle

Folder with `mod.lua` returning a table:

| Field | Type | Notes |
|---|---|---|
| name | string | display name |
| version | string | e.g. `"1.0.0"` |
| author | string | |
| desc | string | |

| Callback | Signature | When |
|---|---|---|
| `M.init` | `(mod, game, folder)` | during load; **register only** (scenes/audio absent); `pcall`ed, error → `mod._error` |
| `M.onLoad` | `(mod, game, folder)` | after `game:load()`; live objects safe; `pcall`ed |

Order: overrides → chunk → `init` → `game:load()` → `onReady` queue → `onLoad`.
`game.mods:restart()` re-runs everything with current toggle config.

Mod record fields: `_folder` string, `_path` string, `_external` boolean,
`_enabled` boolean, `_core` boolean, `_error` string|nil.

## 2. Install paths

| Platform | User mods | Overrides |
|---|---|---|
| Windows fused | `%APPDATA%\apot01\mods\` | `%APPDATA%\apot01\overrides\` |
| Windows unfused | `%APPDATA%\LOVE\apot01\…` | same root |
| Linux | `~/.local/share/love/apot01/…` | same root |
| macOS | `~/Library/Application Support/love/apot01/…` | same root |
| Android | built-in **plus** `/sdcard/apotheosis/mods/` | **plus** `/sdcard/apotheosis/overrides/` |

Android sdcard needs **All Files Access**; grant detected live on focus.
Music: `/sdcard/apotheosis/music/`.

## 3. Core handle
Accessed via game.mods (e.g. game.mods:onReady(fn)):
- `onReady(fn)` — `fn(game)`; runs now if loaded else queued.
- `onKey(key, fn)` — `key`: string love keyconstant (`"f4"`, `"escape"`…). `fn(game, key, scancode, isrepeat)`; **return `true` to consume**.
- `get(name)` — `name`: string (`name` or `_folder`) → mod table|nil.
- `restart()` — none.
- `toggleMod(folder)` — `folder`: string folder name → new enabled boolean; `false` if `_core`; persists; **full effect after restart**.
- `openFolder([dir])` — `dir`: string path (Android; default `"/sdcard/apotheosis/mods"`). Desktop: ignores arg, opens save dir.
- `version` / `api` — string. `loaded` / `discovered` / `disabled` / `overrides` — tables.
- `ui.X` — lazy module: `Widgets | Theme | Cursor | Rect | Format | MatrixRain | Ascension | Kit3D`.
- `onSceneEnter(name, fn)` — `name`: string (`"intro"` | `"title"` | `"boot"` | `"desktop"` | `"arcade"` | `"speedrun"` | `"credits"` | `"ending"` …); `fn(game, scene, prev)` runs right after `scene:enter(prev)` → `true`.
- `currentScene()` → string active scene `.name` | `nil`.
- `onEvent(name, fn)` — `game.events:on(name, fn)` → unsubscribe `function()`.
- `emitEvent(name[, payload])` — `game.events:emit(name, payload)`.
- `game.mods` is wrapped in a **read-only proxy** (`__newindex` errors; `__metatable = false`).

## 4. Terminal & logbook

- `addTerminalCommand(def)` — `def`: table
  - `name`: string (**required**) — command word.
  - `help`: `{en=string[, jp=string]}` | nil — help listing text.
  - `fn`: `function(args, term, rawArgs)` → string|nil — `args`: array of split argument strings; `term`: terminal app; `rawArgs`: unsplit raw trailing argument string (`self._modRawArgs`). Returned string is printed. **Need `game`? Capture it as an upvalue — first param is `args`, not `game`.**
  - `secret`: string | nil — unlock id; typing sets the flag instead of running `fn`.
  - `lore`: `{en=string}` | nil — one-time flavor printed with `secret`.
- `removeTerminalCommand(name)` / `listTerminalCommands()` — string / → array of strings.
- `addLog(key, text[, kao[, glitch]])`
  - `key`: string — unique entry id.
  - `text`: string — the line (en).
  - `kao`: string|nil — portrait/face id (valid ids: see `src/data/logs.lua`); nil = none.
  - `glitch`: **number 0..1** | nil (default nil) — corruption intensity; 0 clean → 1 fully glitched. Same scale as `pushLog` and virus log lines.
- `pushLog(text[, glitch])` — `text`: string; `glitch`: **number 0..1** (default 0).
- `fireLog(key)` — triggers `game.logbook:fire(key)`.
- Secret commands can also pass `hash = require("src.core.passhash").of("word")` instead of `name`.


## 5. Localization

- `registerFlag(lang, drawFn)` — `lang`: string; `drawFn(x, y, w, h, alpha)` → `true` (custom language selector flag).
- `addString(key, translations)` — `key`: string; `translations`: string | `{en=…, jp=…}`.
  Auto-namespaces used by: pause/title/option/theme/app labels.

## 6. Apps

- `registerApp(def, AppClass)`
  - `def.id`: string (**required**, unique).
  - `def.title` / `def.title_jp` / `def.sub`: string | nil.
  - `def.icon`: string | nil (default `"量"`) — one glyph.
  - `def.eager`: boolean | nil — `fixedUpdate` runs while closed.
  - `def.unlock`: table | nil (default `{always=true}`); e.g. `{flag="secret.x"}`.
  - `AppClass`: table — `require("src.apps.app"):extend()` subclass:
    - numbers (pixels): `windowW, windowH, minW, minH`.
    - booleans: `transient`, `resizable`.
    - `new(game)` — call `Class.super.new(self, game)` first.
    - `drawBody(x, y, w, h)` — numbers, client area.
    - `mousepressed(lx, ly, b)` / `mousereleased` / `mousemoved` / `wheelmoved(dx, dy)` — local coords; `b`: integer button (1 left).
    - `update(dt)` / `fixedUpdate(dt)` — `dt`: number seconds.
    - `serialize()` → table | `restore(data)` — save-slot persistence.
    - helpers: `localMouse()`, `layout()`, `print/printWrap/printFit`, `textScale()`.
 - Optional window flags on `def` (or `AppClass`): `resizable` (bool, default `true`), `closable` (bool, default `true`), `maximizable` (bool, default `true`), `minimizable` (bool, default `true`).
- `unlockApp(id)` / `unlockLegacyApp(id)` / `removeApp(id)` — `id`: string.
- `listApps()` → array of strings.
- `completeApp(appId)` / `isAppCompleted(appId)` → boolean / `getCompletedApps()` → array of strings.
- `registerMinigame(id[, autoFound])` — `id`: string; `autoFound`: boolean|nil (`true` marks found immediately) → boolean (aliases `src.apps.<id>.<id>` to registered app module).
- `listMinigames()` → array of strings. `isMinigameFound(id)` → boolean. `markMinigameFound(id)` — marks discovered in `game.meta`.

## 7. Processes

- `addProcess(def)` — `def`: table
  - `key`: string (**required**); `name`: string; `ring`: **integer 0..6** (vanilla rings; 5 = MONADIC, 6 = ADI).
  - `deps`: array of key strings | nil; `apps`: array of app-id strings | nil.
  - `takes`: string effect id | nil; `watch`: array of strings | nil.
  - `present`: table | nil, e.g. `{unlocked="<id>"}`.
- `removeProcess(key)`, `killProcess(key)`, `reviveProcess(key)`, `isProcessDead(key)` — `key`: string → boolean (kill/revive/dead).
- `isEffectAlive(effect)` — `effect`: string effect id → boolean.
- `getKilledProcesses()` → table snapshot. `listProcesses()` → array of `{key,name,ring}`.

## 8. Materials & powers

- `addMaterial(id, name_en, name_jp, color, weight)`
  - `id`: string; names: strings (`name_jp` may equal en).
  - `color`: table `{r,g,b[,a]}` 0..1.
  - `weight`: number (default 10) — drop weight.
  - Creates pool `mat.<id>` (number, starts 0, re-seeded each run) + HUD chip gated `> 0`.
- `removeMaterial(id)` / `listMaterials()` — string / → array of strings.
- `removePower(id)` / `listPowers()`.
- `addPower(def)` — `def.id`: string (**required**); `def.row`: string (default `"engage.power." .. def.id`); `def.cost`: number (default 250); `def.requires`: table of ids (default {}).
- `addAchievement(def)` — `def`: `{id=string, check=function(game)->boolean, name={en=…[, jp=…]}, desc={en=…[, jp=…]}}` (replaces existing `id`) → `true`. *(Evaluated locally; Steam sync blocked while modded.)*
- `removeAchievement(id)` — string (`list` + `planned`) → boolean. `listAchievements()` → array of strings.
- `isAchievementUnlocked(id)` — string → boolean (`pcall(a.check, game)`). `enablePlannedAchievement(id)` → boolean.
- `getStat(key)` → number (default `0`). `bumpStat(key[, n])` — increments by `n` (default `1`).
- `getUpgradeLevel(id)` → integer (default `0`). `isUpgradeMaxed(id)` → boolean. `listUpgradeIds([setId])` → array of strings.
- `isRunCompleted()` → boolean. `markRunCompleted()` — marks run completed in `game.meta`.
- `setFlag(flag[, val])` (`val` default `true`) / `getFlag(flag)` → boolean.
- `addSentience(amount)` → number new value (also triggers game.unlocks:update(0)). `getSentience()` → number.
- `addResource(pool, amount)` / `getResource(pool)` → number.
- `listResource()` → sorted array of active resource pool keys (`"dust"`, `"substratum"`, `"shards"`
- `getBalance(path)` / `setBalance(path, value)` — dot path into `src.data.balance` (e.g. `"boot.duration"`).

## 9. UI injection

- `openApp(appId)` — programmatically opens or focuses a registered desktop app window (`appId: string`). Returns the window object or `nil`.
- `closeApp(appId)` — closes an open app window by `id`. Returns `true` if closed, `false` if not currently open.
- `focusApp(appId)` — restores (if minimized) and brings an open app window to the front. Returns `true` on success.
- `getOpenApps()` — returns an array of `app.id` strings for all currently open desktop windows.
- `addPauseButton(id, label, fn[, danger])` — `fn(game, pauseMenu)`; `danger`: boolean|nil (red style).
- `addTitleButton(id, label, fn)` — `fn(game, titleScene)`.
- `removePauseButton(id)` / `removeTitleButton(id)` — string.
- `addOption(tab, label, rowDef)` — `tab`: **integer 1..3** (audio/display/game); `rowDef`: table
  - `key`: string (**required**, unique; value persists in `game.settings[key]`).
  - `kind`: `"toggle" | "slider" | "cycle" | "stepper"` (mod-safe). (`"wide"|"action"|"folder"` exist but bind panel-internal methods — avoid.)
  - `default`: boolean (toggle) | number (slider/stepper) | option `v` (cycle).
  - `min`,`max`: numbers (slider). `options`: array of `{v=any, label=string|labelId=string}` (cycle/stepper).
- `removeOption(key)` — string.
- `addCreditRow(kind, text)` — `kind`: `"gap" | "title" | "head" | "text"`; `text`: string|nil (nil for gap).
- `setStudioLogo(path)` — `path`: string image path (love-fs or absolute) → true; live-swaps current scene.
- `addHeadlineResource(key, label, color, owner, gate)`
  - `key`,`label`: strings; `color`: table `{r,g,b[,a]}` | nil (default amber).
  - `owner`: string app-id | nil; `gate`: `function(game)` → boolean | nil.
- `triggerCrash([skipBoost])` — `skipBoost`: boolean|nil; true = jump straight into the fault sequence.
- `playBoot([mode])` — `mode`: string|nil (default `"reboot"`; other modes per boot scene).
- `addBootModule(name)` / `removeBootModule(name)` / `listBootModules()` — string / → array of strings.
- `setTitleMascot(def[, opts])` — replaces the corner mascot on the main title screen (`Title` scene); `def`: `string` image path (auto-fitted to corner slot with default `"overlay"` shader) | `function(titleScene, t)` custom draw callback (default opaque `"normal"`, or pass `opts = { blend = "overlay" }` to composite onto the background grid via `mascotOverlay`) | `{ image = string|Image|Canvas[, draw = fn][, x, y, scale, rot][, blend = "overlay"|"normal", flip = boolean, alpha = 0..1] }` | `nil` / `false` (releases ownership and restores vanilla if owned by caller) → `boolean` *(single global slot, last mod wins)*.
- `setGameLogo(path)` — `path`: string image path → `true`; replaces `self.logo` on title/boot/credits/ending and live-swaps current scene.
- `getSetting(key)` / `setSetting(key, val)` — reads/writes `game.settings[key]` and persists settings.
- `setNewsEnabled(on)` — `on`: boolean (`false` sets `game.noNews = true`; `true` starts `game.news`) → boolean active state.
- `setNewsPosts(rows)` — `rows`: array of `{title=string, text=string, date=epoch, url=string}` | `nil` (restores original `news` methods) → `true`.
- `setWindowProps(appId, props)` — dynamically alters an open window `(x, y, w, h, minW, minH, resizable, closable, maximizable, minimizable, title, state = "normal" | "minimized" | "maximized")` → boolean.
- `shake([amount])` — triggers CRT-wide camera shake (Game:drawWorld) via `game.juice:shake(amount or 12)`.

### 10. Cosmetics

* **`addTheme(row)`** — `row`: table
  * **`id`, `name`, `tip`**: strings (`id` is unique slug; `name` & `tip` are displayed in the Aesthetics app).
  * **`palette`**: table of `key → "#RRGGBB"` | `{r, g, b[, a]}` (all optional, fall back to `stock`):
    * **Core UI:** `wallpaper`, `fieldDark`, `field`, `fieldLight`, `line`, `lineBright`, `cream`, `creamDim`, `amber`, `amberDim`, `glowGood`, `bad`
    * **Window & Shell:** `titlebar`, `titlebar2`, `titlebarText`, `titlebarBlur`, `titlebarBlur2`, `titlebarTextBlur` *(inactive titlebar colors auto-derived if omitted)*, `shellFace`, `shellFaceHi`, `shellFaceLo`, `shellEdge`, `shellEdgeHi`, `shellLight`, `shellDark`, `shellText`, `shellTextDim`, `shellAccent`, `shellTray`, `iconText`, `iconGlyph`, `iconShadow`
  * **`chrome`**: table of window & taskbar styling options:
    * `radius`: integer px (e.g. `0`, `2`, `7`, `8`, `10`)
    * `border`: integer px (e.g. 1, 2, 4) (can be more but unusable)
    * `gradDir`: `"h"` | `"v"` (titlebar gradient direction)
    * `buttons`: `"glyph"` | `"dots"` | `"boxes"`
    * `titleAlign`: `"left"` | `"center"`
    * `stripe`: `"rule"` | `"rainbow"` | `"hazard"` | `{ "#RRGGBB", ... }` | custom ID from `registerStripe` *(3 px bar at the bottom of window titlebars; `"rainbow"`, color arrays, and custom stripes also draw a 2 px bar along the top of the taskbar unless `taskbarStripe = false`)*
    * `taskbarStripe`: boolean *(optional; set `false` to disable custom/array stripes on the taskbar)*
    * `gloss`: boolean *(optional glossy top highlight)*
    * `bevel`: boolean *(optional classic 3D bevel edge)*
    * `tray`: boolean *(system tray styling)*
  * **`wallpaper`**: table (`kind` + `base = "#RRGGBB"` used for the Aesthetics card preview + kind-specific colors):
    * `"grid"`: `{ kind = "grid", base = "#RRGGBB" }`
    * `"solid"`: `{ kind = "solid", base = "#RRGGBB", color = "#RRGGBB"[, dither = "#RRGGBB"] }` *(Note: `dither` may cause lag on some Windows OpenGL drivers)*
    * `"sky"`: `{ kind = "sky", base, sky1, sky2, hill, hill2, bubble }`
    * `"skyline"`: `{ kind = "skyline", base, top, mid, horizon, city, lit }`
    * `"dots"`: `{ kind = "dots", base, color, dots = { "#...", ... } }`
    * `"hex"`: `{ kind = "hex", base, color, ink }`
    * `"sunset"`: `{ kind = "sunset", base, top, horizon, sun1, sun2, floor, grid }`
    * `"lcd"`: `{ kind = "lcd", base, color, ink, dark }`
    * `"phosphor"`: `{ kind = "phosphor", base, color, ink }`
    * `"holo"`: `{ kind = "holo", base, color, blobs = { "#...", ... } }`
    * Custom ID from `registerWallpaper`: `{ kind = "my_wallpaper", base = "#RRGGBB", ... }`
  * **`cursor`**: `"arrow"` | `"pixel"` | `"heart"` | `"cross"` | `"wand"` | custom ID from `registerCursor` *(default `"arrow"`)*
  * **`trail`**: `"sparkle"` | `"bubble"` | `"pixel"` | `"heart"` | `"star"` | custom ID from `registerTrail` *(default `"sparkle"`)*
  * **`trailColors`**: array of `"#RRGGBB"` strings (e.g. `{ "#E8C170", "#F4ECD8", "#9BE8C9" }`)
  * **`crt`**: number `0..1` *(optional CRT scanline/curvature intensity, e.g. `0.85`)*
* **`removeTheme(id)`**: removes a theme by `id`.
* **`listThemes()`**: returns array of all registered theme IDs.
* **`registerStripe(id, drawFn)`**: registers a custom procedural stripe renderer `drawFn(x, y, w, h, alpha)` usable in `chrome.stripe`.
* **`listStripes()`**: returns array of built-in and custom stripe IDs.
* **`registerWallpaper(id, drawFn)`**: registers a custom wallpaper renderer `drawFn(w, h, workH, t, wp, fonts)` usable in `wallpaper.kind`.
* **`listWallpapers()`**: returns sorted array of built-in and custom wallpaper `kind` IDs.
* **`registerTrail(id, drawFn)`**: registers a custom cursor trail particle renderer `drawFn(x, y, r, rot, col, k)` usable in `row.trail`.
* **`listTrails()`**: returns array of built-in and custom trail IDs.
* **`registerToy(def)`**: adds a custom toggleable desktop toy under **Desktop Toys** in the Aesthetics app (`def`: `{ key, label, tip, default = boolean, layer = "desktop"|"top", update = function(dt, game, desktop), draw = function(fonts, game, desktop) }`).
* **`listToys()`**: returns array of all built-in and custom desktop toy keys.
* **`registerCursor(id, drawFn)`**: registers a custom cursor renderer `drawFn(x, y, fill, outline)` usable in `row.cursor`.
* **`registerMascot(id, name, path)`**: adds a custom mascot image to the Aesthetics mascot selector.
* **`setMascot(path, opts)`**: sets the active desktop mascot image (`path` or registered ID/name) and optional placement `{ blend = "normal"|"overlay", flip = boolean, x = 0..1, y = 0..1, deg = number, size = number }`.

## 11. Audio

- `addMusicTrack(filePath)` — `filePath`: string (absolute OS path or love-fs path); appended to playlist on ready.
- `playSound(name[, pitch])` — `name`: string bank id (observed: `"tick" "deny" "upgrade" "explode" "static" "collapse" "complete" "virusPopup"`); `pitch`: number|nil.

## 12. Virus & guests

- `Virusinfect()` / `Viruscure()` / `isInfected()` → boolean.
- `addVirusAd(ad)` → integer index — `ad`: `{name=string|nil, title, body, button}`; each of title/body/button: string | `{en=…[, jp=…]}`. Survives ad reloads.
- `removeVirusAd(nameOrIndex)` — string name | integer index → boolean.
- `spawnVirusPopup([adOrIndex])` — `adOrIndex`: **integer 1..#ads** | inline ad table `{title, body[, button]}` (strings or `{en=…[, jp=…]}`; temporarily appended to `VirusAds.list`, spawned with `app.advert` overridden on that popup instance, and immediately removed from the list) | `nil` (random) → window|nil.
- `setGhostCount(count)` → integer applied — `count`: **integer 0..4** (clamped to ghost pool; vanilla max 4). Sets a *floor*; single global value, last caller wins.
- `getGhosts()` → array of ghost records.

## 13. Transmissions

- `setTransmission(stage, lines)` — `stage`: integer; `lines`: array of string | `{en=…}`.
- `playTransmission(stageOrLines)` — integer existing stage **or** table lines (auto-stage 99) → boolean.

## 14. Endgame

- `setAscensionStrength(s)` — `s`: **number 0..1** | nil (nil restores) → true.
- `drawAscensionEye(k[, cx[, cy[, ew[, open]]]])` — `k`: **number 0..1**; `cx,cy`: numbers px (default screen center); `ew`: number px (default 240); `open`: **number 0..1** (default 1).
- `addDeliriumLine(tier, line)` — `tier`: **integer 1..4** (clamped to bucket count; vanilla 4); `line`: string | `{en=…}` → boolean.
- `setDeadLogActive(state)` — `state`: boolean | nil → true.
- `setDeadLogStrength(s)` — `s`: **number 0..1** (clamped) | nil.
- `pushDeadLog(text[, kind])` — `text`: string; `kind`: string tag (default `"voice"`) → boolean.

## 15. Platform adapter (Android slab)

Loaded only when `mods/android.lua` exists (never copied into desktop builds):
`listDirs(dir)` → array of strings; `pickFolder([hint])` → string|nil, err string;
`openFolder(dir)` mkdir+clipboard; `HostFS.pickFolder()` music convention;
two-finger drag ⇒ wheel; per-app IME focus + pause **KEYBOARD** button;
landscape native fullscreen + extra UIScale steps; storage re-probe on focus.

## 16. Overrides

`overrides/<module/path>.lua` returning a table replaces that module.
Statuses: `preloaded → applied | syntax error | runtime error | nil return`.
Already-loaded modules refused (Android) with a warning.

## 17. Worked examples

See repo `examples/` samples: *Void Singularity* (custom stripe, wallpaper, trail, cursor, toy + theme),
*Quantum Clicker* (material + app + process + secret command + save persistence),
*modview* (core GUI: input/draw chains — **always call the wrapped original**).
*ricer* (custom app with sliders, live RGB palette editor, and persistent save profiles).

## 18. Downsides

- `init` = register; `onReady`/`onLoad` = touch live objects.
- Terminal `fn` first param is **args**, not game — capture `game` as upvalue.
- `setGhostCount` is a floor; one global; last call wins.
- `toggleMod` needs restart for full effect.
- Mods run **unsandboxed** (`io`, `os`, `ffi`). Trust what you install.
- **Steam Competitive Guard:** Steamworks stays online for Rich Presence and overlay, while `Meta:submitScore`, `SteamService:submitScore` / `refreshBoard`, `SteamService:unlockAchievement` / `sweep`, and `Scoreboard.view` are refused (local records still save) whenever any mod, override, or loader shadow is active.
