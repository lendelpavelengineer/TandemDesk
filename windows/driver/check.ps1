param([switch]$NoReport, [switch]$RequireXInput)
$ErrorActionPreference = 'Continue'
$failed = 0
$report = Join-Path ([Environment]::GetFolderPath('Desktop')) 'tandempad-check.txt'
if (-not $NoReport) { Set-Content -Path $report -Value 'TandemPad driver check' }

function Log($text) {
    Write-Host $text
    if (-not $NoReport) { Add-Content -Path $report -Value $text }
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public static class PadProbe
{
    [StructLayout(LayoutKind.Sequential)]
    public struct State
    {
        public uint Packet;
        public ushort Buttons;
        public byte LeftTrigger;
        public byte RightTrigger;
        public short LeftX;
        public short LeftY;
        public short RightX;
        public short RightY;
    }

    [DllImport("xinput1_4.dll")]
    static extern uint XInputGetState(uint slot, out State state);

    [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode)]
    static extern int CM_Get_Device_Interface_List(ref Guid guid, string instance, char[] buffer, int length, int flags);

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern SafeFileHandle CreateFile(string path, uint access, uint share, IntPtr security, uint disposition,
        uint flags, IntPtr template);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool DeviceIoControl(SafeFileHandle device, uint code, byte[] input, int inputSize, IntPtr output,
        int outputSize, out int returned, IntPtr overlapped);

    public static SafeFileHandle Open()
    {
        Guid guid = new Guid("4f0d2a7e-6c1b-4b8e-9f3a-2d5c8a17b6e4");
        char[] paths = new char[1024];
        if (CM_Get_Device_Interface_List(ref guid, null, paths, paths.Length, 0) != 0) return null;
        int length = Array.IndexOf(paths, '\0');
        if (length <= 0) return null;
        return CreateFile(new string(paths, 0, length), 0x40000000, 3, IntPtr.Zero, 3, 0, IntPtr.Zero);
    }

    public static string Submit(SafeFileHandle device, byte[] data)
    {
        int returned;
        bool ok = DeviceIoControl(device, 0x22A000, data, data.Length, IntPtr.Zero, 0, out returned, IntPtr.Zero);
        return ok ? "ok" : "error " + Marshal.GetLastWin32Error();
    }

    public static bool Found()
    {
        foreach (uint slot in new uint[] { 0, 1, 2, 3 }) if (XInputGetState(slot, out State state) == 0) return true;
        return false;
    }

    public static string Read(uint slot)
    {
        State state;
        if (XInputGetState(slot, out state) != 0) return "empty";
        return "buttons=0x" + state.Buttons.ToString("X4") + " left=" + state.LeftX + "," + state.LeftY +
            " right=" + state.RightX + "," + state.RightY + " triggers=" + state.LeftTrigger + "," + state.RightTrigger;
    }
}
'@

function LogSlots($title) {
    Log $title
    foreach ($slot in 0..3) { Log ("  slot {0}: {1}" -f $slot, [PadProbe]::Read($slot)) }
}

Log ("Windows build " + [Environment]::OSVersion.Version.Build)
LogSlots 'Before opening the driver (no TandemDesk pad expected):'
$device = [PadProbe]::Open()
if ($null -eq $device -or $device.IsInvalid) {
    Log 'ERROR: the driver interface was not found or could not be opened'
    Log 'The gamepad driver is not installed or not running.'
    exit 1
}
# A, left stick up, right stick left, right trigger
$pressed = [byte[]](1, 0x00, 0x80, 0x00, 0x00, 0x01, 0x00, 0xFF, 0x7F, 0x00, 0x00, 0xFF, 0x03, 0x00, 0x01, 0x00, 0x00)
Log ("First report: " + [PadProbe]::Submit($device, $pressed))
foreach ($step in 1..200) {
    if ([PadProbe]::Submit($device, $pressed) -ne 'ok') { $failed++ }
    Start-Sleep -Milliseconds 10
}
Log "Failed reports: $failed of 200"
$devices = Get-CimInstance Win32_PnPEntity -ErrorAction SilentlyContinue |
    Where-Object { $_.PNPDeviceID -match 'TANDEMPAD|VID_045E' }
foreach ($found in $devices) { Log ("  device: " + $found.PNPDeviceID + " | " + $found.Name + " | " + $found.Status) }
if (-not $devices) { Log '  device: Windows lists no TANDEMPAD or VID_045E device while the driver is open' }
if (-not [PadProbe]::Found()) {
    if ($RequireXInput) {
        Log 'ERROR: Windows does not see the virtual pad through XInput'
        $failed++
    }
    else {
        Log 'NOTE: XInput does not list the pad here. Windows Server has no console controller stack; games on Windows 11 use it.'
    }
}
else {
    Log 'XInput sees the virtual pad'
}
LogSlots 'While pressed:'
Log ("Short report is refused: " + [PadProbe]::Submit($device, [byte[]](1, 2, 3)))
if ([PadProbe]::Submit($device, [byte[]](1, 2, 3)) -eq 'ok') {
    Log 'ERROR: the driver accepted a report of the wrong size'
    $failed++
}
$device.Close()
Start-Sleep -Seconds 2
LogSlots 'After closing (the pad should be gone):'
if ($RequireXInput -and [PadProbe]::Found()) {
    Log 'ERROR: the pad is still there after closing the driver'
    $failed++
}
if (-not $NoReport) { Log ("Report saved to " + $report) }
if ($failed -gt 0) { Log "FAILED: $failed problem(s)"; exit 1 }
Log 'ALL PASSED'
exit 0
