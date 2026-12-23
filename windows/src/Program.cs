using System;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;
using TandemDesk.Audio;
using TandemDesk.Control;
using TandemDesk.Network;
using TandemDesk.Setup;
using TandemDesk.UI;

namespace TandemDesk
{
    // Program
    static class Program
    {
        static readonly IntPtr PerMonitorAwareV2 = new IntPtr(-4);

        [DllImport("user32.dll")]
        static extern bool SetProcessDpiAwarenessContext(IntPtr context);

        [DllImport("user32.dll")]
        static extern bool SetProcessDPIAware();

        [STAThread]
        static int Main(string[] arguments)
        {
            if (arguments.Length > 0 && DriverInstall.IsCommand(arguments[0]))
                return DriverInstall.Run(arguments);
            bool isFirstInstance;
            using (new Mutex(true, "TandemDesk", out isFirstInstance))
            {
                EnableDpiAwareness();
                Application.EnableVisualStyles();
                if (!isFirstInstance)
                {
                    MessageBox.Show("TandemDesk is already running. Look for its icon next to the clock.", "TandemDesk");
                    return 1;
                }
                Run(arguments);
            }
            return 0;
        }

        static void Run(string[] arguments)
        {
            Settings settings = new Settings();
            AskForDriver(settings);
            IPAddress address = settings.MacAddress;
            if (arguments.Length > 0 && !Wire.TryParseAddress(arguments[0], out address))
            {
                MessageBox.Show("Usage: TandemDesk.exe [Mac IP address]", "TandemDesk");
                return;
            }
            Status status = new Status();
            CursorOverlay pointer = new CursorOverlay();
            pointer.Prepare();
            AudioStreamer streamer = new AudioStreamer(status, address);
            ControlClient control = new ControlClient(status, new SendInputInjector(pointer.Follow), new DriverGamepad(status),
                settings.PairingCode, Wire.Port);
            streamer.Start();
            control.Start();
            SystemEvents.SessionEnding += delegate { control.Stop(); };
            Application.Run(new TrayApplication(settings, status, streamer, control, address, pointer));
        }

        static void AskForDriver(Settings settings)
        {
            if (!DriverPackage.IsEmbedded || DriverGamepad.IsInstalled || settings.DriverPromptAnswered) return;
            settings.DriverPromptAnswered = true;
            DialogResult answer = MessageBox.Show(
                "Share the controllers connected to the Mac with this PC?\n\n" +
                "TandemDesk installs its own virtual gamepad driver. Windows asks for administrator rights once. " +
                "Audio, keyboard and mouse work without it.",
                "TandemDesk", MessageBoxButtons.YesNo, MessageBoxIcon.Question);
            if (answer == DialogResult.Yes) DriverInstall.InstallElevated();
        }

        static void EnableDpiAwareness()
        {
            try { SetProcessDpiAwarenessContext(PerMonitorAwareV2); }
            catch (EntryPointNotFoundException) { SetProcessDPIAware(); }
        }
    }
}
