# displays.ps1 gives a hosted Windows runner the displays the display scenarios plug and unplug. With
# -Install it adds the open source Virtual Display Driver with one monitor for each physical display a
# rig can name, pinned by release and sha256 as windows-display.yml pins it. With -Rig it reads a
# rig, a JSON list of displays with a name, a frame in pixels and a scale, the main display at 0,0,
# and makes the desktop match it: each named monitor attached at its size, place and scaling, the main
# one primary, and
# every other monitor detached, which Windows treats as its cable coming out. An empty list puts back
# the runner's own screen with the Samsung beside it. It exits 1 with the reason when Windows refuses.
# It runs only on throwaway runners and never ships.
param(
    [switch] $Install,
    [string] $Rig
)

$ErrorActionPreference = 'Stop'

# Names lists the physical displays in the order of the driver's monitors.
$Names = @('Samsung ultrawide', 'Arzopa portable', 'MacBook Pro built-in', '3440x1440 ultrawide')

# Sizes lists every mode a rig asks for, so each monitor can take any of them.
$Sizes = @('5120x1440', '3840x1080', '3440x1440', '1920x1080', '1080x1920', '1512x982')

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class Desk {
    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DISPLAY_DEVICE {
        public int cb;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string DeviceName;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceString;
        public int StateFlags;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceID;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 128)] public string DeviceKey;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct DEVMODE {
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmDeviceName;
        public short dmSpecVersion;
        public short dmDriverVersion;
        public short dmSize;
        public short dmDriverExtra;
        public int dmFields;
        public int dmPositionX;
        public int dmPositionY;
        public int dmDisplayOrientation;
        public int dmDisplayFixedOutput;
        public short dmColor;
        public short dmDuplex;
        public short dmYResolution;
        public short dmTTOption;
        public short dmCollate;
        [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string dmFormName;
        public short dmLogPixels;
        public int dmBitsPerPel;
        public int dmPelsWidth;
        public int dmPelsHeight;
        public int dmDisplayFlags;
        public int dmDisplayFrequency;
        public int dmICMMethod;
        public int dmICMIntent;
        public int dmMediaType;
        public int dmDitherType;
        public int dmReserved1;
        public int dmReserved2;
        public int dmPanningWidth;
        public int dmPanningHeight;
    }

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern bool EnumDisplayDevices(string device, int index, ref DISPLAY_DEVICE info, int flags);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern bool EnumDisplaySettings(string device, int mode, ref DEVMODE info);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int ChangeDisplaySettingsEx(string device, ref DEVMODE mode, IntPtr hwnd, int flags, IntPtr param);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int ChangeDisplaySettingsEx(string device, IntPtr mode, IntPtr hwnd, int flags, IntPtr param);

    public const int DM_POSITION = 0x20;
    public const int DM_PELSWIDTH = 0x80000;
    public const int DM_PELSHEIGHT = 0x100000;
    public const int CDS_UPDATEREGISTRY = 0x1;
    public const int CDS_SET_PRIMARY = 0x10;
    public const int CDS_NORESET = 0x10000000;
    public const int ATTACHED = 0x1;

    // Adapters lists every display adapter output Windows knows, attached or not.
    public static DISPLAY_DEVICE[] Adapters() {
        var list = new System.Collections.Generic.List<DISPLAY_DEVICE>();
        for (int i = 0; ; i++) {
            var d = new DISPLAY_DEVICE();
            d.cb = Marshal.SizeOf(d);
            if (!EnumDisplayDevices(null, i, ref d, 0)) break;
            list.Add(d);
        }
        return list.ToArray();
    }

    // Set stages device at w by h with its top left at x, y, primary when asked, or detached when w is
    // zero, and returns ChangeDisplaySettingsEx's answer, 0 when it took.
    public static int Set(string device, int x, int y, int w, int h, bool primary) {
        var m = new DEVMODE();
        m.dmSize = (short)Marshal.SizeOf(m);
        m.dmDeviceName = device;
        m.dmFields = DM_POSITION | DM_PELSWIDTH | DM_PELSHEIGHT;
        m.dmPositionX = x;
        m.dmPositionY = y;
        m.dmPelsWidth = w;
        m.dmPelsHeight = h;
        int flags = CDS_UPDATEREGISTRY | CDS_NORESET | (primary ? CDS_SET_PRIMARY : 0);
        return ChangeDisplaySettingsEx(device, ref m, IntPtr.Zero, flags, IntPtr.Zero);
    }

    // Apply makes every staged change take effect at once.
    public static int Apply() {
        return ChangeDisplaySettingsEx(null, IntPtr.Zero, IntPtr.Zero, 0, IntPtr.Zero);
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct LUID { public uint LowPart; public int HighPart; }

    [StructLayout(LayoutKind.Sequential)]
    public struct PATH_SOURCE { public LUID adapterId; public uint id; public uint modeInfoIdx; public uint statusFlags; }

    [StructLayout(LayoutKind.Sequential)]
    public struct PATH_TARGET {
        public LUID adapterId; public uint id; public uint modeInfoIdx; public int outputTechnology; public int rotation;
        public int scaling; public uint refreshNumerator; public uint refreshDenominator; public int scanLineOrdering;
        public int targetAvailable; public uint statusFlags;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct PATH_INFO { public PATH_SOURCE sourceInfo; public PATH_TARGET targetInfo; public uint flags; }

    [StructLayout(LayoutKind.Sequential)]
    public struct MODE_INFO {
        public int infoType; public uint id; public LUID adapterId;
        [MarshalAs(UnmanagedType.ByValArray, SizeConst = 48)] public byte[] mode;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct HEADER { public int type; public uint size; public LUID adapterId; public uint id; }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Unicode)]
    public struct SOURCE_NAME { public HEADER header; [MarshalAs(UnmanagedType.ByValTStr, SizeConst = 32)] public string gdiName; }

    [StructLayout(LayoutKind.Sequential)]
    public struct DPI_GET { public HEADER header; public int minRel; public int curRel; public int maxRel; }

    [StructLayout(LayoutKind.Sequential)]
    public struct DPI_SET { public HEADER header; public int rel; }

    [DllImport("user32.dll")]
    public static extern int GetDisplayConfigBufferSizes(uint flags, out uint paths, out uint modes);

    [DllImport("user32.dll")]
    public static extern int QueryDisplayConfig(uint flags, ref uint paths, [Out] PATH_INFO[] pathInfo, ref uint modes, [Out] MODE_INFO[] modeInfo, IntPtr topology);

    [DllImport("user32.dll")]
    public static extern int DisplayConfigGetDeviceInfo(ref SOURCE_NAME info);

    [DllImport("user32.dll")]
    public static extern int DisplayConfigGetDeviceInfo(ref DPI_GET info);

    [DllImport("user32.dll")]
    public static extern int DisplayConfigSetDeviceInfo(ref DPI_SET info);

    // Percents lists the scalings Windows offers, in the order its relative steps count them.
    public static readonly int[] Percents = { 100, 125, 150, 175, 200, 225, 250, 300, 350, 400, 450, 500 };

    // Nearest returns the index in Percents nearest want that a display offers, given the lowest and
    // highest steps from its recommended scaling that Windows reports for it. A small panel is
    // offered fewer steps, such as no 200 percent for 1512 by 982 pixels.
    public static int Nearest(int want, int minRel, int maxRel) {
        int rec = Math.Abs(minRel);
        int lo = Math.Max(0, rec + minRel);
        int hi = Math.Min(Percents.Length - 1, rec + maxRel);
        return Math.Max(lo, Math.Min(hi, want));
    }

    // Scale sets the scaling of the active display with GDI name device to the percent nearest
    // percent that Windows offers for it, through the display configuration calls Settings uses,
    // whose steps count from the display's recommended scaling. It returns "set" and the percent
    // it took, and why it did not otherwise.
    public static string Scale(string device, int percent) {
        uint np, nm;
        if (GetDisplayConfigBufferSizes(2, out np, out nm) != 0) return "no buffer sizes";
        var paths = new PATH_INFO[np];
        var modes = new MODE_INFO[nm];
        if (QueryDisplayConfig(2, ref np, paths, ref nm, modes, IntPtr.Zero) != 0) return "no display config";
        int want = Array.IndexOf(Percents, percent);
        if (want < 0) return "Windows offers no " + percent + " percent";
        for (int i = 0; i < np; i++) {
            var name = new SOURCE_NAME();
            name.header.type = 1;
            name.header.size = (uint)Marshal.SizeOf(name);
            name.header.adapterId = paths[i].sourceInfo.adapterId;
            name.header.id = paths[i].sourceInfo.id;
            if (DisplayConfigGetDeviceInfo(ref name) != 0 || name.gdiName != device) continue;
            var get = new DPI_GET();
            get.header.type = -3;
            get.header.size = (uint)Marshal.SizeOf(get);
            get.header.adapterId = name.header.adapterId;
            get.header.id = name.header.id;
            if (DisplayConfigGetDeviceInfo(ref get) != 0) return "no scaling for " + device;
            int at = Nearest(want, get.minRel, get.maxRel);
            var set = new DPI_SET();
            set.header.type = -4;
            set.header.size = (uint)Marshal.SizeOf(set);
            set.header.adapterId = name.header.adapterId;
            set.header.id = name.header.id;
            set.rel = at - Math.Abs(get.minRel);
            int r = DisplayConfigSetDeviceInfo(ref set);
            return r == 0 ? "set " + Percents[at] : "scaling refused: " + r;
        }
        return "no active display " + device;
    }
}
'@

# Fetch downloads url to file and refuses it unless its sha256 is the pinned one.
function Fetch([string] $url, [string] $sha, [string] $file) {
    Invoke-WebRequest -Uri $url -OutFile $file -UseBasicParsing
    $got = (Get-FileHash $file -Algorithm SHA256).Hash.ToLower()
    if ($got -ne $sha) { throw "$url has sha256 $got, pinned $sha" }
    Write-Host "  fetched $url, sha256 $got"
}

# Virtual lists the driver's monitors in the driver's order.
function Virtual {
    @([Desk]::Adapters() | Where-Object { $_.DeviceString -match 'Virtual Display' })
}

# Own lists every other monitor, the runner's own screen among them.
function Own {
    @([Desk]::Adapters() | Where-Object { $_.DeviceString -notmatch 'Virtual Display' -and $_.DeviceString -ne '' })
}

if ($Install) {
    $dir = Join-Path $env:RUNNER_TEMP 'vdd'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $nefcon = Join-Path $dir 'nefcon.zip'
    Fetch 'https://github.com/nefarius/nefcon/releases/download/v1.14.0/nefcon_v1.14.0.zip' `
        'a15557da24a9efca203158de3b43b0eaf982db231f0194031f1ed428bc13e669' $nefcon
    $driver = Join-Path $dir 'driver.zip'
    Fetch 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/25.7.23/VirtualDisplayDriver-x86.Driver.Only.zip' `
        'e24210692b442b39af763536330ce78b423f19342b7a7792c26de3944e418b3a' $driver
    Expand-Archive -Path $nefcon -DestinationPath (Join-Path $dir 'nefcon') -Force
    Expand-Archive -Path $driver -DestinationPath (Join-Path $dir 'driver') -Force

    # The driver reads its monitors from this file when it starts: one per name, each able to take
    # every size a rig asks for.
    $settings = 'C:\VirtualDisplayDriver'
    New-Item -ItemType Directory -Path $settings -Force | Out-Null
    $modes = ($Sizes | ForEach-Object {
        $w, $h = $_ -split 'x'
        "    <resolution><width>$w</width><height>$h</height><refresh_rate>60</refresh_rate></resolution>"
    }) -join "`n"
    @"
<?xml version='1.0' encoding='utf-8'?>
<vdd_settings>
  <monitors><count>$($Names.Count)</count></monitors>
  <gpu><friendlyname>default</friendlyname></gpu>
  <global><g_refresh_rate>60</g_refresh_rate></global>
  <resolutions>
$modes
  </resolutions>
</vdd_settings>
"@ | Set-Content -Path (Join-Path $settings 'vdd_settings.xml') -Encoding utf8

    # The package's certificates go into the machine's trusted publishers first, as the project's own
    # silent install does, so the install does not wait on a prompt nobody answers.
    $cat = @(Get-ChildItem -Recurse (Join-Path $dir 'driver') -Filter *.cat)[0]
    $inf = @(Get-ChildItem -Recurse (Join-Path $dir 'driver') -Filter *.inf)[0]
    if (-not $cat -or -not $inf) { throw "the driver zip has no .cat or no .inf" }
    $certs = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2Collection
    $certs.Import([IO.File]::ReadAllBytes($cat.FullName))
    $store = New-Object System.Security.Cryptography.X509Certificates.X509Store('TrustedPublisher', 'LocalMachine')
    $store.Open('ReadWrite')
    foreach ($c in $certs) { $store.Add($c) }
    $store.Close()
    $tool = @(Get-ChildItem -Recurse (Join-Path $dir 'nefcon') -Filter nefconc.exe | Where-Object { $_.FullName -match '\\x64\\' })[0]
    if (-not $tool) { throw "no x64 nefconc.exe in the nefcon zip" }
    $p = Start-Process -FilePath $tool.FullName -ArgumentList @('install', "`"$($inf.FullName)`"", 'Root\MttVDD') -NoNewWindow -Wait -PassThru
    if ($p.ExitCode -eq 3010) { throw "the driver install asks for a reboot (3010), which a hosted runner cannot do" }
    if ($p.ExitCode -ne 0) { throw "nefconc install exited $($p.ExitCode)" }
    for ($i = 0; $i -lt 30 -and (Virtual).Count -lt $Names.Count; $i++) { Start-Sleep -Seconds 2 }
    $found = (Virtual).Count
    [Desk]::Adapters() | ForEach-Object { Write-Host "  adapter $($_.DeviceName) '$($_.DeviceString)' flags $($_.StateFlags)" }
    if ($found -lt $Names.Count) { throw "the driver lists $found monitors, $($Names.Count) asked" }
    Write-Host "  check: the driver installed with no reboot and lists $found monitors"
    exit 0
}

if (-not $Rig) { throw "give -Install or -Rig <file>" }
# Windows PowerShell 5.1 passes a parsed JSON array down the pipe as one object, so unroll it here to
# get one entry per display under 5.1 and 7 alike.
$want = @((Get-Content $Rig -Raw | ConvertFrom-Json) | ForEach-Object { $_ })
$virtual = Virtual
if ($virtual.Count -lt $Names.Count) { Write-Host "the driver lists $($virtual.Count) monitors"; exit 1 }

# saved is where the runner's own screen's size is kept before the first rig detaches it.
$saved = Join-Path $env:RUNNER_TEMP 'own-screen.txt'
if (-not (Test-Path $saved)) {
    $sizes = foreach ($o in Own) {
        $m = New-Object Desk+DEVMODE
        $m.dmSize = [Runtime.InteropServices.Marshal]::SizeOf($m)
        if (($o.StateFlags -band [Desk]::ATTACHED) -and [Desk]::EnumDisplaySettings($o.DeviceName, -1, [ref]$m)) {
            "$($o.DeviceName) $($m.dmPelsWidth) $($m.dmPelsHeight)"
        }
    }
    Set-Content -Path $saved -Value @($sizes)
    Write-Host "  own screens: $(@($sizes) -join '; ')"
}

if ($want.Count -eq 0) {
    # Put back the runner's own screen as primary at its saved size with the Samsung at 3440x1440 on
    # its right, and detach the rest.
    $x = 0
    foreach ($line in @(Get-Content $saved | Where-Object { $_ })) {
        $dev, $w, $h = $line -split ' '
        $r = [Desk]::Set($dev, 0, 0, [int]$w, [int]$h, $true)
        Write-Host "  $dev own screen ${w}x$h at 0,0: $r"
        $x = [int]$w
        break
    }
    for ($k = 0; $k -lt $virtual.Count; $k++) {
        $w = if ($k -eq 0) { 3440 } else { 0 }
        $h = if ($k -eq 0) { 1440 } else { 0 }
        $r = [Desk]::Set($virtual[$k].DeviceName, $x, 0, $w, $h, $false)
        Write-Host "  $($virtual[$k].DeviceName) $($Names[$k]) ${w}x$h at $x,0: $r"
    }
    $a = [Desk]::Apply()
    Write-Host "  applied: $a"
    exit ([int]($a -ne 0))
}

# The main display goes first, so it takes the origin and the primary flag before any other moves.
$ordered = @($want | Sort-Object { if ($_.x -eq 0 -and $_.y -eq 0) { 0 } else { 1 } })
$failed = @()
foreach ($d in $ordered) {
    $k = [Array]::IndexOf($Names, $d.name)
    if ($k -lt 0) { Write-Host "no monitor for $($d.name)"; exit 1 }
    $primary = $d.x -eq 0 -and $d.y -eq 0
    $r = [Desk]::Set($virtual[$k].DeviceName, [int]$d.x, [int]$d.y, [int]$d.w, [int]$d.h, $primary)
    Write-Host "  $($virtual[$k].DeviceName) $($d.name) $($d.w)x$($d.h) at $($d.x),$($d.y) primary ${primary}: $r"
    if ($r -ne 0) { $failed += $d.name }
}
$named = @($want | ForEach-Object { $_.name })
for ($k = 0; $k -lt $virtual.Count; $k++) {
    if ($named -contains $Names[$k]) { continue }
    $r = [Desk]::Set($virtual[$k].DeviceName, 0, 0, 0, 0, $false)
    Write-Host "  $($virtual[$k].DeviceName) $($Names[$k]) detached: $r"
}
foreach ($o in Own) {
    $r = [Desk]::Set($o.DeviceName, 0, 0, 0, 0, $false)
    Write-Host "  $($o.DeviceName) own screen detached: $r"
}
$a = [Desk]::Apply()
Write-Host "  applied: $a"
if ($failed.Count -gt 0 -or $a -ne 0) { Write-Host "Windows refused $($failed -join ', ')"; exit 1 }

# Each display takes the scaling Windows offers nearest its panel's, once it is attached, and 100
# percent when the rig names none. Windows offers a small panel fewer scalings, so the laptop's 200
# percent at 1512 by 982 pixels comes out lower, and the line says which it took.
foreach ($d in $ordered) {
    $k = [Array]::IndexOf($Names, $d.name)
    $asked = if ($d.scale) { [double]$d.scale * 100 } else { 100 }
    $percent = @([Desk]::Percents | Sort-Object { [Math]::Abs($_ - $asked) })[0]
    $r = [Desk]::Scale($virtual[$k].DeviceName, $percent)
    Write-Host "  $($virtual[$k].DeviceName) $($d.name) asked $percent percent: $r"
    if ($r -notlike 'set *') { $failed += "$($d.name) at $percent percent" }
}
if ($failed.Count -gt 0) { Write-Host "Windows refused $($failed -join ', ')"; exit 1 }
exit 0
