using System;
using System.ComponentModel;
using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;
using TandemDesk.Control;

namespace TandemDesk.Setup
{
    // Install result
    enum InstallResult
    {
        Installed,
        Failed,
        Cancelled,
        PackageMissing,
        Unsupported,
        NeedsAdministrator
    }

    // Driver installation
    static class DriverInstall
    {
        public const string HardwareId = @"ROOT\TANDEMPAD";
        const string Instance = @"ROOT\TANDEMPAD\";
        const string Description = "TandemDesk Virtual Gamepad";
        const string Subject = "CN=TandemDesk Local Driver";
        const string Folder = "TandemDesk";
        const int MinimumBuild = 22000;
        const int GenerateId = 0x00000001;
        const int HardwareIdProperty = 0x00000001;
        const int RegisterDevice = 0x00000019;
        const int ForceInstall = 0x00000001;
        const int NonInteractive = 0x00000004;
        static readonly IntPtr Invalid = new IntPtr(-1);
        static readonly TimeSpan AppearanceTimeout = TimeSpan.FromSeconds(15);

        [StructLayout(LayoutKind.Sequential)]
        struct DeviceInfo
        {
            public int Size;
            public Guid ClassGuid;
            public int Instance;
            public IntPtr Reserved;
        }

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool SetupDiGetINFClass(string path, out Guid classGuid, StringBuilder className, int classNameSize,
            out int required);
        [DllImport("setupapi.dll", SetLastError = true)]
        static extern IntPtr SetupDiCreateDeviceInfoList(ref Guid classGuid, IntPtr parent);

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool SetupDiCreateDeviceInfo(IntPtr set, string name, ref Guid classGuid, string description,
            IntPtr parent, int flags, ref DeviceInfo device);

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool SetupDiSetDeviceRegistryProperty(IntPtr set, ref DeviceInfo device, int property,
            byte[] value, int size);

        [DllImport("setupapi.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool SetupDiCallClassInstaller(int function, IntPtr set, ref DeviceInfo device);

        [DllImport("setupapi.dll", SetLastError = true)]
        static extern bool SetupDiDestroyDeviceInfoList(IntPtr set);

        [DllImport("newdev.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        static extern bool UpdateDriverForPlugAndPlayDevices(IntPtr parent, string hardwareId, string path, int flags,
            out bool reboot);

        [DllImport("ntdll.dll")]
        static extern int RtlGetVersion(byte[] version);

        // A .NET Framework program without a manifest reports 6.2 from Environment.OSVersion, so ask ntdll instead
        static int WindowsBuild
        {
            get
            {
                byte[] version = new byte[284];
                BitConverter.GetBytes(version.Length).CopyTo(version, 0);
                try
                {
                    if (RtlGetVersion(version) == 0 && BitConverter.ToInt32(version, 12) > 0)
                        return BitConverter.ToInt32(version, 12);
                }
                catch (DllNotFoundException) { }
                catch (EntryPointNotFoundException) { }
                return Environment.OSVersion.Version.Build;
            }
        }

        public static bool IsAdministrator
        {
            get
            {
                using (System.Security.Principal.WindowsIdentity identity = System.Security.Principal.WindowsIdentity.GetCurrent())
                    return new System.Security.Principal.WindowsPrincipal(identity)
                        .IsInRole(System.Security.Principal.WindowsBuiltInRole.Administrator);
            }
        }

        public static string LogPath
        {
            get
            {
                string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), Folder);
                Directory.CreateDirectory(folder);
                return Path.Combine(folder, "driver-install.log");
            }
        }

        public static InstallResult Install(out string message)
        {
            if (!IsAdministrator)
            {
                message = "Administrator rights are needed to install the gamepad driver.";
                return InstallResult.NeedsAdministrator;
            }
            if (!DriverPackage.IsEmbedded)
            {
                message = "This build does not contain the gamepad driver.";
                return InstallResult.PackageMissing;
            }
            if (WindowsBuild < MinimumBuild)
            {
                message = "The gamepad driver needs Windows 11. Audio and input work without it.";
                return InstallResult.Unsupported;
            }
            string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData), Folder, "driver");
            try
            {
                Log("install: extracting to " + folder);
                string path = DriverPackage.Extract(folder);
                Trust(Path.Combine(folder, "TandemPad.cer"));
                CreateDevice(path);
                if (!WaitForInterface(AppearanceTimeout))
                {
                    message = "The driver was installed, but the gamepad did not appear.";
                    Log(message);
                    return InstallResult.Failed;
                }
                message = "The gamepad driver is installed.";
                Log(message);
                return InstallResult.Installed;
            }
            catch (Exception error)
            {
                message = error.Message;
                Log("install failed: " + error);
                return InstallResult.Failed;
            }
        }

        public static InstallResult Uninstall(out string message)
        {
            if (!IsAdministrator)
            {
                message = "Administrator rights are needed to remove the gamepad driver.";
                return InstallResult.NeedsAdministrator;
            }
            try
            {
                for (int index = 0; index < 10; index++)
                    Execute("pnputil", "/remove-device \"" + Instance + index.ToString("0000") + "\"");
                foreach (string file in DriverPackages())
                    Execute("pnputil", "/delete-driver \"" + file + "\" /uninstall /force");
                RemoveCertificate();
                message = "The gamepad driver is removed.";
                Log(message);
                return InstallResult.Installed;
            }
            catch (Exception error)
            {
                message = error.Message;
                Log("uninstall failed: " + error);
                return InstallResult.Failed;
            }
        }

        public static int InstallElevated()
        {
            return Relaunch("--install-driver");
        }

        public static int UninstallElevated()
        {
            return Relaunch("--uninstall-driver");
        }

        public static bool IsCommand(string argument)
        {
            return argument == "--install-driver" || argument == "--uninstall-driver" || argument == "--driver-status";
        }

        public static int Run(string[] arguments)
        {
            bool quiet = Has(arguments, "--quiet");
            string command = arguments[0];
            if (command == "--driver-status")
            {
                bool present = DriverGamepad.IsInstalled;
                Log("status: " + (present ? "installed" : "missing"));
                return present ? 0 : 3;
            }
            string message;
            InstallResult result = command == "--install-driver" ? Install(out message) : Uninstall(out message);
            if (!quiet) MessageBox(result, message);
            return ExitCode(result);
        }

        static int ExitCode(InstallResult result)
        {
            switch (result)
            {
                case InstallResult.Installed: return 0;
                case InstallResult.NeedsAdministrator: return 2;
                case InstallResult.PackageMissing: return 4;
                case InstallResult.Unsupported: return 5;
                default: return 1;
            }
        }

        static int Relaunch(string arguments)
        {
            ProcessStartInfo info = new ProcessStartInfo(Process.GetCurrentProcess().MainModule.FileName, arguments);
            info.UseShellExecute = true;
            info.Verb = "runas";
            try
            {
                using (Process process = Process.Start(info))
                {
                    process.WaitForExit();
                    return process.ExitCode;
                }
            }
            catch (Win32Exception)
            {
                return 2;
            }
        }

        static void MessageBox(InstallResult result, string message)
        {
            System.Windows.Forms.MessageBoxIcon icon = result == InstallResult.Installed
                ? System.Windows.Forms.MessageBoxIcon.Information : System.Windows.Forms.MessageBoxIcon.Warning;
            System.Windows.Forms.MessageBox.Show(message, "TandemDesk", System.Windows.Forms.MessageBoxButtons.OK, icon);
        }

        static void Trust(string path)
        {
            Execute("certutil", "-addstore -f Root \"" + path + "\"");
            Execute("certutil", "-addstore -f TrustedPublisher \"" + path + "\"");
        }

        static void RemoveCertificate()
        {
            Execute("certutil", "-delstore Root \"" + Subject + "\"");
            Execute("certutil", "-delstore TrustedPublisher \"" + Subject + "\"");
        }

        static void CreateDevice(string path)
        {
            Guid classGuid;
            int required;
            StringBuilder className = new StringBuilder(256);
            if (!SetupDiGetINFClass(path, out classGuid, className, className.Capacity, out required))
                throw new InvalidOperationException("The driver package is not readable: " + LastError());
            IntPtr set = SetupDiCreateDeviceInfoList(ref classGuid, IntPtr.Zero);
            if (set == Invalid) throw new InvalidOperationException("Cannot open the device list: " + LastError());
            try
            {
                DeviceInfo device = new DeviceInfo();
                device.Size = Marshal.SizeOf(typeof(DeviceInfo));
                if (!SetupDiCreateDeviceInfo(set, className.ToString(), ref classGuid, Description, IntPtr.Zero, GenerateId, ref device))
                    throw new InvalidOperationException("Cannot create the gamepad device: " + LastError());
                byte[] value = Encoding.Unicode.GetBytes(HardwareId + "\0\0");
                if (!SetupDiSetDeviceRegistryProperty(set, ref device, HardwareIdProperty, value, value.Length))
                    throw new InvalidOperationException("Cannot name the gamepad device: " + LastError());
                if (!SetupDiCallClassInstaller(RegisterDevice, set, ref device))
                    throw new InvalidOperationException("Cannot register the gamepad device: " + LastError());
            }
            finally
            {
                SetupDiDestroyDeviceInfoList(set);
            }
            bool reboot;
            if (!UpdateDriverForPlugAndPlayDevices(IntPtr.Zero, HardwareId, path, ForceInstall | NonInteractive, out reboot))
                throw new InvalidOperationException("Windows refused the gamepad driver: " + LastError());
            if (reboot) Log("install: Windows asks for a restart");
        }

        static bool WaitForInterface(TimeSpan timeout)
        {
            Stopwatch clock = Stopwatch.StartNew();
            while (clock.Elapsed < timeout)
            {
                if (DriverGamepad.IsInstalled) return true;
                Thread.Sleep(250);
            }
            return DriverGamepad.IsInstalled;
        }

        static string[] DriverPackages()
        {
            string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "Inf");
            string[] found = Directory.GetFiles(folder, "oem*.inf");
            System.Collections.Generic.List<string> packages = new System.Collections.Generic.List<string>();
            foreach (string file in found)
            {
                string text;
                try { text = File.ReadAllText(file); }
                catch (IOException) { continue; }
                if (text.IndexOf(HardwareId, StringComparison.OrdinalIgnoreCase) >= 0) packages.Add(file);
            }
            return packages.ToArray();
        }

        static int Execute(string file, string arguments)
        {
            ProcessStartInfo info = new ProcessStartInfo(file, arguments);
            info.UseShellExecute = false;
            info.CreateNoWindow = true;
            info.RedirectStandardOutput = true;
            info.RedirectStandardError = true;
            using (Process process = Process.Start(info))
            {
                string output = process.StandardOutput.ReadToEnd();
                string error = process.StandardError.ReadToEnd();
                process.WaitForExit();
                Log(file + " " + arguments + ": " + process.ExitCode);
                if (output.Trim().Length > 0) Log(output.Trim());
                if (error.Trim().Length > 0) Log(error.Trim());
                return process.ExitCode;
            }
        }

        static bool Has(string[] arguments, string flag)
        {
            foreach (string argument in arguments)
                if (argument == flag) return true;
            return false;
        }

        static string LastError()
        {
            int code = Marshal.GetLastWin32Error();
            return code + " " + new Win32Exception(code).Message;
        }

        public static void Log(string text)
        {
            try
            {
                File.AppendAllText(LogPath, DateTime.Now.ToString("yyyy-MM-dd HH:mm:ss") + " " + text + Environment.NewLine);
            }
            catch (IOException) { }
            catch (UnauthorizedAccessException) { }
        }
    }
}
