<#
.SYNOPSIS
    Widescreen and custom resolution binary patcher for Emperor: Rise of the Middle Kingdom.

.DESCRIPTION
    Safely patches an unmodified Emperor.exe to support standard and widescreen resolutions
    (480p, 576p, 720p, 768p, 800p, 900p, 1024p, 1050p, 1080p, 1200p, 1440p, 1600p, Ultrawide, 4K,
    or any custom Width x Height) without distributing any game binaries.

    Safety guarantees:
      1. Computes and verifies the SHA-256 hash (and post-header CRC32 for retail CD v1.0.1.0 releases)
         plus pre-patch byte sanity checks before modifying anything.
      2. Creates an untouched backup (Emperor.exe.bak) before any modification.
      3. Always uses the verified backup (Emperor.exe.bak) as the source to generate the patched
         Emperor.exe at the original location, so you can re-patch to different resolutions cleanly.
      4. Automatically searches standard install locations and Windows Registry for the GOG,
         Sold Out Software, and original Sierra/Impressions releases, and prompts with a file
         browser dialog if not found.

    In-game note:
      This patch overrides the game's built-in 1024x768 display mode. After patching, launch the
      game and select 1024x768 in Options -> Display Settings.

.PARAMETER ExePath
    Optional path to Emperor.exe. If omitted, standard locations and registry keys are searched;
    if none are found, a file picker dialog is shown.

.PARAMETER Preset
    Optional resolution preset name (e.g. 480p, 576p, 720p, 1080p, 1200p, 1440p, 1600p, 4K, etc.).

.PARAMETER Width
    Custom resolution width in pixels (used together with -Height).

.PARAMETER Height
    Custom resolution height in pixels (used together with -Width).

.PARAMETER NoWindowFix
    Skip applying the windowed-mode fix (applied by default on supported English editions).

.PARAMETER NoDpiFix
    Skip setting the Windows High-DPI scaling override (HIGHDPIAWARE) for Emperor.exe.

.PARAMETER NoResizeMenuImages
    Skip backing up and updating the 15 DATA\*.jpg menu and world-map background images
    (updated automatically by default whenever Emperor.exe is patched).

.PARAMETER NoWonLobby
    Skip verifying, backing up, and updating WONLobby.cfg to saveemperor.samuel.me.uk:15106
    (updated automatically by default whenever Emperor.exe is patched and the original hash matches).

.PARAMETER Restore
    Restore the original Emperor.exe, WONLobby.cfg, and backed-up DATA\*.jpg images from backup,
    and remove the High-DPI registry override.

.EXAMPLE
    .\Patch-EmperorWidescreen.ps1
    Launches the interactive wizard (auto-detects Emperor.exe and prompts for resolution).

.EXAMPLE
    .\Patch-EmperorWidescreen.ps1 -Preset 1080p
    Auto-detects Emperor.exe, patches it for 1920x1080, updates DATA\*.jpg and WONLobby.cfg, and applies High-DPI/windowed fixes.

.EXAMPLE
    .\Patch-EmperorWidescreen.ps1 -ExePath "C:\GOG Games\Emperor - Rise of the Middle Kingdom\Emperor.exe" -Width 2560 -Height 1440

.EXAMPLE
    .\Patch-EmperorWidescreen.ps1 -Restore
    Restores Emperor.exe from Emperor.exe.bak.
#>

[CmdletBinding(DefaultParameterSetName = 'Interactive')]
param(
    [Parameter(Mandatory = $false)]
    [string]$ExePath,

    [Parameter(Mandatory = $false, ParameterSetName = 'Preset')]
    [string]$Preset,

    [Parameter(Mandatory = $true, ParameterSetName = 'Custom')]
    [ValidateRange(640, 7680)]
    [int]$Width,

    [Parameter(Mandatory = $true, ParameterSetName = 'Custom')]
    [ValidateRange(480, 4320)]
    [int]$Height,

    [Parameter(Mandatory = $false)]
    [switch]$NoWindowFix,

    [Parameter(Mandatory = $false)]
    [switch]$NoDpiFix,

    [Parameter(Mandatory = $false)]
    [switch]$NoResizeMenuImages,

    [Parameter(Mandatory = $false)]
    [switch]$NoWonLobby,

    [Parameter(Mandatory = $true, ParameterSetName = 'Restore')]
    [switch]$Restore
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

# ==============================================================================
# 1. Resolution Presets
# ==============================================================================
$ResolutionPresets = [ordered]@{
    '480p-4:3'  = @{ Label = '480p (SD 4:3)';              Width = 640;  Height = 480;  Note = 'Sub-768px height: sidebar clips at bottom' }
    '480p'      = @{ Label = '480p (Widescreen 16:9)';     Width = 854;  Height = 480;  Note = 'Sub-768px height: sidebar clips at bottom' }
    '576p-4:3'  = @{ Label = '576p (PAL 4:3)';             Width = 768;  Height = 576;  Note = 'Sub-768px height: sidebar clips at bottom' }
    '576p'      = @{ Label = '576p (Widescreen 16:9)';     Width = 1024; Height = 576;  Note = 'Sub-768px height: sidebar clips at bottom' }
    '720p'      = @{ Label = '720p (HD 16:9)';             Width = 1280; Height = 720;  Note = 'Sub-768px height: slight sidebar clip (48px)' }
    '768p'      = @{ Label = '768p (WXGA 16:9)';           Width = 1366; Height = 768;  Note = 'Exact native sidebar height' }
    '1360x768'  = @{ Label = '1360x768 (WXGA)';            Width = 1360; Height = 768;  Note = 'Exact native sidebar height' }
    '800p'      = @{ Label = '800p (WXGA 16:10)';          Width = 1280; Height = 800;  Note = 'Widescreen 16:10' }
    '900p-16:10'= @{ Label = '900p (WXGA+ 16:10)';         Width = 1440; Height = 900;  Note = 'Widescreen 16:10' }
    '900p'      = @{ Label = '900p (HD+ 16:9)';            Width = 1600; Height = 900;  Note = 'Widescreen 16:9' }
    '1024p'     = @{ Label = '1024p (SXGA 5:4)';           Width = 1280; Height = 1024; Note = 'Classic 5:4 monitor' }
    '1050p'     = @{ Label = '1050p (WSXGA+ 16:10)';       Width = 1680; Height = 1050; Note = 'Widescreen 16:10' }
    '1080p'     = @{ Label = '1080p (Full HD 16:9)';       Width = 1920; Height = 1080; Note = 'Recommended standard widescreen' }
    '1152p'     = @{ Label = '1152p (QWXGA 16:9)';         Width = 2048; Height = 1152; Note = 'Widescreen 16:9' }
    '1200p'     = @{ Label = '1200p (WUXGA 16:10)';        Width = 1920; Height = 1200; Note = 'Widescreen 16:10' }
    '1080p-UW'  = @{ Label = '1080p Ultrawide (21:9)';     Width = 2560; Height = 1080; Note = 'Ultrawide 21:9' }
    '1440p'     = @{ Label = '1440p (QHD 16:9)';           Width = 2560; Height = 1440; Note = 'High-res widescreen' }
    '1440p-UW'  = @{ Label = '1440p Ultrawide (21:9)';     Width = 3440; Height = 1440; Note = 'Ultrawide 21:9' }
    '1600p'     = @{ Label = '1600p (WQXGA 16:10)';        Width = 2560; Height = 1600; Note = 'High-res 16:10' }
    '4K'        = @{ Label = '4K UHD (2160p 16:9)';        Width = 3840; Height = 2160; Note = '4K widescreen' }
}

# ==============================================================================
# 2. Known Edition Hashes & Verified Patch Offset Tables
#    (Based on community WSGF / JackFuste / Mario / XJDHDR research, verified
#     against original GOG v1.0.1.0 Emperor.exe)
# ==============================================================================

# Known exact SHA-256 hashes of unmodified Emperor.exe binaries
$KnownSha256Editions = @{
    '6373328BFC5C4886D9ABC9544EB706E89E7D465B18176EA8205FE27AAEE53C0E' = 'GogEnglish'
}

# Known post-header (offset 0x1000..EOF) CRC32 values for official v1.0.1.0 releases
# (Handles retail CD & Sold Out Software v1.0.1.0 releases whose PE header/timestamp may vary)
$KnownCrc32Editions = @{
    '2708E569' = 'GogEnglish'   # GOG English v1.0.1.0 (signed installer, 4,809,081 bytes)
    '8BC98C83' = 'GogEnglish'   # GOG English v1.0.1.0 (unsigned)
    '71AF4E0E' = 'CdEnglish'
    'DBAF4FAD' = 'CdFrench'
    '725E219A' = 'CdItalian'
    '76D2185F' = 'CdSpanish'
}

# Known outdated v1.0.0.0 CRC32 values (give helpful guidance to install official v1.0.1.0 patch)
$OutdatedCrc32Editions = @{
    '15F426A8' = 'v1.0.0.0 English CD (unpatched)'
    '4CA5AFC6' = 'v1.0.0.0 French CD (unpatched)'
    'A2539999' = 'v1.0.0.0 Spanish CD (unpatched)'
    'AFA41A01' = 'v1.0.0.0 Italian CD (unpatched)'
}

$EditionOffsetTables = @{
    'GogEnglish' = @{
        DisplayName                         = 'GOG English (v1.0.1.0)'
        ResWidth                            = 0x12AA6D
        ResHeight                           = 0x12AA72
        MainMenuViewportWidth               = 0x12532A
        MainMenuViewportHeight              = 0x125342
        FixMoneyPopDateTextPosWidth         = 0x1B5C6A
        FixTopMenuBarBackgroundPosWidth     = 0x1BDF70
        ViewportWidth                       = 0x13BE8D
        ViewportHeightMult                  = 0x13BE98
        ViewportWidthMult                   = 0x13BE9A
        SidebarRenderLimitWidth             = 0x1B4E22
        FixSidebarCityMapRotateButton       = 0x13A5DA
        FixSidebarCityMapRotateIcon         = 0x13A6CA
        FixSidebarCityMapGoalsIcons         = 0x13AA0A
        FixSidebarCityMapGoalsButtons       = 0x13AA3A
        SidebarLeftEdgeStartWidth           = 0x1B4E2E
        UnknownWidth                        = 0x12AD53
        UnknownHeight                       = 0x12AD5D
        EmpireMapButtonInteraction          = 0x08917C
        EmpireMapButtonPosition             = 0x1B79E4
        DrawFunction1Address                = 0x007570
        DrawFunction2Address                = 0x012D60
        FixBottomBarInsertPoint             = 0x1BDF9C
        FixBottomBarFinalJumpDest           = 0x1BE038
        NewCodeForUiJumpLocation            = 0x13A7E3
        NewCodeForUiInsertionLocation       = 0x3A8060
        UiDrawContextConst                  = [uint32]0x01C42130
        OverwrittenEcxMemAddr               = [uint32]0x013F8E0C
        WindowFixOffset                     = 0x04C62E
    }
    'CdEnglish' = @{
        DisplayName                         = 'Retail CD / Sold Out Software English (v1.0.1.0)'
        ResWidth                            = 0x12B66D
        ResHeight                           = 0x12B672
        MainMenuViewportWidth               = 0x125F2A
        MainMenuViewportHeight              = 0x125F42
        FixMoneyPopDateTextPosWidth         = 0x1B686A
        FixTopMenuBarBackgroundPosWidth     = 0x1BEB70
        ViewportWidth                       = 0x13CA8D
        ViewportHeightMult                  = 0x13CA98
        ViewportWidthMult                   = 0x13CA9A
        SidebarRenderLimitWidth             = 0x1B5A22
        FixSidebarCityMapRotateButton       = 0x13B1DA
        FixSidebarCityMapRotateIcon         = 0x13B2CA
        FixSidebarCityMapGoalsIcons         = 0x13B60A
        FixSidebarCityMapGoalsButtons       = 0x13B63A
        SidebarLeftEdgeStartWidth           = 0x1B5A2E
        UnknownWidth                        = 0x12B953
        UnknownHeight                       = 0x12B95D
        EmpireMapButtonInteraction          = 0x089D7C
        EmpireMapButtonPosition             = 0x1B85E4
        DrawFunction1Address                = 0x008170
        DrawFunction2Address                = 0x013960
        FixBottomBarInsertPoint             = 0x1BEB9C
        FixBottomBarFinalJumpDest           = 0x1BEC38
        NewCodeForUiJumpLocation            = 0x13B3E3
        NewCodeForUiInsertionLocation       = 0x3A8C60
        UiDrawContextConst                  = [uint32]0x01C42130
        OverwrittenEcxMemAddr               = [uint32]0x013F8E0C
        WindowFixOffset                     = 0x04D22E
    }
    'CdFrench' = @{
        DisplayName                         = 'Retail CD French (v1.0.1.0)'
        ResWidth                            = 0x12B40D
        ResHeight                           = 0x12B412
        MainMenuViewportWidth               = 0x125B9A
        MainMenuViewportHeight              = 0x125BB2
        FixMoneyPopDateTextPosWidth         = 0x1B6E9A
        FixTopMenuBarBackgroundPosWidth     = 0x1BF1C0
        ViewportWidth                       = 0x13C80D
        ViewportHeightMult                  = 0x13C818
        ViewportWidthMult                   = 0x13C81A
        SidebarRenderLimitWidth             = 0x1B6052
        FixSidebarCityMapRotateButton       = 0x13AF7A
        FixSidebarCityMapRotateIcon         = 0x13B06A
        FixSidebarCityMapGoalsIcons         = 0x13B3AA
        FixSidebarCityMapGoalsButtons       = 0x13B3DA
        SidebarLeftEdgeStartWidth           = 0x1B605E
        UnknownWidth                        = 0x12B6F3
        UnknownHeight                       = 0x12B6FD
        EmpireMapButtonInteraction          = $null
        EmpireMapButtonPosition             = $null
        DrawFunction1Address                = 0x008170
        DrawFunction2Address                = 0x013A50
        FixBottomBarInsertPoint             = 0x1BF1EC
        FixBottomBarFinalJumpDest           = 0x1BF288
        NewCodeForUiJumpLocation            = 0x13B183
        NewCodeForUiInsertionLocation       = 0x3A9800
        UiDrawContextConst                  = [uint32]0x01C43960
        OverwrittenEcxMemAddr               = [uint32]0x013FA63C
        WindowFixOffset                     = $null
    }
    'CdItalian' = @{
        DisplayName                         = 'Retail CD Italian (v1.0.1.0)'
        ResWidth                            = 0x12B6DD
        ResHeight                           = 0x12B6E2
        MainMenuViewportWidth               = 0x125E7A
        MainMenuViewportHeight              = 0x125E92
        FixMoneyPopDateTextPosWidth         = 0x1B6FBA
        FixTopMenuBarBackgroundPosWidth     = 0x1BF2D0
        ViewportWidth                       = 0x13CADD
        ViewportHeightMult                  = 0x13CAE8
        ViewportWidthMult                   = 0x13CAEA
        SidebarRenderLimitWidth             = 0x1B6172
        FixSidebarCityMapRotateButton       = 0x13B24A
        FixSidebarCityMapRotateIcon         = 0x13B33A
        FixSidebarCityMapGoalsIcons         = 0x13B67A
        FixSidebarCityMapGoalsButtons       = 0x13B6AA
        SidebarLeftEdgeStartWidth           = 0x1B617E
        UnknownWidth                        = 0x12B9C3
        UnknownHeight                       = 0x12B9CD
        EmpireMapButtonInteraction          = $null
        EmpireMapButtonPosition             = $null
        DrawFunction1Address                = 0x008190
        DrawFunction2Address                = 0x0139E0
        FixBottomBarInsertPoint             = 0x1BF2FC
        FixBottomBarFinalJumpDest           = 0x1BF398
        NewCodeForUiJumpLocation            = 0x13B453
        NewCodeForUiInsertionLocation       = 0x3A96B0
        UiDrawContextConst                  = [uint32]0x01C43920
        OverwrittenEcxMemAddr               = [uint32]0x013FA5FC
        WindowFixOffset                     = $null
    }
    'CdSpanish' = @{
        DisplayName                         = 'Retail CD Spanish (v1.0.1.0)'
        ResWidth                            = 0x12B79D
        ResHeight                           = 0x12B7A2
        MainMenuViewportWidth               = 0x125E9A
        MainMenuViewportHeight              = 0x125EB2
        FixMoneyPopDateTextPosWidth         = 0x1B706A
        FixTopMenuBarBackgroundPosWidth     = 0x1BF380
        ViewportWidth                       = 0x13CB9D
        ViewportHeightMult                  = 0x13CBA8
        ViewportWidthMult                   = 0x13CBAA
        SidebarRenderLimitWidth             = 0x1B6222
        FixSidebarCityMapRotateButton       = 0x13B30A
        FixSidebarCityMapRotateIcon         = 0x13B3FA
        FixSidebarCityMapGoalsIcons         = 0x13B73A
        FixSidebarCityMapGoalsButtons       = 0x13B76A
        SidebarLeftEdgeStartWidth           = 0x1B622E
        UnknownWidth                        = 0x12BA83
        UnknownHeight                       = 0x12BA8D
        EmpireMapButtonInteraction          = $null
        EmpireMapButtonPosition             = $null
        DrawFunction1Address                = 0x008190
        DrawFunction2Address                = 0x0139F0
        FixBottomBarInsertPoint             = 0x1BF3AC
        FixBottomBarFinalJumpDest           = 0x1BF448
        NewCodeForUiJumpLocation            = 0x13B513
        NewCodeForUiInsertionLocation       = 0x3A9740
        UiDrawContextConst                  = [uint32]0x01C43900
        OverwrittenEcxMemAddr               = [uint32]0x013FA5DC
        WindowFixOffset                     = $null
    }
}

# ==============================================================================
# 3. Helper Functions: Hashing, Binary Inspection, Auto-Discovery, File Picker
# ==============================================================================

function Get-FileSha256 {
    param([Parameter(Mandatory = $true)][string]$Path)
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}

function Get-PostHeaderCrc32 {
    <#
    .SYNOPSIS
        Computes standard IEEE 802.3 CRC-32 over bytes starting at offset 0x1000.
        Uses compiled inline C# for fast millisecond execution on ~4.8 MB files.
    #>
    param([Parameter(Mandatory = $true)][byte[]]$Bytes)

    if (-not ('EmperorCrc32Helper' -as [type])) {
        Add-Type -TypeDefinition @'
using System;
public static class EmperorCrc32Helper {
    private static readonly uint[] Table = BuildTable();
    private static uint[] BuildTable() {
        uint[] t = new uint[256];
        for (uint i = 0; i < 256; i++) {
            uint c = i;
            for (int j = 0; j < 8; j++) {
                c = ((c & 1) != 0) ? (0xEDB88320u ^ (c >> 1)) : (c >> 1);
            }
            t[i] = c;
        }
        return t;
    }
    public static uint ComputeFromOffset(byte[] data, int startOffset) {
        if (data == null || data.Length <= startOffset) return 0;
        uint crc = 0xFFFFFFFFu;
        for (int i = startOffset; i < data.Length; i++) {
            crc = Table[(crc ^ data[i]) & 0xFF] ^ (crc >> 8);
        }
        return crc ^ 0xFFFFFFFFu;
    }
}
'@
    }
    return [EmperorCrc32Helper]::ComputeFromOffset($Bytes, 0x1000)
}

function Write-UInt16LE {
    param([byte[]]$Buffer, [int]$Offset, [uint16]$Value)
    $b = [BitConverter]::GetBytes($Value)
    $Buffer[$Offset]     = $b[0]
    $Buffer[$Offset + 1] = $b[1]
}

function Write-Int32LE {
    param([byte[]]$Buffer, [int]$Offset, [int]$Value)
    $b = [BitConverter]::GetBytes($Value)
    for ($i = 0; $i -lt 4; $i++) {
        $Buffer[$Offset + $i] = $b[$i]
    }
}

function Write-UInt32LE {
    param([byte[]]$Buffer, [int]$Offset, [uint32]$Value)
    $b = [BitConverter]::GetBytes($Value)
    for ($i = 0; $i -lt 4; $i++) {
        $Buffer[$Offset + $i] = $b[$i]
    }
}

function Write-BytesAt {
    param([byte[]]$Buffer, [int]$Offset, [byte[]]$Data)
    [Buffer]::BlockCopy($Data, 0, $Buffer, $Offset, $Data.Length)
}

function Identify-EmperorBinary {
    param([Parameter(Mandatory = $true)][string]$Path)

    $sha256 = Get-FileSha256 -Path $Path
    $bytes  = [System.IO.File]::ReadAllBytes($Path)
    $crc32  = Get-PostHeaderCrc32 -Bytes $bytes
    $crcHex = $crc32.ToString('X8')

    $editionKey = $null
    $matchMethod = $null

    if ($KnownSha256Editions.ContainsKey($sha256)) {
        $editionKey  = $KnownSha256Editions[$sha256]
        $matchMethod = 'SHA-256 (exact)'
    }
    elseif ($KnownCrc32Editions.ContainsKey($crcHex)) {
        $editionKey  = $KnownCrc32Editions[$crcHex]
        $matchMethod = "Post-header CRC32 (0x$crcHex) + SHA-256 logged"
    }
    elseif ($OutdatedCrc32Editions.ContainsKey($crcHex)) {
        return [PSCustomObject]@{
            IsSupported = $false
            IsOutdated  = $true
            EditionKey  = $null
            DisplayName = $OutdatedCrc32Editions[$crcHex]
            Sha256      = $sha256
            Crc32       = "0x$crcHex"
            FileSize    = $bytes.Length
            MatchMethod = 'Outdated v1.0.0.0'
            Reason      = "Detected $($OutdatedCrc32Editions[$crcHex]). Please install the official v1.0.1.0 patch first."
        }
    }
    else {
        return [PSCustomObject]@{
            IsSupported = $false
            IsOutdated  = $false
            EditionKey  = $null
            DisplayName = 'Unrecognized'
            Sha256      = $sha256
            Crc32       = ('0x{0:X8}' -f $crc32)
            FileSize    = $bytes.Length
            MatchMethod = 'None'
            Reason      = "SHA-256 ($sha256) and CRC32 (0x$($crc32.ToString('X8'))) do not match a known unmodified Emperor v1.0.1.0 executable."
        }
    }

    # Pre-patch byte sanity check: verify expected original 1024 / 768 / 798 values & zero code cave
    $tbl = $EditionOffsetTables[$editionKey]
    $checks = @(
        @{ Name = 'ResWidth';                  Off = $tbl.ResWidth;                        Expected = [uint16]1024 }
        @{ Name = 'ResHeight';                 Off = $tbl.ResHeight;                       Expected = [uint16]768  }
        @{ Name = 'MainMenuViewportWidth';     Off = $tbl.MainMenuViewportWidth;           Expected = [uint16]1024 }
        @{ Name = 'MainMenuViewportHeight';    Off = $tbl.MainMenuViewportHeight;          Expected = [uint16]768  }
        @{ Name = 'ViewportWidth';             Off = $tbl.ViewportWidth;                   Expected = [uint16]1024 }
        @{ Name = 'SidebarLeftEdgeStartWidth'; Off = $tbl.SidebarLeftEdgeStartWidth;       Expected = [uint16]798  }
    )

    foreach ($chk in $checks) {
        if ($chk.Off + 2 -gt $bytes.Length) {
            return [PSCustomObject]@{
                IsSupported = $false; IsOutdated = $false; EditionKey = $null; DisplayName = 'Truncated'
                Sha256 = $sha256; Crc32 = ('0x{0:X8}' -f $crc32); FileSize = $bytes.Length
                MatchMethod = $matchMethod
                Reason = "File is smaller than expected offset for $($chk.Name) (0x$($chk.Off.ToString('X')))."
            }
        }
        $actual = [BitConverter]::ToUInt16($bytes, $chk.Off)
        if ($actual -ne $chk.Expected) {
            return [PSCustomObject]@{
                IsSupported = $false; IsOutdated = $false; EditionKey = $null; DisplayName = 'Byte mismatch'
                Sha256 = $sha256; Crc32 = ('0x{0:X8}' -f $crc32); FileSize = $bytes.Length
                MatchMethod = $matchMethod
                Reason = "Sanity check failed at $($chk.Name) (0x$($chk.Off.ToString('X'))): expected $($chk.Expected), found $actual."
            }
        }
    }

    # Verify code cave at NewCodeForUiInsertionLocation is empty (all 0x00)
    $caveStart = $tbl.NewCodeForUiInsertionLocation
    for ($i = 0; $i -lt 196; $i++) {
        if ($bytes[$caveStart + $i] -ne 0x00) {
            return [PSCustomObject]@{
                IsSupported = $false; IsOutdated = $false; EditionKey = $null; DisplayName = 'Code cave occupied'
                Sha256 = $sha256; Crc32 = ('0x{0:X8}' -f $crc32); FileSize = $bytes.Length
                MatchMethod = $matchMethod
                Reason = "Code cave at 0x$($caveStart.ToString('X')) is not empty (file may already be patched)."
            }
        }
    }

    return [PSCustomObject]@{
        IsSupported = $true
        IsOutdated  = $false
        EditionKey  = $editionKey
        DisplayName = $tbl.DisplayName
        Sha256      = $sha256
        Crc32       = ('0x{0:X8}' -f $crc32)
        FileSize    = $bytes.Length
        MatchMethod = $matchMethod
        Reason      = 'Verified unmodified binary.'
    }
}

function Find-EmperorInstallations {
    <#
    .SYNOPSIS
        Searches Windows Registry and standard default installation directories across all fixed
        drives for GOG, Sold Out Software, and original Sierra/Impressions releases.
    #>
    $found = New-Object System.Collections.Generic.List[string]
    $seen  = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    $addCandidate = {
        param([string]$CandidatePath)
        if ([string]::IsNullOrWhiteSpace($CandidatePath)) { return }
        $p = $CandidatePath.Trim().Trim('"')
        if (Test-Path -LiteralPath $p -PathType Container) {
            $p = Join-Path $p 'Emperor.exe'
        }
        if (Test-Path -LiteralPath $p -PathType Leaf) {
            $full = (Resolve-Path -LiteralPath $p).Path
            if ($seen.Add($full)) {
                $found.Add($full)
            }
        }
    }

    # 1. Windows Registry checks (GOG, Sierra, Sold Out Software, App Paths, Uninstall)
    $regChecks = @(
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\1598055675';          Props = @('exe', 'path') }
        @{ Path = 'HKLM:\SOFTWARE\GOG.com\Games\1598055675';                      Props = @('exe', 'path') }
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Sierra On-Line\Emperor';            Props = @('App Path', 'InstallPath', 'Directory', 'Path') }
        @{ Path = 'HKLM:\SOFTWARE\Sierra On-Line\Emperor';                        Props = @('App Path', 'InstallPath', 'Directory', 'Path') }
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Sierra\Emperor';                    Props = @('App Path', 'InstallPath', 'Directory', 'Path') }
        @{ Path = 'HKLM:\SOFTWARE\Sierra\Emperor';                                Props = @('App Path', 'InstallPath', 'Directory', 'Path') }
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\Impressions Games\Emperor';         Props = @('App Path', 'InstallPath', 'Directory', 'Path') }
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\Emperor.exe'; Props = @('(default)', 'Path') }
    )

    foreach ($rc in $regChecks) {
        if (Test-Path $rc.Path) {
            try {
                $item = Get-ItemProperty -Path $rc.Path -ErrorAction SilentlyContinue
                foreach ($prop in $rc.Props) {
                    if ($null -ne $item.$prop) {
                        & $addCandidate ([string]$item.$prop)
                    }
                }
            } catch { }
        }
    }

    # Uninstall registry keys matching Emperor
    $uninstallRoots = @(
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($root in $uninstallRoots) {
        try {
            Get-ItemProperty -Path $root -ErrorAction SilentlyContinue |
                Where-Object { ($_.PSObject.Properties['DisplayName']) -and ($_.DisplayName -match 'Emperor.*Middle Kingdom|EmperorRotMK') } |
                ForEach-Object {
                    if ($_.PSObject.Properties['InstallLocation']) { & $addCandidate $_.InstallLocation }
                    if ($_.PSObject.Properties['DisplayIcon']) {
                        $iconPath = ($_.DisplayIcon -split ',')[0]
                        if ($iconPath -match 'Emperor\.exe$') { & $addCandidate $iconPath }
                    }
                }
        } catch { }
    }

    # 2. Standard default directories across all fixed drives (GOG, Sold Out Software, Original CD)
    $relativeDirs = @(
        # GOG Galaxy & GOG Offline Installer defaults
        'GOG Games\Emperor - Rise of the Middle Kingdom'
        'Program Files (x86)\GOG Galaxy\Games\Emperor - Rise of the Middle Kingdom'
        'Program Files\GOG Galaxy\Games\Emperor - Rise of the Middle Kingdom'
        'Games\GOG\Emperor - Rise of the Middle Kingdom'
        'Games\Emperor - Rise of the Middle Kingdom'

        # Original Sierra / Impressions CD defaults
        'Sierra\EmperorRotMK'
        'Sierra\Emperor'
        'Sierra\Emperor - Rise of the Middle Kingdom'
        'Program Files (x86)\Sierra\EmperorRotMK'
        'Program Files (x86)\Sierra\Emperor'
        'Program Files (x86)\Sierra\Emperor - Rise of the Middle Kingdom'
        'Program Files\Sierra\EmperorRotMK'
        'Program Files\Sierra\Emperor'
        'Program Files\Sierra\Emperor - Rise of the Middle Kingdom'
        'Program Files (x86)\Impressions Games\Emperor'
        'Program Files (x86)\Impressions Games\Emperor - Rise of the Middle Kingdom'
        'Program Files\Impressions Games\Emperor'

        # Sold Out Software budget release defaults
        'Program Files (x86)\Sold Out Software\Emperor'
        'Program Files (x86)\Sold Out Software\EmperorRotMK'
        'Program Files (x86)\Sold Out Software\Emperor - Rise of the Middle Kingdom'
        'Program Files\Sold Out Software\Emperor'
        'Program Files\Sold Out Software\EmperorRotMK'
        'Program Files\Sold Out Software\Emperor - Rise of the Middle Kingdom'
        'Sold Out Software\Emperor'
        'Sold Out Software\EmperorRotMK'
        'EmperorRotMK'
        'Emperor'
    )

    $drives = [System.IO.DriveInfo]::GetDrives() |
        Where-Object { $_.DriveType -eq [System.IO.DriveType]::Fixed -and $_.IsReady } |
        Select-Object -ExpandProperty RootDirectory

    foreach ($drive in $drives) {
        foreach ($rel in $relativeDirs) {
            & $addCandidate (Join-Path $drive.FullName $rel)
        }
    }

    # Also check alongside the script directory (convenient if placed in/next to game folder)
    if ($PSScriptRoot) {
        & $addCandidate $PSScriptRoot
        & $addCandidate (Join-Path $PSScriptRoot 'Emperor - Rise of the Middle Kingdom')
    }

    return $found.ToArray()
}

function Prompt-ForEmperorExe {
    <#
    .SYNOPSIS
        Prompts the user to browse for Emperor.exe using a Windows OpenFileDialog,
        falling back to a console path prompt if GUI is unavailable.
    #>
    Write-Host ''
    Write-Host 'Emperor.exe was not found in standard installation locations.' -ForegroundColor Yellow
    Write-Host 'Please select your Emperor.exe file...' -ForegroundColor Cyan

    try {
        Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
        $dialog = New-Object System.Windows.Forms.OpenFileDialog
        $dialog.Title  = 'Select Emperor.exe (Emperor: Rise of the Middle Kingdom)'
        $dialog.Filter = 'Emperor Executable (Emperor.exe)|Emperor.exe|Executable Files (*.exe)|*.exe|All Files (*.*)|*.*'
        $dialog.CheckFileExists = $true
        $dialog.Multiselect     = $false

        # Bring dialog to front using a topmost owner form
        $owner = New-Object System.Windows.Forms.Form
        $owner.TopMost = $true
        $result = $dialog.ShowDialog($owner)
        $owner.Dispose()

        if ($result -eq [System.Windows.Forms.DialogResult]::OK -and (Test-Path -LiteralPath $dialog.FileName -PathType Leaf)) {
            return (Resolve-Path -LiteralPath $dialog.FileName).Path
        }
        return $null
    }
    catch {
        # Headless / non-GUI fallback
        while ($true) {
            $inputPath = Read-Host 'Enter the full path to Emperor.exe (or press Enter to cancel)'
            if ([string]::IsNullOrWhiteSpace($inputPath)) { return $null }
            $cleaned = $inputPath.Trim().Trim('"')
            if (Test-Path -LiteralPath $cleaned -PathType Container) {
                $cleaned = Join-Path $cleaned 'Emperor.exe'
            }
            if (Test-Path -LiteralPath $cleaned -PathType Leaf) {
                return (Resolve-Path -LiteralPath $cleaned).Path
            }
            Write-Host "File not found: $cleaned" -ForegroundColor Red
        }
    }
}

# ==============================================================================
# 4. Binary Patching Engine (Assembly Templates + Offset Patching)
# ==============================================================================

function New-BottomBarAssemblyTemplate {
    param([uint32]$UiDrawContextConst)
    [byte[]]$code = @(
        0x53,                               # 0:  push ebx (preserve callee-saved EBX)
        0xBB, 0x00, 0x00, 0x00, 0x00,       # 1:  mov ebx, <viewportWidth>     [2..5]
        0x81, 0xEB, 0x1E, 0x03, 0x00, 0x00, # 6:  sub ebx, 798 (0x31E)
        0xB9, 0x00, 0x00, 0x00, 0x00,       # 12: mov ecx, <UiDrawContextConst>[13..16]
        0x6A, 0x00,                         # 17: push 0
        0x6A, 0x00,                         # 19: push 0
        0x6A, 0x00,                         # 21: push 0
        0x68, 0x00, 0x00, 0x00, 0x00,       # 23: push <bottomBarY>            [24..27]
        0x53,                               # 28: push ebx
        0x68, 0xD6, 0x02, 0x00, 0x00,       # 29: push 0x2D6 (bottom border bar)
        0xE8, 0x00, 0x00, 0x00, 0x00,       # 34: call <DrawFunction1>         [35..38]
        0x50,                               # 39: push eax
        0xE8, 0x00, 0x00, 0x00, 0x00,       # 40: call <DrawFunction2>         [41..44]
        0x83, 0xC4, 0x18,                   # 45: add esp, 0x18
        0x83, 0xFB, 0x00,                   # 48: cmp ebx, 0
        0x7F, 0xD1,                         # 51: jg -47 (-> offset 6)
        0x5B,                               # 53: pop ebx
        0xEB, 0x00                          # 54: jmp <FinalJumpDest>          [55]
    )
    Write-UInt32LE -Buffer $code -Offset 13 -Value $UiDrawContextConst
    return ,$code
}

function New-UiFillerAssemblyTemplate {
    param(
        [uint32]$UiDrawContextConst,
        [uint32]$OverwrittenEcxMemAddr
    )
    # Uses callee-saved EDI for Y and EBX for X (both preserved via push/pop) so
    # no hardcoded global scratch address is touched across any game edition.
    [byte[]]$code = @(
        # Prologue
        0x53,                               # 0:   push ebx
        0x57,                               # 1:   push edi

        # Top/bottom menubar gap filler (tile 0x27E, 798x39)
        0xBF, 0x00, 0x00, 0x00, 0x00,       # 2:   mov edi, <menubarStartY>    [3..6]
        0xBB, 0x00, 0x00, 0x00, 0x00,       # 7:   mov ebx, <viewportWidth>    [8..11]
        0x81, 0xEB, 0x1E, 0x03, 0x00, 0x00, # 12:  sub ebx, 798
        0xB9, 0x00, 0x00, 0x00, 0x00,       # 18:  mov ecx, <UiDrawContext>    [19..22]
        0x6A, 0x00,                         # 23:  push 0
        0x6A, 0x00,                         # 25:  push 0
        0x6A, 0x00,                         # 27:  push 0
        0x57,                               # 29:  push edi
        0x53,                               # 30:  push ebx
        0x68, 0x7E, 0x02, 0x00, 0x00,       # 31:  push 0x27E (menubar tile)
        0xE8, 0x00, 0x00, 0x00, 0x00,       # 36:  call <DrawFunction1>        [37..40]
        0x50,                               # 41:  push eax
        0xE8, 0x00, 0x00, 0x00, 0x00,       # 42:  call <DrawFunction2>        [43..46]
        0x83, 0xC4, 0x18,                   # 47:  add esp, 0x18
        0x81, 0xFF, 0x00, 0x00, 0x00, 0x00, # 50:  cmp edi, <menubarStopY>     [52..55]
        0x7C, 0x1F,                         # 56:  jl +31 (-> 89: top bar check)
        0x83, 0xFB, 0x00,                   # 58:  cmp ebx, 0
        0x7F, 0xCD,                         # 61:  jg -51 (-> 12: next X)
        0x81, 0xFF, 0x00, 0x00, 0x00, 0x00, # 63:  cmp edi, <menubarStopY>     [65..68]
        0x74, 0x16,                         # 69:  je +22 (-> 93: switch to y=0)
        0x83, 0xEF, 0x17,                   # 71:  sub edi, 23
        0x81, 0xFF, 0x00, 0x00, 0x00, 0x00, # 74:  cmp edi, <menubarStopY>     [76..79]
        0x7D, 0xB5,                         # 80:  jge -75 (-> 7: next row)
        0xBF, 0x00, 0x00, 0x00, 0x00,       # 82:  mov edi, <menubarStopY>     [83..86] (clamp final row)
        0xEB, 0xAE,                         # 87:  jmp -82 (-> 7: next row)
        0x85, 0xFF,                         # 89:  test edi, edi
        0x74, 0x04,                         # 91:  je +4 (-> 97: top bar X check)
        0x33, 0xFF,                         # 93:  xor edi, edi
        0xEB, 0xA6,                         # 95:  jmp -90 (-> 7: top bar row)
        0x81, 0xFB, 0x1E, 0x03, 0x00, 0x00, # 97:  cmp ebx, 798
        0x7D, 0xA3,                         # 103: jge -93 (-> 12: next top X)

        # Right/bottom sidebar filler (tile 0x274, 226x310)
        0xBF, 0xCA, 0x01, 0x00, 0x00,       # 105: mov edi, 458 (0x1CA)
        0xBB, 0x00, 0x00, 0x00, 0x00,       # 110: mov ebx, <viewportWidth>    [111..114]
        0x81, 0xC7, 0x36, 0x01, 0x00, 0x00, # 115: add edi, 310 (0x136)
        0x81, 0xFB, 0x00, 0x00, 0x00, 0x00, # 121: cmp ebx, <ResWidth>         [123..126]
        0x7D, 0x32,                         # 127: jge +50 (-> 179: epilogue)
        0xB9, 0x00, 0x00, 0x00, 0x00,       # 129: mov ecx, <UiDrawContext>    [130..133]
        0x6A, 0x00,                         # 134: push 0
        0x6A, 0x00,                         # 136: push 0
        0x6A, 0x00,                         # 138: push 0
        0x57,                               # 140: push edi
        0x53,                               # 141: push ebx
        0x68, 0x74, 0x02, 0x00, 0x00,       # 142: push 0x274 (sidebar filler)
        0xE8, 0x00, 0x00, 0x00, 0x00,       # 147: call <DrawFunction1>        [148..151]
        0x50,                               # 152: push eax
        0xE8, 0x00, 0x00, 0x00, 0x00,       # 153: call <DrawFunction2>        [154..157]
        0x83, 0xC4, 0x18,                   # 158: add esp, 0x18
        0x81, 0xFF, 0x00, 0x00, 0x00, 0x00, # 161: cmp edi, <ResHeight - 310>  [163..166]
        0x7C, 0xCA,                         # 167: jl -54 (-> 115: next Y)
        0x81, 0xC3, 0xE2, 0x00, 0x00, 0x00, # 169: add ebx, 226 (0xE2)
        0x33, 0xFF,                         # 175: xor edi, edi
        0xEB, 0xC6,                         # 177: jmp -58 (-> 121: check X)

        # Epilogue: restore callee-saved registers, overwritten instruction, and jump back
        0x5F,                               # 179: pop edi
        0x5B,                               # 180: pop ebx
        0x8B, 0x0D, 0x00, 0x00, 0x00, 0x00, # 181: mov ecx, [<OverwrittenEcx>] [183..186]
        0xE9, 0x00, 0x00, 0x00, 0x00        # 187: jmp <ReturnAddr>            [188..191]
    )
    Write-UInt32LE -Buffer $code -Offset 19  -Value $UiDrawContextConst
    Write-UInt32LE -Buffer $code -Offset 130 -Value $UiDrawContextConst
    Write-UInt32LE -Buffer $code -Offset 183 -Value $OverwrittenEcxMemAddr
    return ,$code
}

function Update-PeCodeSectionRawSize {
    <#
    .SYNOPSIS
        Ensures the PE .text section's SizeOfRawData covers the injected code cave
        (up to FileAlignment), so strict PE loaders / Wine / Proton map the cave
        rather than zero-filling past an unaligned SizeOfRawData (e.g. GOG 0x3A7C26).
    #>
    param(
        [byte[]]$ExeBytes,
        [int]$CaveEndOffset
    )
    if ($ExeBytes.Length -lt 0x40) { return }
    $peOff = [BitConverter]::ToInt32($ExeBytes, 0x3C)
    if ($peOff -le 0 -or ($peOff + 24) -gt $ExeBytes.Length) { return }
    if ($ExeBytes[$peOff] -ne 0x50 -or $ExeBytes[$peOff + 1] -ne 0x45) { return }

    $numSections = [BitConverter]::ToUInt16($ExeBytes, $peOff + 6)
    $optSize     = [BitConverter]::ToUInt16($ExeBytes, $peOff + 20)
    $fileAlign   = [BitConverter]::ToUInt32($ExeBytes, $peOff + 24 + 36)
    if ($fileAlign -eq 0) { return }

    $secTableOff = $peOff + 24 + $optSize
    for ($i = 0; $i -lt $numSections; $i++) {
        $sOff = $secTableOff + ($i * 40)
        if (($sOff + 40) -gt $ExeBytes.Length) { break }
        $rawSize = [BitConverter]::ToUInt32($ExeBytes, $sOff + 16)
        $rawPtr  = [BitConverter]::ToUInt32($ExeBytes, $sOff + 20)
        $alignedEnd = $rawPtr + ([uint32][Math]::Ceiling($rawSize / [double]$fileAlign) * $fileAlign)
        if ($CaveEndOffset -gt ($rawPtr + $rawSize) -and $CaveEndOffset -le $alignedEnd) {
            $neededRaw = [uint32]($CaveEndOffset - $rawPtr)
            $newRawSize = [uint32]([Math]::Ceiling($neededRaw / [double]$fileAlign) * $fileAlign)
            if ($newRawSize -gt $rawSize -and ($rawPtr + $newRawSize) -le $ExeBytes.Length) {
                Write-UInt32LE -Buffer $ExeBytes -Offset ($sOff + 16) -Value $newRawSize
            }
            break
        }
    }
}

function Apply-EmperorResolutionPatch {
    param(
        [Parameter(Mandatory = $true)][byte[]]$ExeBytes,
        [Parameter(Mandatory = $true)][string]$EditionKey,
        [Parameter(Mandatory = $true)][uint16]$ResWidth,
        [Parameter(Mandatory = $true)][uint16]$ResHeight,
        [Parameter(Mandatory = $true)][bool]$ApplyWindowFix
    )

    $tbl = $EditionOffsetTables[$EditionKey]

    # 1. Core resolution & UI width/height constants (overrides the 1024x768 slot)
    Write-UInt16LE $ExeBytes $tbl.ResWidth                        $ResWidth
    Write-UInt16LE $ExeBytes $tbl.ResHeight                       $ResHeight
    Write-UInt16LE $ExeBytes $tbl.MainMenuViewportWidth           $ResWidth
    Write-UInt16LE $ExeBytes $tbl.MainMenuViewportHeight          $ResHeight
    Write-UInt16LE $ExeBytes $tbl.FixMoneyPopDateTextPosWidth     $ResWidth
    Write-UInt16LE $ExeBytes $tbl.FixTopMenuBarBackgroundPosWidth $ResWidth
    Write-UInt16LE $ExeBytes $tbl.ViewportWidth                   $ResWidth
    Write-UInt16LE $ExeBytes $tbl.SidebarRenderLimitWidth         $ResWidth
    Write-UInt16LE $ExeBytes $tbl.FixSidebarCityMapRotateButton   $ResWidth
    Write-UInt16LE $ExeBytes $tbl.FixSidebarCityMapRotateIcon     $ResWidth
    Write-UInt16LE $ExeBytes $tbl.FixSidebarCityMapGoalsIcons     $ResWidth
    Write-UInt16LE $ExeBytes $tbl.FixSidebarCityMapGoalsButtons   $ResWidth
    Write-UInt16LE $ExeBytes $tbl.UnknownWidth                    $ResWidth
    Write-UInt16LE $ExeBytes $tbl.UnknownHeight                   $ResHeight

    # Empire map buttons (verified on GOG & CD English)
    if ($null -ne $tbl.EmpireMapButtonInteraction -and [BitConverter]::ToUInt16($ExeBytes, $tbl.EmpireMapButtonInteraction) -eq 1024) {
        Write-UInt16LE $ExeBytes $tbl.EmpireMapButtonInteraction $ResWidth
    }
    if ($null -ne $tbl.EmpireMapButtonPosition -and [BitConverter]::ToUInt16($ExeBytes, $tbl.EmpireMapButtonPosition) -eq 1024) {
        Write-UInt16LE $ExeBytes $tbl.EmpireMapButtonPosition $ResWidth
    }

    # 2. City camera viewport multipliers (signed 8-bit max 127)
    #    Height = (HeightMult - 1) * 20   |  Top menubar = 40px
    #    Width  =  WidthMult * 80 - 2     |  Sidebar     = 222px effective
    [byte]$resHeightMult = if ($ResHeight -ge 2560) { 127 } else { [byte][Math]::Max(1, [Math]::Floor((($ResHeight - 40) / 20.0) + 1)) }
    [byte]$resWidthMult  = if ($ResWidth -ge 10380) { 127 } else { [byte][Math]::Max(1, [Math]::Floor(($ResWidth - 222 + 2) / 80.0)) }

    $ExeBytes[$tbl.ViewportHeightMult] = $resHeightMult
    $ExeBytes[$tbl.ViewportWidthMult]  = $resWidthMult

    [uint16]$viewportWidth            = [uint16](($resWidthMult * 80) - 2)
    [uint16]$viewportAndMenubarHeight = [uint16]((($resHeightMult - 1) * 20) + 40)

    # Sidebar left edge aligns flush against the right edge of the city viewport
    Write-UInt16LE $ExeBytes $tbl.SidebarLeftEdgeStartWidth $viewportWidth

    # 3. Bottom border bar extension assembly patch
    #    Clamp Y to ResHeight - 8 so the 8px bottom border bar (0x2D6) stays on-screen when
    #    viewportAndMenubarHeight == ResHeight (e.g. 720p, 900p, 1080p, 1440p, 4K).
    $bottomBarCode = New-BottomBarAssemblyTemplate -UiDrawContextConst $tbl.UiDrawContextConst
    $bbBase = $tbl.FixBottomBarInsertPoint
    [uint16]$bottomBarY = [uint16][Math]::Min([int]$viewportAndMenubarHeight, [int]$ResHeight - 8)

    Write-UInt16LE $bottomBarCode 2  $viewportWidth
    Write-UInt16LE $bottomBarCode 24 $bottomBarY
    Write-Int32LE  $bottomBarCode 35 ($tbl.DrawFunction1Address - ($bbBase + 39))
    Write-Int32LE  $bottomBarCode 41 ($tbl.DrawFunction2Address - ($bbBase + 45))
    $bottomBarCode[55] = [byte]($tbl.FixBottomBarFinalJumpDest - ($bbBase + $bottomBarCode.Length))

    Write-BytesAt $ExeBytes $bbBase $bottomBarCode

    # 4. Menubar & sidebar gap-filler assembly patch (code cave injection)
    $uiJumpLoc = $tbl.NewCodeForUiJumpLocation
    $uiCaveLoc = $tbl.NewCodeForUiInsertionLocation

    $ExeBytes[$uiJumpLoc] = 0xE9
    Write-Int32LE $ExeBytes ($uiJumpLoc + 1) ($uiCaveLoc - ($uiJumpLoc + 5))
    $ExeBytes[$uiJumpLoc + 5] = 0x90

    $uiCode = New-UiFillerAssemblyTemplate `
        -UiDrawContextConst $tbl.UiDrawContextConst `
        -OverwrittenEcxMemAddr $tbl.OverwrittenEcxMemAddr

    # Only draw bottom menubar filler rows when there is an actual gap >= 39px below the viewport
    # (e.g. resolutions taller than 2560px where the height multiplier hits the 127 cap).
    # Otherwise, start directly at y = 0 so no stray 39px menubar tile overlaps the bottom of the city viewport.
    if (([int]$ResHeight - [int]$viewportAndMenubarHeight) -ge 39) {
        $menubarStartY = [int]$ResHeight - 39
        $menubarStopY  = [int]$viewportAndMenubarHeight
    }
    else {
        $menubarStartY = 0
        $menubarStopY  = 1
    }
    $sidebarStopY = [Math]::Max(0, [int]$ResHeight - 310)

    Write-Int32LE  $uiCode 3   $menubarStartY
    Write-UInt16LE $uiCode 8   $viewportWidth
    Write-Int32LE  $uiCode 37  ($tbl.DrawFunction1Address - ($uiCaveLoc + 41))
    Write-Int32LE  $uiCode 43  ($tbl.DrawFunction2Address - ($uiCaveLoc + 47))
    Write-Int32LE  $uiCode 52  $menubarStopY
    Write-Int32LE  $uiCode 65  $menubarStopY
    Write-Int32LE  $uiCode 76  $menubarStopY
    Write-Int32LE  $uiCode 83  $menubarStopY
    Write-UInt16LE $uiCode 111 $viewportWidth
    Write-UInt16LE $uiCode 123 $ResWidth
    Write-Int32LE  $uiCode 148 ($tbl.DrawFunction1Address - ($uiCaveLoc + 152))
    Write-Int32LE  $uiCode 154 ($tbl.DrawFunction2Address - ($uiCaveLoc + 158))
    Write-Int32LE  $uiCode 163 $sidebarStopY
    Write-Int32LE  $uiCode 188 (($uiJumpLoc + 6) - ($uiCaveLoc + 192))

    Write-BytesAt $ExeBytes $uiCaveLoc $uiCode
    Update-PeCodeSectionRawSize -ExeBytes $ExeBytes -CaveEndOffset ($uiCaveLoc + $uiCode.Length)

    # 5. Optional Windowed Mode fix (changes conditional jl 0x7C to unconditional jmp 0xEB)
    $windowFixApplied = $false
    if ($ApplyWindowFix -and $null -ne $tbl.WindowFixOffset) {
        if ($ExeBytes[$tbl.WindowFixOffset] -eq 0x7C) {
            $ExeBytes[$tbl.WindowFixOffset] = 0xEB
            $windowFixApplied = $true
        }
    }

    return [PSCustomObject]@{
        ViewportWidth            = $viewportWidth
        ViewportAndMenubarHeight = $viewportAndMenubarHeight
        WidthMultiplier          = $resWidthMult
        HeightMultiplier         = $resHeightMult
        WindowFixApplied         = $windowFixApplied
    }
}

# ==============================================================================
# 5. Optional Menu & World Map Image Resizing (Backup-First, Zero Assets Shipped)
# ==============================================================================

$MenuImages = @(
    'China_Defeat.jpg',
    'China_FE_CampaignSelection.jpg',
    'China_FE_ChooseGame.jpg',
    'China_FE_HighScores.jpg',
    'China_FE_MainMenu.jpg',
    'China_FE_MissionIntroduction.jpg',
    'China_FE_OpenPlay.jpg',
    'China_FE_Registry.jpg',
    'China_FE_tutorials.jpg',
    'China_Victory.jpg',
    'scoreb.jpg'
)

# Loading/splash screens are native 800x600 and must remain unmodified so Loading text displays properly
$DoNotResizeImages = @(
    'China_editor_splash.jpg',
    'China_Load1.jpg',
    'China_Load2.jpg',
    'China_Load3.jpg',
    'China_Load4.jpg',
    'China_Load5.jpg'
)

$WorldMapImages = @(
    'China_MapOfChina01.jpg',
    'China_MapOfChina02.jpg',
    'China_MapOfChina03.jpg',
    'China_MapOfChina04.jpg'
)

function Find-MapOceanTileRect {
    param([System.Drawing.Bitmap]$Bitmap, [int]$TileSize = 64)
    for ($x = $Bitmap.Width - $TileSize; $x -ge 0; $x -= 16) {
        for ($y = 0; $y -le $Bitmap.Height - $TileSize; $y += 16) {
            $allSea = $true
            for ($dx = 0; $dx -lt $TileSize -and $allSea; $dx += 4) {
                for ($dy = 0; $dy -lt $TileSize -and $allSea; $dy += 4) {
                    $c = $Bitmap.GetPixel($x + $dx, $y + $dy)
                    # Emperor's wave-patterned sea is pale slate-blue (B > R+10, B > G+5, B >= 120)
                    if (-not ($c.B -gt ($c.R + 10) -and $c.B -gt ($c.G + 5) -and $c.B -ge 120)) {
                        $allSea = $false
                    }
                }
            }
            if ($allSea) {
                return (New-Object System.Drawing.Rectangle($x, $y, $TileSize, $TileSize))
            }
        }
    }
    return $null
}

function Compose-WidescreenJpeg {
    param(
        [string]$SourcePath,
        [string]$DestPath,
        [int]$TargetWidth,
        [int]$TargetHeight,
        [ValidateSet('CenterBlack', 'CenterTileBorder', 'TopLeftOcean')]
        [string]$Mode = 'CenterBlack'
    )
    $srcImg = New-Object System.Drawing.Bitmap($SourcePath)
    try {
        $bmp = New-Object System.Drawing.Bitmap($TargetWidth, $TargetHeight)
        try {
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            try {
                if ($Mode -eq 'TopLeftOcean') {
                    # Sample the actual wave-patterned blue sea from the map and tile it across the canvas
                    $oceanRect = Find-MapOceanTileRect -Bitmap $srcImg -TileSize 64
                    if ($null -ne $oceanRect) {
                        $tileBmp = $srcImg.Clone($oceanRect, $srcImg.PixelFormat)
                        try {
                            $brush = New-Object System.Drawing.TextureBrush($tileBmp)
                            try {
                                $brush.WrapMode = [System.Drawing.Drawing2D.WrapMode]::TileFlipXY
                                $g.FillRectangle($brush, 0, 0, $TargetWidth, $TargetHeight)
                            } finally { $brush.Dispose() }
                        } finally { $tileBmp.Dispose() }
                    }
                    else {
                        # Fallback to Emperor's pale slate-blue sea tone
                        $g.Clear([System.Drawing.Color]::FromArgb(255, 150, 165, 195))
                    }
                    # World maps must stay 1:1 at (0,0) so city markers stay aligned
                    $g.DrawImage($srcImg, 0, 0, $srcImg.Width, $srcImg.Height)
                }
                else {
                    if ($Mode -eq 'CenterTileBorder' -and $srcImg.Width -ge 128 -and $srcImg.Height -ge 128) {
                        # Tile the seamless background pattern from top-left (e.g. red brocade on MainMenu)
                        $tileRect = New-Object System.Drawing.Rectangle(0, 0, 128, 128)
                        $tileBmp  = $srcImg.Clone($tileRect, $srcImg.PixelFormat)
                        try {
                            $brush = New-Object System.Drawing.TextureBrush($tileBmp)
                            try {
                                $brush.WrapMode = [System.Drawing.Drawing2D.WrapMode]::TileFlipXY
                                $g.FillRectangle($brush, 0, 0, $TargetWidth, $TargetHeight)
                            } finally { $brush.Dispose() }
                        } finally { $tileBmp.Dispose() }
                    }
                    else {
                        $g.Clear([System.Drawing.Color]::Black)
                    }

                    # Menu backgrounds must stay 1:1 unscaled and centered so clickable buttons align
                    $offsetX = [int][Math]::Floor(($TargetWidth  - $srcImg.Width)  / 2)
                    $offsetY = [int][Math]::Floor(($TargetHeight - $srcImg.Height) / 2)
                    $g.DrawImage($srcImg, $offsetX, $offsetY, $srcImg.Width, $srcImg.Height)
                }
            } finally { $g.Dispose() }

            $jpgCodec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() |
                Where-Object { $_.MimeType -eq 'image/jpeg' } | Select-Object -First 1
            $encParams = New-Object System.Drawing.Imaging.EncoderParameters(1)
            $encParams.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter([System.Drawing.Imaging.Encoder]::Quality, [long]90)
            $bmp.Save($DestPath, $jpgCodec, $encParams)
        } finally { $bmp.Dispose() }
    } finally { $srcImg.Dispose() }
}

function Update-MenuAndMapImages {
    param(
        [string]$GameDir,
        [int]$ResWidth,
        [int]$ResHeight,
        [int]$ViewportWidth
    )
    $dataDir = Join-Path $GameDir 'DATA'
    if (-not (Test-Path -LiteralPath $dataDir -PathType Container)) {
        Write-Warning "DATA directory not found at $dataDir; skipping image resize."
        return
    }

    Add-Type -AssemblyName System.Drawing
    $backupDir = Join-Path $dataDir '.emperor-original-backup'
    if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) {
        New-Item -ItemType Directory -Path $backupDir -Force | Out-Null
    }

    $mapHeight = [Math]::Max(200, $ResHeight - 30)
    $count = 0

    # Restore any 800x600 loading/splash screens if backed up by an earlier run
    foreach ($keepName in $DoNotResizeImages) {
        $bakPath  = Join-Path $backupDir $keepName
        $origPath = Join-Path $dataDir $keepName
        if (Test-Path -LiteralPath $bakPath) {
            Copy-Item -LiteralPath $bakPath -Destination $origPath -Force
            Remove-Item -LiteralPath $bakPath -Force
        }
    }

    foreach ($imgName in $MenuImages) {
        $origPath = Join-Path $dataDir $imgName
        $bakPath  = Join-Path $backupDir $imgName
        if (-not (Test-Path -LiteralPath $bakPath) -and (Test-Path -LiteralPath $origPath)) {
            Copy-Item -LiteralPath $origPath -Destination $bakPath -Force
        }
        if (Test-Path -LiteralPath $bakPath) {
            $mode = if ($imgName -ieq 'China_FE_MainMenu.jpg') { 'CenterTileBorder' } else { 'CenterBlack' }
            Compose-WidescreenJpeg -SourcePath $bakPath -DestPath $origPath -TargetWidth $ResWidth -TargetHeight $ResHeight -Mode $mode
            $count++
        }
    }

    foreach ($imgName in $WorldMapImages) {
        $origPath = Join-Path $dataDir $imgName
        $bakPath  = Join-Path $backupDir $imgName
        if (-not (Test-Path -LiteralPath $bakPath) -and (Test-Path -LiteralPath $origPath)) {
            Copy-Item -LiteralPath $origPath -Destination $bakPath -Force
        }
        if (Test-Path -LiteralPath $bakPath) {
            Compose-WidescreenJpeg -SourcePath $bakPath -DestPath $origPath -TargetWidth $ViewportWidth -TargetHeight $mapHeight -Mode 'TopLeftOcean'
            $count++
        }
    }

    Write-Host "Updated $count menu/map background images (1:1 centered/aligned) from backup (originals preserved in $backupDir)." -ForegroundColor Green
}

function Restore-MenuAndMapImages {
    param([string]$GameDir)
    $dataDir   = Join-Path $GameDir 'DATA'
    $backupDir = Join-Path $dataDir '.emperor-original-backup'
    if (-not (Test-Path -LiteralPath $backupDir -PathType Container)) { return }

    $restored = 0
    Get-ChildItem -LiteralPath $backupDir -Filter '*.jpg' | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $dataDir $_.Name) -Force
        $restored++
    }
    if ($restored -gt 0) {
        Write-Host "Restored $restored original menu/map JPG images from $backupDir." -ForegroundColor Green
    }
}

# ==============================================================================
# 5b. Windows High-DPI Scaling Override (Fixes Mouse Click Offset on 125%-250%+ Displays)
# ==============================================================================

$AppCompatLayersRegPath = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\AppCompatFlags\Layers'

function Set-EmperorHighDpiAware {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $AppCompatLayersRegPath)) {
        New-Item -Path $AppCompatLayersRegPath -Force | Out-Null
    }
    $existing = $null
    try {
        $existing = (Get-ItemProperty -LiteralPath $AppCompatLayersRegPath -Name $Path -ErrorAction SilentlyContinue).$Path
    } catch { }

    $tokens = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($existing)) {
        foreach ($tok in ($existing -split '\s+')) {
            if ($tok -and $tok -ne '~' -and $tok -ine 'HIGHDPIAWARE' -and $tok -ine 'DPIUNAWARE' -and $tok -ine 'GDIDPISCALING') {
                $tokens.Add($tok)
            }
        }
    }
    $tokens.Add('HIGHDPIAWARE')
    $newValue = '~ ' + ($tokens -join ' ')
    Set-ItemProperty -LiteralPath $AppCompatLayersRegPath -Name $Path -Value $newValue -Type String
    return $newValue
}

function Remove-EmperorHighDpiAware {
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path -LiteralPath $AppCompatLayersRegPath)) { return }
    $existing = $null
    try {
        $existing = (Get-ItemProperty -LiteralPath $AppCompatLayersRegPath -Name $Path -ErrorAction SilentlyContinue).$Path
    } catch { }
    if ([string]::IsNullOrWhiteSpace($existing)) { return }

    $remaining = @($existing -split '\s+' | Where-Object { $_ -and $_ -ne '~' -and $_ -ine 'HIGHDPIAWARE' })
    if ($remaining.Count -eq 0) {
        Remove-ItemProperty -LiteralPath $AppCompatLayersRegPath -Name $Path -ErrorAction SilentlyContinue
    }
    else {
        Set-ItemProperty -LiteralPath $AppCompatLayersRegPath -Name $Path -Value ('~ ' + ($remaining -join ' ')) -Type String
    }
}

# ==============================================================================
# 5c. WONLobby.cfg Patching (SHA-256 Verified, Backup-As-Source)
# ==============================================================================

$KnownWonLobbyOriginalSha256 = 'B27827B859DB53074EC89C37313D3DF9FBCEE69FE552E0DB09D10C306A186883'
$WonLobbyOldDirServers       = "DirServer: Emperor.m1.sierra.com:15106`r`nDirServer: Emperor.m2.sierra.com:15106`r`nDirServer: Emperor.m3.sierra.com:15106"
$WonLobbyNewDirServer        = 'DirServer: saveemperor.samuel.me.uk:15106'

# Embedded saveemperor.samuel.me.uk WON verifier public key (_wonkver.pub, 225 bytes)
$EmbeddedWonKverPubBase64    = 'MIHeAkEAnJ8HdFuBHGZarG0Iy82aL86tkd4uoC0VJ5Qf5S60WuWUtHsVDtto4KSsF+jdx7hAwMjR09lkPE7zrqOLsoj/FQIVALl2H2sA3YSqToVq4uyn0y6iiRFxAkAaD+2TmBJa2EvzHNsL8++iK566mkh1Vu5Bsokmns69O/JjHw/aBsFnhqO77k70GXu/BvRHSO30wEJXgWQyJYHNAkAtD0BirRvygTF+ZBBKngzU5k+Mu7uKbx8LBrrcIoRde1V2qnefcRftBW5iAkhbQbz7MdVvlIC5epeNAzXM6Sui'
$EmbeddedWonKverPubSha256    = 'D033FD63F9457AE81242CAD7E40D71F9937B003603B259A099D83B57ADB105ED'

function Install-WonPublicKey {
    param([Parameter(Mandatory = $true)][string]$GameDir)

    $pubPath = Join-Path $GameDir '_wonkver.pub'
    $bakPath = "$pubPath.bak"

    # Back up any pre-existing different _wonkver.pub before overwriting
    if ((Test-Path -LiteralPath $pubPath -PathType Leaf) -and -not (Test-Path -LiteralPath $bakPath -PathType Leaf)) {
        $existingSha = Get-FileSha256 -Path $pubPath
        if ($existingSha -ne $EmbeddedWonKverPubSha256) {
            Copy-Item -LiteralPath $pubPath -Destination $bakPath -Force
        }
    }

    $pubBytes = [Convert]::FromBase64String($EmbeddedWonKverPubBase64)
    $tmpPath  = "$pubPath.tmp"
    try {
        [System.IO.File]::WriteAllBytes($tmpPath, $pubBytes)
        Move-Item -LiteralPath $tmpPath -Destination $pubPath -Force
    }
    catch {
        if (Test-Path -LiteralPath $tmpPath) { Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue }
        throw
    }

    $writtenSha = Get-FileSha256 -Path $pubPath
    if ($writtenSha -ne $EmbeddedWonKverPubSha256) {
        throw "_wonkver.pub write verification failed! Expected $EmbeddedWonKverPubSha256, got $writtenSha."
    }
    Write-Host "Installed _wonkver.pub public key in $GameDir (SHA-256 verified)." -ForegroundColor Green
}

function Update-WonLobbyConfig {
    param([Parameter(Mandatory = $true)][string]$GameDir)

    $cfgPath = Join-Path $GameDir 'WONLobby.cfg'
    $bakPath = "$cfgPath.bak"

    if (-not (Test-Path -LiteralPath $cfgPath -PathType Leaf) -and -not (Test-Path -LiteralPath $bakPath -PathType Leaf)) {
        Write-Warning "WONLobby.cfg not found in $GameDir; skipping."
        return $false
    }

    if (Test-Path -LiteralPath $bakPath -PathType Leaf) {
        $bakSha = Get-FileSha256 -Path $bakPath
        if ($bakSha -ne $KnownWonLobbyOriginalSha256) {
            Write-Warning "Existing WONLobby.cfg.bak SHA-256 ($bakSha) does not match expected original ($KnownWonLobbyOriginalSha256); skipping WONLobby.cfg patch."
            return $false
        }
    }
    else {
        $origSha = Get-FileSha256 -Path $cfgPath
        if ($origSha -ne $KnownWonLobbyOriginalSha256) {
            Write-Warning "WONLobby.cfg SHA-256 ($origSha) does not match expected original ($KnownWonLobbyOriginalSha256); leaving WONLobby.cfg untouched."
            return $false
        }
        Copy-Item -LiteralPath $cfgPath -Destination $bakPath -Force
        $bakSha = Get-FileSha256 -Path $bakPath
        if ($bakSha -ne $origSha) {
            throw "WONLobby.cfg backup verification failed!"
        }
    }

    # Always patch from the verified backup as source
    $rawText = [System.IO.File]::ReadAllText($bakPath, [System.Text.Encoding]::ASCII)
    if (-not $rawText.Contains($WonLobbyOldDirServers)) {
        Write-Warning "Expected DirServer block not found in WONLobby.cfg.bak; skipping."
        return $false
    }

    $patchedText = $rawText.Replace($WonLobbyOldDirServers, $WonLobbyNewDirServer)
    $tmpPath = "$cfgPath.tmp"
    try {
        [System.IO.File]::WriteAllText($tmpPath, $patchedText, [System.Text.Encoding]::ASCII)
        Move-Item -LiteralPath $tmpPath -Destination $cfgPath -Force
    }
    catch {
        if (Test-Path -LiteralPath $tmpPath) { Remove-Item -LiteralPath $tmpPath -Force -ErrorAction SilentlyContinue }
        throw
    }

    $newSha = Get-FileSha256 -Path $cfgPath
    Write-Host "Patched WONLobby.cfg -> saveemperor.samuel.me.uk:15106 (backup: WONLobby.cfg.bak, new SHA-256: $newSha)." -ForegroundColor Green

    Install-WonPublicKey -GameDir $GameDir
    return $true
}

function Restore-WonLobbyConfig {
    param([Parameter(Mandatory = $true)][string]$GameDir)
    $cfgPath = Join-Path $GameDir 'WONLobby.cfg'
    $bakPath = "$cfgPath.bak"
    if (Test-Path -LiteralPath $bakPath -PathType Leaf) {
        Copy-Item -LiteralPath $bakPath -Destination $cfgPath -Force
        Write-Host "Restored original WONLobby.cfg from $bakPath." -ForegroundColor Green
    }

    $pubPath = Join-Path $GameDir '_wonkver.pub'
    $pubBak  = "$pubPath.bak"
    if (Test-Path -LiteralPath $pubBak -PathType Leaf) {
        Copy-Item -LiteralPath $pubBak -Destination $pubPath -Force
        Write-Host "Restored original _wonkver.pub from $pubBak." -ForegroundColor Green
    }
    elseif (Test-Path -LiteralPath $pubPath -PathType Leaf) {
        if ((Get-FileSha256 -Path $pubPath) -eq $EmbeddedWonKverPubSha256) {
            Remove-Item -LiteralPath $pubPath -Force
            Write-Host "Removed installed _wonkver.pub from $GameDir." -ForegroundColor Green
        }
    }
}

# ==============================================================================
# 6. Main Workflow
# ==============================================================================

Write-Host '======================================================================' -ForegroundColor Cyan
Write-Host '  Emperor: Rise of the Middle Kingdom - Widescreen & Resolution Patch ' -ForegroundColor Cyan
Write-Host '======================================================================' -ForegroundColor Cyan
Write-Host ''

# Step A: Locate Emperor.exe
$targetExe = $null
if (-not [string]::IsNullOrWhiteSpace($ExePath)) {
    $cleaned = $ExePath.Trim().Trim('"')
    if (Test-Path -LiteralPath $cleaned -PathType Container) {
        $cleaned = Join-Path $cleaned 'Emperor.exe'
    }
    if (-not (Test-Path -LiteralPath $cleaned -PathType Leaf)) {
        throw "Specified Emperor.exe was not found: $cleaned"
    }
    $targetExe = (Resolve-Path -LiteralPath $cleaned).Path
}
else {
    Write-Host 'Searching standard locations (GOG, Sold Out Software, Original CD)...' -ForegroundColor Gray
    $candidates = @(Find-EmperorInstallations)

    if ($candidates.Count -eq 1) {
        $targetExe = $candidates[0]
        Write-Host "Found Emperor.exe: $targetExe" -ForegroundColor Green
    }
    elseif ($candidates.Count -gt 1) {
        Write-Host 'Multiple Emperor.exe installations found:' -ForegroundColor Yellow
        for ($i = 0; $i -lt $candidates.Count; $i++) {
            Write-Host ("  [{0}] {1}" -f ($i + 1), $candidates[$i])
        }
        Write-Host '  [B] Browse for a different file...'
        while (-not $targetExe) {
            $pick = Read-Host "Select installation (1-$($candidates.Count) or B)"
            if ($pick -match '^[Bb]$') {
                $targetExe = Prompt-ForEmperorExe
                break
            }
            $idx = 0
            if ([int]::TryParse($pick, [ref]$idx) -and $idx -ge 1 -and $idx -le $candidates.Count) {
                $targetExe = $candidates[$idx - 1]
            }
        }
    }
    else {
        $targetExe = Prompt-ForEmperorExe
    }
}

if (-not $targetExe) {
    Write-Host 'No Emperor.exe selected. Exiting without making any changes.' -ForegroundColor Yellow
    exit 0
}

$gameDir   = Split-Path -Path $targetExe -Parent
$backupExe = "$targetExe.bak"

# Handle Restore mode
if ($Restore) {
    if (-not (Test-Path -LiteralPath $backupExe -PathType Leaf)) {
        throw "Backup file not found: $backupExe"
    }
    $bakSha = Get-FileSha256 -Path $backupExe
    Write-Host "Restoring original binary from backup:" -ForegroundColor Cyan
    Write-Host "  Backup : $backupExe"
    Write-Host "  SHA-256: $bakSha"
    Copy-Item -LiteralPath $backupExe -Destination $targetExe -Force
    $restoredSha = Get-FileSha256 -Path $targetExe
    if ($restoredSha -ne $bakSha) {
        throw "Restore verification failed! SHA-256 mismatch after copy."
    }
    Restore-MenuAndMapImages -GameDir $gameDir
    Restore-WonLobbyConfig -GameDir $gameDir
    Remove-EmperorHighDpiAware -Path $targetExe
    Write-Host "Successfully restored $targetExe (SHA-256 verified)." -ForegroundColor Green
    exit 0
}

# Step B: Check SHA-256 and prepare verified backup (backup is always the patching source)
Write-Host ''
Write-Host 'Verifying executable hash and backup status...' -ForegroundColor Cyan

$sourceInfo = $null
if (Test-Path -LiteralPath $backupExe -PathType Leaf) {
    Write-Host "Existing backup detected: $backupExe" -ForegroundColor Yellow
    $sourceInfo = Identify-EmperorBinary -Path $backupExe
    Write-Host "  Backup SHA-256 : $($sourceInfo.Sha256)"
    Write-Host "  Backup CRC32   : $($sourceInfo.Crc32)"
    if (-not $sourceInfo.IsSupported) {
        throw "Existing backup ($backupExe) failed verification: $($sourceInfo.Reason) Remove or replace it with an unmodified Emperor.exe before retrying."
    }
    Write-Host "  Edition        : $($sourceInfo.DisplayName) [$($sourceInfo.MatchMethod)]" -ForegroundColor Green
    Write-Host '  Using verified backup as clean patching source.' -ForegroundColor Green
}
else {
    $origInfo = Identify-EmperorBinary -Path $targetExe
    Write-Host "  Target SHA-256 : $($origInfo.Sha256)"
    Write-Host "  Target CRC32   : $($origInfo.Crc32)"
    Write-Host "  File Size      : $($origInfo.FileSize) bytes"

    if (-not $origInfo.IsSupported) {
        throw "Verification failed before modification: $($origInfo.Reason)"
    }

    Write-Host "  Edition        : $($origInfo.DisplayName) [$($origInfo.MatchMethod)]" -ForegroundColor Green
    Write-Host "Creating backup: $backupExe" -ForegroundColor Cyan
    Copy-Item -LiteralPath $targetExe -Destination $backupExe -Force

    $backupSha = Get-FileSha256 -Path $backupExe
    if ($backupSha -ne $origInfo.Sha256) {
        throw "Backup integrity check failed! Expected $($origInfo.Sha256), got $backupSha."
    }
    Write-Host "  Backup verified (SHA-256 matches original)." -ForegroundColor Green
    $sourceInfo = $origInfo
}

# Step C: Determine target resolution
$targetWidth  = 0
$targetHeight = 0

if ($PSCmdlet.ParameterSetName -eq 'Preset') {
    $matchedKey = $ResolutionPresets.Keys | Where-Object { $_ -ieq $Preset } | Select-Object -First 1
    if (-not $matchedKey) {
        $validList = ($ResolutionPresets.Keys) -join ', '
        throw "Unknown preset '$Preset'. Valid presets: $validList"
    }
    $targetWidth  = $ResolutionPresets[$matchedKey].Width
    $targetHeight = $ResolutionPresets[$matchedKey].Height
}
elseif ($PSCmdlet.ParameterSetName -eq 'Custom') {
    $targetWidth  = $Width
    $targetHeight = $Height
}
else {
    Write-Host ''
    Write-Host 'Select a target resolution:' -ForegroundColor Cyan
    $presetKeys = @($ResolutionPresets.Keys)
    for ($i = 0; $i -lt $presetKeys.Count; $i++) {
        $k = $presetKeys[$i]
        $p = $ResolutionPresets[$k]
        Write-Host ("  [{0,2}] {1,-26} {2,4}x{3,-4}  ({4})" -f ($i + 1), $p.Label, $p.Width, $p.Height, $p.Note)
    }
    Write-Host '  [ C] Custom resolution (enter Width x Height)'
    Write-Host '  [ R] Restore original Emperor.exe from backup'
    Write-Host '  [ Q] Quit without patching'
    Write-Host ''

    while ($targetWidth -eq 0) {
        $choice = (Read-Host "Enter choice (1-$($presetKeys.Count), C, R, or Q)").Trim()
        if ($choice -match '^[Qq]$') {
            Write-Host 'Cancelled by user.' -ForegroundColor Yellow
            exit 0
        }
        if ($choice -match '^[Rr]$') {
            Copy-Item -LiteralPath $backupExe -Destination $targetExe -Force
            Restore-MenuAndMapImages -GameDir $gameDir
            Restore-WonLobbyConfig -GameDir $gameDir
            Remove-EmperorHighDpiAware -Path $targetExe
            Write-Host "Restored original $targetExe from backup." -ForegroundColor Green
            exit 0
        }
        if ($choice -match '^[Cc]$') {
            $wStr = Read-Host 'Enter custom Width  (640 - 7680)'
            $hStr = Read-Host 'Enter custom Height (480 - 4320)'
            $wVal = 0; $hVal = 0
            if ([int]::TryParse($wStr, [ref]$wVal) -and [int]::TryParse($hStr, [ref]$hVal) -and
                $wVal -ge 640 -and $wVal -le 7680 -and $hVal -ge 480 -and $hVal -le 4320) {
                $targetWidth  = $wVal
                $targetHeight = $hVal
            } else {
                Write-Host 'Invalid dimensions. Width must be 640-7680 and Height must be 480-4320.' -ForegroundColor Red
            }
            continue
        }
        $num = 0
        if ([int]::TryParse($choice, [ref]$num) -and $num -ge 1 -and $num -le $presetKeys.Count) {
            $sel = $ResolutionPresets[$presetKeys[$num - 1]]
            $targetWidth  = $sel.Width
            $targetHeight = $sel.Height
        } else {
            Write-Host 'Invalid selection. Please try again.' -ForegroundColor Red
        }
    }
}

# Step D: Patch from the verified backup and replace the original location
Write-Host ''
Write-Host ("Patching from backup ({0}) for {1}x{2}..." -f (Split-Path $backupExe -Leaf), $targetWidth, $targetHeight) -ForegroundColor Cyan

$exeBytes = [System.IO.File]::ReadAllBytes($backupExe)
$patchResult = Apply-EmperorResolutionPatch `
    -ExeBytes $exeBytes `
    -EditionKey $sourceInfo.EditionKey `
    -ResWidth ([uint16]$targetWidth) `
    -ResHeight ([uint16]$targetHeight) `
    -ApplyWindowFix (-not $NoWindowFix.IsPresent)

# Write to temp file first, then atomically replace original location
$tempExe = "$targetExe.tmp"
try {
    [System.IO.File]::WriteAllBytes($tempExe, $exeBytes)
    Move-Item -LiteralPath $tempExe -Destination $targetExe -Force
}
catch {
    if (Test-Path -LiteralPath $tempExe) {
        Remove-Item -LiteralPath $tempExe -Force -ErrorAction SilentlyContinue
    }
    throw
}

$patchedSha = Get-FileSha256 -Path $targetExe

$dpiFixApplied = $false
if (-not $NoDpiFix.IsPresent) {
    Set-EmperorHighDpiAware -Path $targetExe | Out-Null
    $dpiFixApplied = $true
}

if (-not $NoResizeMenuImages.IsPresent) {
    Update-MenuAndMapImages `
        -GameDir $gameDir `
        -ResWidth $targetWidth `
        -ResHeight $targetHeight `
        -ViewportWidth $patchResult.ViewportWidth
}

$wonLobbyPatched = $false
if (-not $NoWonLobby.IsPresent) {
    $wonLobbyPatched = Update-WonLobbyConfig -GameDir $gameDir
}

Write-Host ''
Write-Host 'Patch completed successfully!' -ForegroundColor Green
Write-Host "  Target File     : $targetExe"
Write-Host "  Clean Backup    : $backupExe"
Write-Host "  Edition         : $($sourceInfo.DisplayName)"
Write-Host "  Resolution      : ${targetWidth}x${targetHeight}"
Write-Host "  City Viewport   : $($patchResult.ViewportWidth)x$($patchResult.ViewportAndMenubarHeight) (mult W=$($patchResult.WidthMultiplier), H=$($patchResult.HeightMultiplier))"
Write-Host "  Windowed Fix    : $($patchResult.WindowFixApplied)"
Write-Host "  High-DPI Fix    : $dpiFixApplied (Windows scaling overridden for Emperor.exe)"
Write-Host "  WONLobby.cfg    : $wonLobbyPatched"
Write-Host "  Backup SHA-256  : $($sourceInfo.Sha256)"
Write-Host "  Patched SHA-256 : $patchedSha"
Write-Host ''
Write-Host 'IMPORTANT: Launch Emperor and choose "1024 x 768" in Options -> Display Settings' -ForegroundColor Yellow
Write-Host "           to activate ${targetWidth}x${targetHeight}." -ForegroundColor Yellow
