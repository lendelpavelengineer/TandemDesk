using System;
using System.ComponentModel;
using System.Diagnostics;
using System.Net;
using System.Runtime.InteropServices;
using System.Threading;
using TandemDesk.Network;

namespace TandemDesk.Audio
{
    // Audio streamer
    class AudioStreamer
    {
        const int PollDelay = 2;
        const int RetryDelay = 1000;
        static readonly TimeSpan DeviceCheckInterval = TimeSpan.FromSeconds(1);

        readonly Status status;
        readonly object gate = new object();
        IPAddress address;
        bool isAddressChanged;

        [DllImport("winmm.dll")]
        static extern uint timeBeginPeriod(uint milliseconds);

        [DllImport("avrt.dll", CharSet = CharSet.Unicode)]
        static extern IntPtr AvSetMmThreadCharacteristics(string task, ref uint index);

        public AudioStreamer(Status status, IPAddress address)
        {
            this.status = status;
            UseAddress(address);
        }

        public void UseAddress(IPAddress address)
        {
            lock (gate)
            {
                this.address = address;
                isAddressChanged = true;
            }
        }

        public void Start()
        {
            Thread thread = new Thread(Run);
            thread.IsBackground = true;
            thread.SetApartmentState(ApartmentState.MTA);
            thread.Start();
        }

        void Run()
        {
            RaisePriority();
            while (true)
            {
                try { ServeLink(); }
                catch (Exception error) { Report(error); }
                Thread.Sleep(RetryDelay);
            }
        }

        void ServeLink()
        {
            IPAddress current;
            lock (gate)
            {
                current = address;
                isAddressChanged = false;
            }
            using (ReceiverLink link = new ReceiverLink(Wire.Port, current))
            {
                while (true)
                {
                    try { Stream(link); }
                    catch (Exception error)
                    {
                        Report(error);
                        Poll(link);
                        Thread.Sleep(RetryDelay);
                    }
                }
            }
        }

        void Report(Exception error)
        {
            status.CaptureFormat = null;
            status.AudioError = error.Message;
        }

        void Stream(ReceiverLink link)
        {
            using (LoopbackCapture capture = new LoopbackCapture())
            {
                Downmixer downmixer = new Downmixer(capture.Format);
                AudioPacketizer packetizer = new AudioPacketizer(capture.Format.Rate, link.SendToPeer);
                Action<uint, uint> resend = packetizer.Resend;
                link.ResendRequested += resend;
                status.CaptureFormat = capture.Format.ToString();
                status.AudioError = null;
                try
                {
                    DateTime lastDeviceCheck = DateTime.UtcNow;
                    while (true)
                    {
                        Poll(link);
                        capture.Drain((data, frames, isSilent) => Packetize(downmixer, packetizer, data, frames, isSilent));
                        packetizer.FlushWhenIdle();
                        status.ResentPackets = packetizer.ResentPackets;
                        status.CaptureGlitches = capture.Glitches;
                        if (DateTime.UtcNow - lastDeviceCheck >= DeviceCheckInterval)
                        {
                            lastDeviceCheck = DateTime.UtcNow;
                            if (capture.IsDefaultDeviceChanged()) return;
                        }
                        Thread.Sleep(PollDelay);
                    }
                }
                finally { link.ResendRequested -= resend; }
            }
        }

        void Poll(ReceiverLink link)
        {
            lock (gate)
            {
                if (isAddressChanged) link.Use(address);
                isAddressChanged = false;
            }
            link.Poll();
            status.MacName = link.PeerName;
            status.MacAddress = link.PeerAddress;
        }

        static void Packetize(Downmixer downmixer, AudioPacketizer packetizer, byte[] data, int frames, bool isSilent)
        {
            for (int frame = 0; frame < frames; frame++)
            {
                float left = 0, right = 0;
                if (!isSilent) downmixer.Mix(data, frame, out left, out right);
                packetizer.Add(left, right);
            }
        }

        static void RaisePriority()
        {
            timeBeginPeriod(1);
            try { Process.GetCurrentProcess().PriorityClass = ProcessPriorityClass.High; }
            catch (Win32Exception) { }
            uint taskIndex = 0;
            AvSetMmThreadCharacteristics("Pro Audio", ref taskIndex);
        }
    }
}
