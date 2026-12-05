using System;
using System.Diagnostics;
using System.Net;
using System.Threading;
using TandemDesk.Audio;
using TandemDesk.Control;
using TandemDesk.Network;

namespace TandemDesk.Tests
{
    // Integration peers
    static class IntegrationPeers
    {
        public static void StreamAudio(string host, int port, double seconds, int rate)
        {
            using (ReceiverLink link = new ReceiverLink(port, Dns.GetHostAddresses(host)[0]))
            {
                AudioPacketizer packetizer = new AudioPacketizer(rate, link.SendToPeer);
                link.ResendRequested += packetizer.Resend;
                Stopwatch discovery = Stopwatch.StartNew();
                while (link.PeerName == null && discovery.Elapsed.TotalSeconds < 5) Pause(link);
                Stopwatch clock = Stopwatch.StartNew();
                long frame = 0;
                long total = (long)(seconds * rate);
                while (frame < total || clock.Elapsed.TotalSeconds < seconds + 1.5)
                {
                    long due = Math.Min(total, (long)(clock.Elapsed.TotalSeconds * rate));
                    for (; frame < due; frame++)
                    {
                        float value = Signal(frame);
                        packetizer.Add(value, -value * 0.5f);
                    }
                    packetizer.FlushWhenIdle();
                    Pause(link);
                }
                Console.WriteLine("sent frames=" + frame + " resent=" + packetizer.ResentPackets);
            }
        }

        public static void AcceptControl(string host, int port, string code, double seconds)
        {
            Status status = new Status();
            status.MacAddress = Dns.GetHostAddresses(host)[0];
            RecordingInjector injector = new RecordingInjector();
            injector.Written = Report;
            RecordingGamepad gamepad = new RecordingGamepad();
            gamepad.Written = Report;
            new ControlClient(status, injector, gamepad, PairingCode.Parse(code), port).Start();
            ControlState? last = null;
            Stopwatch clock = Stopwatch.StartNew();
            while (clock.Elapsed.TotalSeconds < seconds)
            {
                if (status.Control != last)
                {
                    last = status.Control;
                    Report("state " + last);
                }
                Thread.Sleep(20);
            }
        }

        static void Pause(ReceiverLink link)
        {
            link.Poll();
            Thread.Sleep(2);
        }

        static float Signal(long frame)
        {
            uint hash = unchecked((uint)frame * 2654435761u);
            return (hash & 0xFFFFFF) / 16777216f - 0.5f;
        }

        static void Report(string text)
        {
            Console.WriteLine(text);
            Console.Out.Flush();
        }
    }
}
