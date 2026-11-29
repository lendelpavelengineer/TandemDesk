using System;
using System.Runtime.InteropServices;

namespace TandemDesk.Audio
{
    // Mix format
    class MixFormat
    {
        const int ExtensibleTag = 0xFFFE;
        const int IntegerTag = 1;
        const int FloatTag = 3;

        public int Channels { get; private set; }
        public int Rate { get; private set; }
        public int BlockAlign { get; private set; }
        public int Bits { get; private set; }
        public bool IsFloat { get; private set; }
        public int ChannelMask { get; private set; }

        public static MixFormat Read(IntPtr pointer)
        {
            MixFormat format = new MixFormat();
            int tag = (ushort)Marshal.ReadInt16(pointer, 0);
            format.Channels = (ushort)Marshal.ReadInt16(pointer, 2);
            format.Rate = Marshal.ReadInt32(pointer, 4);
            format.BlockAlign = (ushort)Marshal.ReadInt16(pointer, 12);
            format.Bits = (ushort)Marshal.ReadInt16(pointer, 14);
            if (tag == ExtensibleTag)
            {
                format.ChannelMask = Marshal.ReadInt32(pointer, 20);
                tag = Marshal.ReadInt32(pointer, 24);
            }
            format.IsFloat = tag == FloatTag;
            bool isInteger = tag == IntegerTag && (format.Bits == 16 || format.Bits == 24 || format.Bits == 32);
            if (!isInteger && !(format.IsFloat && format.Bits == 32))
                throw new NotSupportedException("Unsupported mix format: tag " + tag + ", " + format.Bits + " bit");
            return format;
        }

        public float Sample(byte[] data, int frame, int channel)
        {
            int offset = frame * BlockAlign + channel * (Bits / 8);
            if (IsFloat) return BitConverter.ToSingle(data, offset);
            if (Bits == 16) return BitConverter.ToInt16(data, offset) / 32768f;
            if (Bits == 24) return ((data[offset] << 8) | (data[offset + 1] << 16) | (data[offset + 2] << 24)) / 2147483648f;
            return BitConverter.ToInt32(data, offset) / 2147483648f;
        }

        public override string ToString()
        {
            return Rate + " Hz, " + Channels + " ch, " + Bits + (IsFloat ? "-bit float" : "-bit");
        }
    }
}
