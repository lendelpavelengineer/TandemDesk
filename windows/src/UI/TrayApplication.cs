using System;
using System.Drawing;
using System.Net;
using System.Windows.Forms;
using TandemDesk.Audio;
using TandemDesk.Control;
using TandemDesk.Network;
using TandemDesk.Setup;

namespace TandemDesk.UI
{
    // Tray application
    class TrayApplication : ApplicationContext
    {
        readonly Settings settings;
        readonly Status status;
        readonly AudioStreamer streamer;
        readonly ControlClient control;
        readonly NotifyIcon icon = new NotifyIcon();
        readonly ToolStripMenuItem audioLine = Label();
        readonly ToolStripMenuItem formatLine = Label();
        readonly ToolStripMenuItem statisticsLine = Label();
        readonly ToolStripMenuItem controlLine = Label();
        readonly ToolStripMenuItem gamepadLine = Label();
        readonly ToolStripMenuItem driver = new ToolStripMenuItem("Install the gamepad driver...");
        readonly ToolStripMenuItem automatic = new ToolStripMenuItem("Find the Mac automatically");
        readonly ToolStripMenuItem manual = new ToolStripMenuItem();
        readonly ToolStripMenuItem startup = new ToolStripMenuItem("Start with Windows");
        readonly Icon idleIcon = TrayIcons.Idle();
        readonly Icon activeIcon = TrayIcons.Active();
        readonly Timer timer = new Timer();
        readonly CursorOverlay pointer;
        IPAddress address;
        bool isAsking;

        public TrayApplication(Settings settings, Status status, AudioStreamer streamer, ControlClient control, IPAddress address, CursorOverlay pointer)
        {
            this.settings = settings;
            this.status = status;
            this.streamer = streamer;
            this.control = control;
            this.address = address;
            this.pointer = pointer;
            pointer.Prepare();
            status.PointerChanged += delegate
            {
                if (status.PointerActive) MouseKeys.Enable();
                else MouseKeys.Restore();
                pointer.Visible = status.PointerActive;
            };
            if (status.PointerActive) MouseKeys.Enable();
            pointer.Visible = status.PointerActive;
            icon.ContextMenuStrip = BuildMenu();
            Render();
            icon.Visible = true;
            string hint = settings.PairingCode == null
                ? "Right-click the icon next to the clock and enter the pairing code from the Mac."
                : "Running next to the clock.";
            icon.ShowBalloonTip(4000, "TandemDesk", hint, ToolTipIcon.Info);
            timer.Interval = 1000;
            timer.Tick += delegate { Render(); };
            timer.Start();
        }

        ContextMenuStrip BuildMenu()
        {
            ContextMenuStrip menu = new ContextMenuStrip();
            ToolStripMenuItem pairing = new ToolStripMenuItem("Enter pairing code...");
            pairing.Click += delegate { AskOnce(AskPairingCode); };
            automatic.Click += delegate { UseAddress(null); };
            manual.Click += delegate { AskOnce(AskAddress); };
            startup.Click += delegate { settings.StartsWithWindows = !settings.StartsWithWindows; Render(); };
            driver.Click += delegate { AskOnce(InstallDriver); };
            menu.Items.AddRange(new ToolStripItem[]
            {
                audioLine, formatLine, statisticsLine, controlLine, gamepadLine, new ToolStripSeparator(),
                driver, pairing, automatic, manual, startup, new ToolStripSeparator()
            });
            menu.Items.Add("Quit", null, delegate { ExitThread(); });
            menu.Opening += delegate { driver.Visible = DriverPackage.IsEmbedded && !DriverGamepad.IsInstalled; Render(); };
            return menu;
        }

        void Render()
        {
            string mac = status.MacName;
            string error = status.AudioError;
            bool isSending = mac != null && error == null;
            if (error != null) audioLine.Text = "Audio error: " + error;
            else if (mac != null) audioLine.Text = "Sending audio to " + mac;
            else audioLine.Text = address != null ? "Waiting for " + address : "Searching for the Mac...";
            formatLine.Text = status.CaptureFormat != null ? status.CaptureFormat + ", sent as 32-bit float" : "No audio device";
            statisticsLine.Text = "Resent packets " + status.ResentPackets + ", capture glitches " + status.CaptureGlitches;
            controlLine.Text = "Keyboard and mouse: " + Describe(status.Control);
            gamepadLine.Text = "Controller: " + Describe(status.Gamepad);
            automatic.Checked = address == null;
            manual.Checked = address != null;
            manual.Text = address != null ? "Mac address: " + address + "..." : "Set the Mac address...";
            startup.Checked = settings.StartsWithWindows;
            pointer.Visible = status.PointerActive;
            icon.Icon = isSending ? activeIcon : idleIcon;
            icon.Text = isSending ? "TandemDesk: sending audio" : "TandemDesk: waiting";
        }

        void AskOnce(Action ask)
        {
            if (isAsking) return;
            isAsking = true;
            try { ask(); }
            finally { isAsking = false; }
        }

        void AskPairingCode()
        {
            string text = PromptDialog.Ask("Pairing code from the Mac", "");
            if (text == null) return;
            PairingCode code = PairingCode.Parse(text);
            if (code == null)
            {
                MessageBox.Show("This is not a pairing code. Copy all " + PairingCode.Length + " characters from the TandemDesk menu on the Mac.", "TandemDesk");
                return;
            }
            settings.PairingCode = code;
            control.UseCode(code);
        }

        void InstallDriver()
        {
            DialogResult answer = MessageBox.Show(
                "TandemDesk will install its own virtual gamepad driver, so the controllers connected to the Mac reach this PC.\n\n" +
                "Windows asks for administrator rights once. Audio, keyboard and mouse keep working while it happens.",
                "TandemDesk", MessageBoxButtons.OKCancel, MessageBoxIcon.Question);
            if (answer == DialogResult.OK) DriverInstall.InstallElevated();
        }

        void AskAddress()
        {
            string text = PromptDialog.Ask("Mac IP address", address != null ? address.ToString() : "");
            if (text == null) return;
            IPAddress value = null;
            if (text.Length > 0 && !Wire.TryParseAddress(text, out value))
            {
                MessageBox.Show("This is not a valid IP address: " + text, "TandemDesk");
                return;
            }
            UseAddress(value);
        }

        void UseAddress(IPAddress value)
        {
            address = value;
            settings.MacAddress = value;
            streamer.UseAddress(value);
            Render();
        }

        protected override void ExitThreadCore()
        {
            timer.Stop();
            pointer.Visible = false;
            pointer.Dispose();
            MouseKeys.Restore();
            control.Stop();
            icon.Visible = false;
            icon.Dispose();
            base.ExitThreadCore();
        }

        static ToolStripMenuItem Label()
        {
            ToolStripMenuItem item = new ToolStripMenuItem();
            item.Enabled = false;
            return item;
        }

        static string Describe(GamepadStatus gamepad)
        {
            switch (gamepad)
            {
                case GamepadStatus.Active: return "shared from the Mac";
                case GamepadStatus.DriverMissing: return "the gamepad driver is not installed";
                case GamepadStatus.Failed: return "the gamepad driver is not responding";
                default: return "none shared from the Mac";
            }
        }

        static string Describe(ControlState state)
        {
            switch (state)
            {
                case ControlState.Connected: return "connected";
                case ControlState.WaitingForMac: return "waiting for the Mac";
                case ControlState.Connecting: return "connecting";
                case ControlState.CodeRejected: return "pairing code rejected";
                case ControlState.ConnectionLost: return "connection lost";
                default: return "enter the pairing code";
            }
        }
    }
}
