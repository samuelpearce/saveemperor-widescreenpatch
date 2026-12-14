# Emperor: Rise of the Middle Kingdom - Widescreen & Resolution Patcher

A PowerShell script (`Patch-EmperorWidescreen.ps1`) for patching an unmodified copy of `Emperor.exe` to run at modern standard and widescreen resolutions.

I put this together so you can patch your own local copy of the game without anyone having to distribute modified binaries or game assets.

## How it works

1. **No binaries included:** This repository only contains the PowerShell script and documentation.
2. **Checks the file before touching it:** The script calculates and prints the SHA-256 hash of `Emperor.exe` (and checks the post-header CRC-32 for retail CD / Sold Out Software v1.0.1.0 builds), then verifies the expected original bytes and empty code cave before making any changes. If the file is unrecognised, already modified, or an unpatched v1.0.0.0 release, it stops without changing anything.
3. **Backs up the original first:** Before patching, it copies `Emperor.exe` to `Emperor.exe.bak` in the same folder and confirms the backup's SHA-256 matches the original.
4. **Always patches from the backup:** On every run, the script reads from the verified `Emperor.exe.bak` and writes the freshly patched executable back to `Emperor.exe`. That means you can switch resolutions as many times as you like without stacking patches on top of each other.
5. **Finds the game automatically:** It checks Windows Registry keys and standard install paths across all fixed drives for the **GOG**, **Sold Out Software**, and **original Sierra / Impressions CD** releases. If it cannot find `Emperor.exe`, it opens a standard Windows file picker so you can browse to it.

## Usage

Run the script from Windows PowerShell 5.1 or PowerShell 7+:

```powershell
# Interactive mode (auto-detects Emperor.exe and lets you pick a resolution)
powershell -ExecutionPolicy Bypass -File .\Patch-EmperorWidescreen.ps1
```

### Command-line examples

```powershell
# Auto-detect and patch for 1080p (also updates DATA\*.jpg, WONLobby.cfg, windowed mode, and High-DPI)
.\Patch-EmperorWidescreen.ps1 -Preset 1080p

# Patch a specific install path for 1440p
.\Patch-EmperorWidescreen.ps1 -ExePath "C:\GOG Games\Emperor - Rise of the Middle Kingdom\Emperor.exe" -Preset 1440p

# Patch for a custom resolution (e.g. 2880x1800)
.\Patch-EmperorWidescreen.ps1 -Width 2880 -Height 1800

# Restore the original Emperor.exe, WONLobby.cfg, and any backed-up DATA\*.jpg files
.\Patch-EmperorWidescreen.ps1 -Restore
```

**Important:** This patch replaces the game's built-in `1024 x 768` resolution option. Once patched, open Emperor and select **1024 x 768** under **Options -> Display Settings** to activate your chosen resolution.

## Supported resolutions

| Preset | Resolution | Notes |
| --- | --- | --- |
| `480p-4:3` | 640x480 | SD 4:3 (height is below 768px, so the sidebar clips at the bottom) |
| `480p` | 854x480 | Widescreen 16:9 (sidebar clips at the bottom) |
| `576p-4:3` | 768x576 | PAL 4:3 (sidebar clips at the bottom) |
| `576p` | 1024x576 | Widescreen 16:9 (sidebar clips at the bottom) |
| `720p` | 1280x720 | HD 16:9 (slight 48px sidebar clip at the bottom) |
| `768p` | 1366x768 | WXGA 16:9 (matches the native sidebar height) |
| `1360x768` | 1360x768 | WXGA |
| `800p` | 1280x800 | WXGA 16:10 |
| `900p-16:10` | 1440x900 | WXGA+ 16:10 |
| `900p` | 1600x900 | HD+ 16:9 |
| `1024p` | 1280x1024 | SXGA 5:4 |
| `1050p` | 1680x1050 | WSXGA+ 16:10 |
| `1080p` | 1920x1080 | Full HD 16:9 |
| `1152p` | 2048x1152 | QWXGA 16:9 |
| `1200p` | 1920x1200 | WUXGA 16:10 |
| `1080p-UW` | 2560x1080 | Ultrawide 21:9 |
| `1440p` | 2560x1440 | QHD 16:9 |
| `1440p-UW` | 3440x1440 | Ultrawide 21:9 |
| `1600p` | 2560x1600 | WQXGA 16:10 |
| `4K` | 3840x2160 | 4K UHD 16:9 |
| Custom | `-Width` x `-Height` | Any resolution between 640x480 and 7680x4320 |

For clarity, Emperor's right-hand sidebar artwork is hardcoded to 768px tall, so resolutions shorter than 768px (such as 480p, 576p, or 720p) will clip the bottom of the sidebar. Everything at 768px height and above displays cleanly.

## Supported editions

- **GOG English (v1.0.1.0):** Verified SHA-256 `6373328BFC5C4886D9ABC9544EB706E89E7D465B18176EA8205FE27AAEE53C0E`
- **Retail CD / Sold Out Software English (v1.0.1.0):** Requires the official v1.0.1.0 patch
- **Retail CD French, Italian, and Spanish (v1.0.1.0):** Requires the official v1.0.1.0 patch

## What the script changes

- **Executable (`Emperor.exe`):** Updates the `1024x768` display width/height, main menu viewport, top bar text and background alignment, city camera viewport render limit and tile multipliers, sidebar position and bottom buttons, and Empire Map button positions/hitboxes. It also injects x86 code into the unused code cave to extend the bottom border bar and fill top/sidebar UI gaps on wider screens.
- **Windowed mode fix:** Enabled by default on English editions (pass `-NoWindowFix` to skip it).
- **High-DPI scaling override (`HIGHDPIAWARE`):** Enabled by default (pass `-NoDpiFix` to skip it). Sets the per-executable Windows compatibility flag in `HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers` so Windows ignores desktop scaling (such as 150% or 250% on a 4K screen) for `Emperor.exe` only. This stops mouse clicks from being offset without changing your Windows desktop scaling, and `-Restore` removes the flag again.
- **Multiplayer lobby config (`WONLobby.cfg` and `_wonkver.pub`):** Enabled by default whenever `Emperor.exe` is patched (pass `-NoWonLobby` to skip it). Checks `WONLobby.cfg` against its original SHA-256 (`B27827B859DB53074EC89C37313D3DF9FBCEE69FE552E0DB09D10C306A186883`), backs it up to `WONLobby.cfg.bak`, replaces the three defunct `Emperor.m1/m2/m3.sierra.com:15106` directory server lines with `DirServer: saveemperor.samuel.me.uk:15106`, and writes the embedded `_wonkver.pub` public key into the game folder (`SHA-256: D033FD63F9457AE81242CAD7E40D71F9937B003603B259A099D83B57ADB105ED`). If `WONLobby.cfg` does not match the original hash, both files are left untouched. `-Restore` restores `WONLobby.cfg` from `WONLobby.cfg.bak` and removes/restores `_wonkver.pub`.
- **Menu and world map backgrounds (`DATA\*.jpg`):** Enabled by default whenever `Emperor.exe` is patched (pass `-NoResizeMenuImages` to skip it). Backs up the 15 original `DATA\*.jpg` files into `DATA\.emperor-original-backup\` (never overwriting existing backups), then generates updated versions locally using Windows `System.Drawing`:
  - The 11 menu, frontend, victory/defeat, and scoreboard screens (`1024x768`) are kept at 1:1 scale and centred so clickable buttons stay aligned. On `China_FE_MainMenu.jpg`, the red brocade pattern is tiled seamlessly around the centred artwork.
  - The 4 world maps (`China_MapOfChina01.jpg` to `04.jpg`, `848x746`) are kept at 1:1 scale in the top-left corner so city markers stay aligned, with a sampled patch of the map's own wave-patterned blue sea tiled across the extra space.
  - The `800x600` loading and splash screens (`China_Load1.jpg` to `China_Load5.jpg` and `China_editor_splash.jpg`) are left untouched so the initial Loading text still displays properly.

## Credits

The binary offsets and UI-extension approach draw on the community reverse-engineering work for *Emperor: Rise of the Middle Kingdom* by JackFuste, Mario (WSGF), and XJDHDR (`impressions-resolution-customiser`).
