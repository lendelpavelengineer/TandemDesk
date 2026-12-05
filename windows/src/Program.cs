using System;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading;
using System.Windows.Forms;
using Microsoft.Win32;
using TandemDesk.Audio;
using TandemDesk.Control;
using TandemDesk.Network;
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
        static void Main(string[] arguments)
        {
            bool isFirstInstance;
            using (new Mutex(true, "TandemDesk", out isFirstInstance))
            {
                EnableDpiAwareness();
                Application.EnableVisualStyles();
                if (!isFirstInstance)
                {
                    MessageBox.Show("TandemDesk is already running. Look for its icon next to the clock.", "TandemDesk");
                    return;
                }
                Run(arguments);
            }
        }

        static void Run(string[] arguments)
        {
            Settings settings = new Settings();
            IPAddress address = settings.MacAddress;
            if (arguments.Length > 0 && !Wire.TryParseAddress(arguments[0], out address))
            {
                MessageBox.Show("Usage: TandemDesk.exe [Mac IP address]", "TandemDesk");
                return;
            }
            Status status = new Status();
            AudioStreamer streamer = new AudioStreamer(status, address);
            ControlClient control = new ControlClient(status, new SendInputInjector(), new DriverGamepad(status),
                settings.PairingCode, Wire.Port);
            streamer.Start();
            control.Start();
            SystemEvents.SessionEnding += delegate { control.Stop(); };
            Application.Run(new TrayApplication(settings, status, streamer, control, address));
        }

        static void EnableDpiAwareness()
        {
            try { SetProcessDpiAwarenessContext(PerMonitorAwareV2); }
            catch (EntryPointNotFoundException) { SetProcessDPIAware(); }
        }
    }
}
