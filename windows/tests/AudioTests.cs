using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using TandemDesk.Audio;

namespace TandemDesk.Tests
{
    // Audio tests
    static class AudioTests
    {
        const int Extensible = 0xFFFE;
        const int IntegerSamples = 1;
        const int FloatSamples = 3;

        public static void Run()
        {
            ReadsIntegerFormats();
            KeepsStereoUntouched();
            DownmixesSurroundWithoutClipping();
            PacketizesRepeatsAndResends();
        }

        static MixFormat Format(int bits, int channels, int samples, int mask)
        {
            IntPtr pointer = Marshal.AllocHGlobal(40);
            for (int i = 0; i < 40; i++) Marshal.WriteByte(pointer, i, 0);
            Marshal.WriteInt16(pointer, 0, unchecked((short)Extensible));
            Marshal.WriteInt16(pointer, 2, (short)channels);
            Marshal.WriteInt32(pointer, 4, 48000);
            Marshal.WriteInt16(pointer, 12, (short)(channels * bits / 8));
            Marshal.WriteInt16(pointer, 14, (short)bits);
            Marshal.WriteInt32(pointer, 20, mask);
            Marshal.WriteInt32(pointer, 24, samples);
            try { return MixFormat.Read(pointer); }
            finally { Marshal.FreeHGlobal(pointer); }
        }

        static void ReadsIntegerFormats()
        {
            foreach (int bits in new[] { 16, 24, 32 })
            {
                MixFormat format = Format(bits, 2, IntegerSamples, 3);
                byte[] data = new byte[format.BlockAlign];
                data[format.BlockAlign - 1] = 0xC0;
                Check.That("reads " + bits + " bit samples", format.Sample(data, 0, 1) == -0.5f);
            }
        }

        static void KeepsStereoUntouched()
        {
            byte[] data = new byte[8];
            BitConverter.GetBytes(0.123456789f).CopyTo(data, 0);
            BitConverter.GetBytes(-1.25f).CopyTo(data, 4);
            float left, right;
            new Downmixer(Format(32, 2, FloatSamples, 3)).Mix(data, 0, out left, out right);
            Check.That("stereo passes through bit for bit", left == 0.123456789f && right == -1.25f);
        }

        static void DownmixesSurroundWithoutClipping()
        {
            Downmixer downmixer = new Downmixer(Format(32, 8, FloatSamples, 0x63F));
            byte[] center = new byte[32];
            BitConverter.GetBytes(0.5f).CopyTo(center, 8);
            float left, right;
            downmixer.Mix(center, 0, out left, out right);
            Check.That("center goes to both sides", left == right && Math.Abs(left - 0.35355f) < 0.0001f);
            byte[] full = new byte[32];
            for (int channel = 0; channel < 8; channel++) BitConverter.GetBytes(1f).CopyTo(full, channel * 4);
            downmixer.Mix(full, 0, out left, out right);
            Check.That("full scale surround does not clip", left <= 1 && right <= 1);
        }

        static void PacketizesRepeatsAndResends()
        {
            List<byte[]> sent = new List<byte[]>();
            AudioPacketizer packetizer = new AudioPacketizer(48000, sent.Add);
            for (int frame = 0; frame < AudioPacketizer.FramesPerPacket * 8; frame++) packetizer.Add(0.25f, -0.25f);
            Check.That("packets have a fixed size", sent.TrueForAll(packet => packet.Length == AudioPacketizer.PacketSize));
            Check.That("packets are repeated after a delay", sent.Count == 11);
            Check.That("samples are stored as float32", BitConverter.ToSingle(sent[0], AudioPacketizer.HeaderSize) == 0.25f);
            uint stream = BitConverter.ToUInt32(sent[0], 16);
            int before = sent.Count;
            packetizer.Resend(stream, 2);
            packetizer.Resend(stream + 1, 2);
            packetizer.Resend(stream, 100);
            Check.That("only known packets are resent", sent.Count == before + 1 && BitConverter.ToUInt32(sent[before], 12) == 2);
        }
    }
}
