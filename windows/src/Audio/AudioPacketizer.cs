using System;
using System.Diagnostics;
using TandemDesk.Network;

namespace TandemDesk.Audio
{
    // Audio packetizer
    class AudioPacketizer
    {
        public const int HeaderSize = 20;
        public const int FramesPerPacket = 180;
        public const int PacketSize = HeaderSize + FramesPerPacket * BytesPerFrame;
        const int BytesPerFrame = 8;
        const int HistoryLength = 4096;
        const byte Version = 1;
        const byte FloatFormat = 3;
        const int RepeatDelayPerSecond = 50;
        static readonly TimeSpan IdleDelay = TimeSpan.FromMilliseconds(30);

        readonly Action<byte[]> send;
        readonly uint repeatDelay;
        readonly uint stream = BitConverter.ToUInt32(Guid.NewGuid().ToByteArray(), 0);
        readonly byte[][] history = new byte[HistoryLength][];
        readonly byte[] packet = new byte[PacketSize];
        uint sequence;
        uint repeated;
        int filled;
        readonly Stopwatch sinceLastPacket = Stopwatch.StartNew();

        public int ResentPackets { get; private set; }

        public AudioPacketizer(int rate, Action<byte[]> send)
        {
            this.send = send;
            repeatDelay = (uint)Math.Max(1, rate / RepeatDelayPerSecond / FramesPerPacket);
            Wire.Magic.CopyTo(packet, 0);
            packet[4] = Version;
            packet[5] = FloatFormat;
            BitConverter.GetBytes((ushort)FramesPerPacket).CopyTo(packet, 6);
            BitConverter.GetBytes((uint)rate).CopyTo(packet, 8);
            BitConverter.GetBytes(stream).CopyTo(packet, 16);
        }

        public void Add(float left, float right)
        {
            int offset = HeaderSize + filled * BytesPerFrame;
            Write(offset, left);
            Write(offset + 4, right);
            if (++filled < FramesPerPacket) return;
            Emit();
        }

        public void FlushWhenIdle()
        {
            if (sinceLastPacket.Elapsed < IdleDelay) return;
            while (repeated < sequence) Repeat();
        }

        public void Resend(uint requestedStream, uint number)
        {
            if (requestedStream != stream || number >= sequence || sequence - number > HistoryLength) return;
            send(history[number % HistoryLength]);
            ResentPackets++;
        }

        void Emit()
        {
            BitConverter.GetBytes(sequence).CopyTo(packet, 12);
            byte[] sent = (byte[])packet.Clone();
            history[sequence % HistoryLength] = sent;
            send(sent);
            sequence++;
            filled = 0;
            sinceLastPacket.Restart();
            while (sequence - repeated > repeatDelay) Repeat();
        }

        void Repeat()
        {
            send(history[repeated % HistoryLength]);
            repeated++;
        }

        unsafe void Write(int offset, float value)
        {
            uint bits = *(uint*)&value;
            packet[offset] = (byte)bits;
            packet[offset + 1] = (byte)(bits >> 8);
            packet[offset + 2] = (byte)(bits >> 16);
            packet[offset + 3] = (byte)(bits >> 24);
        }
    }
}
