using System;
using System.Diagnostics;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace TandemDesk.Control
{
    // Driver gamepad
    class DriverGamepad : IGamepad
    {
        const uint SubmitCode = 0x22A000;
        const uint GenericWrite = 0x40000000;
        const uint ShareReadWrite = 3;
        const uint OpenExisting = 3;
        const int MaximumPath = 1024;
        const int MaximumFailures = 10;
        static readonly TimeSpan RetryInterval = TimeSpan.FromSeconds(1);
        static readonly Guid Interface = new Guid("4f0d2a7e-6c1b-4b8e-9f3a-2d5c8a17b6e4");

        readonly Status status;
        readonly Stopwatch sinceFailure = new Stopwatch();
        SafeFileHandle device;
        int failures;

        [DllImport("cfgmgr32.dll", CharSet = CharSet.Unicode)]
        static extern int CM_Get_Device_Interface_List(ref Guid guid, string instance, char[] buffer, int length, int flags);

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern SafeFileHandle CreateFile(string path, uint access, uint share, IntPtr security, uint disposition,
            uint flags, IntPtr template);

        [DllImport("kernel32.dll", SetLastError = true)]
        static extern bool DeviceIoControl(SafeFileHandle device, uint code, byte[] input, int inputSize, IntPtr output,
            int outputSize, out int returned, IntPtr overlapped);

        public DriverGamepad(Status status)
        {
            this.status = status;
        }

        public static bool IsInstalled
        {
            get
            {
                Guid guid = Interface;
                char[] paths = new char[MaximumPath];
                if (CM_Get_Device_Interface_List(ref guid, null, paths, paths.Length, 0) != 0) return false;
                return Array.IndexOf(paths, '\0') > 0;
            }
        }

        public void Submit(byte[] report)
        {
            if (device == null && !Open()) return;
            int returned;
            if (DeviceIoControl(device, SubmitCode, report, report.Length, IntPtr.Zero, 0, out returned, IntPtr.Zero))
            {
                failures = 0;
                status.Gamepad = GamepadStatus.Active;
            }
            else if (++failures >= MaximumFailures)
                Fail(GamepadStatus.Failed);
        }

        public void Detach()
        {
            Close();
            status.Gamepad = GamepadStatus.Idle;
        }

        bool Open()
        {
            if (sinceFailure.IsRunning && sinceFailure.Elapsed < RetryInterval) return false;
            Guid guid = Interface;
            char[] paths = new char[MaximumPath];
            int length = CM_Get_Device_Interface_List(ref guid, null, paths, paths.Length, 0) == 0
                ? Array.IndexOf(paths, '\0') : 0;
            if (length <= 0)
            {
                Fail(GamepadStatus.DriverMissing);
                return false;
            }
            device = CreateFile(new string(paths, 0, length), GenericWrite, ShareReadWrite, IntPtr.Zero, OpenExisting, 0,
                IntPtr.Zero);
            if (!device.IsInvalid) return true;
            Fail(GamepadStatus.Failed);
            return false;
        }

        void Fail(GamepadStatus reason)
        {
            Close();
            status.Gamepad = reason;
            sinceFailure.Restart();
        }

        void Close()
        {
            failures = 0;
            if (device != null) device.Dispose();
            device = null;
        }
    }
}
