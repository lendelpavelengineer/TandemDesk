using System;

namespace TandemDesk.Control
{
    // Message type
    enum MessageType : byte
    {
        Move = 1,
        Button = 2,
        Wheel = 3,
        Key = 4,
        Enter = 5,
        Leave = 6,
        Ping = 7,
        Pong = 8,
        PadButtons = 9,
        PadLeftStick = 10,
        PadRightStick = 11,
        PadDetach = 12
    }

    // Control message
    struct ControlMessage
    {
        public const int Size = 5;

        public readonly MessageType Type;
        public readonly short First;
        public readonly short Second;

        public ControlMessage(MessageType type, short first, short second)
        {
            Type = type;
            First = first;
            Second = second;
        }

        public static ControlMessage Parse(byte[] data)
        {
            return new ControlMessage((MessageType)data[0], BitConverter.ToInt16(data, 1), BitConverter.ToInt16(data, 3));
        }

        public byte[] ToBytes()
        {
            byte[] data = new byte[Size];
            data[0] = (byte)Type;
            BitConverter.GetBytes(First).CopyTo(data, 1);
            BitConverter.GetBytes(Second).CopyTo(data, 3);
            return data;
        }
    }
}
