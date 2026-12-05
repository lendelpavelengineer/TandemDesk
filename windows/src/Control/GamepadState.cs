using System;
using System.Diagnostics;

namespace TandemDesk.Control
{
    // Gamepad state
    class GamepadState
    {
        public const int ReportSize = 17;

        const byte ReportId = 1;
        const int MiddleAxisX = 32768;
        const int MiddleAxisY = 32767;
        const int TriggerRange = 1023;
        const int Up = 1 << 11, Down = 1 << 12, Left = 1 << 13, Right = 1 << 14;
        static readonly TimeSpan SilenceLimit = TimeSpan.FromMilliseconds(500);
        static readonly int[] ReportBits = { 0, 1, 3, 4, 6, 7, 10, 11, 12, 13, 14 };

        readonly IGamepad gamepad;
        readonly Stopwatch sinceState = new Stopwatch();
        int buttons;
        int triggers;
        short leftX, leftY;

        public GamepadState(IGamepad gamepad)
        {
            this.gamepad = gamepad;
        }

        public bool Apply(ControlMessage message)
        {
            switch (message.Type)
            {
                case MessageType.PadButtons:
                    buttons = (ushort)message.First;
                    triggers = (ushort)message.Second;
                    return true;
                case MessageType.PadLeftStick:
                    leftX = message.First;
                    leftY = message.Second;
                    return true;
                case MessageType.PadRightStick:
                    sinceState.Restart();
                    gamepad.Submit(Report(message.First, message.Second));
                    return true;
                case MessageType.PadDetach:
                    Release();
                    return true;
                default:
                    return false;
            }
        }

        public void ReleaseIfSilent()
        {
            if (sinceState.IsRunning && sinceState.Elapsed > SilenceLimit) Release();
        }

        public void Release()
        {
            sinceState.Reset();
            buttons = 0;
            triggers = 0;
            leftX = 0;
            leftY = 0;
            gamepad.Detach();
        }

        byte[] Report(short rightX, short rightY)
        {
            byte[] report = new byte[ReportSize];
            report[0] = ReportId;
            Write(report, 1, leftX + MiddleAxisX);
            Write(report, 3, MiddleAxisY - leftY);
            Write(report, 5, rightX + MiddleAxisX);
            Write(report, 7, MiddleAxisY - rightY);
            Write(report, 9, (triggers & 0xFF) * TriggerRange / 255);
            Write(report, 11, (triggers >> 8) * TriggerRange / 255);
            report[13] = Hat(buttons);
            int pressed = 0;
            for (int i = 0; i < ReportBits.Length; i++)
                if ((buttons & (1 << i)) != 0) pressed |= 1 << ReportBits[i];
            Write(report, 14, pressed);
            return report;
        }

        static void Write(byte[] report, int offset, int value)
        {
            BitConverter.GetBytes((ushort)value).CopyTo(report, offset);
        }

        static byte Hat(int buttons)
        {
            int x = ((buttons & Right) != 0 ? 1 : 0) - ((buttons & Left) != 0 ? 1 : 0);
            int y = ((buttons & Up) != 0 ? 1 : 0) - ((buttons & Down) != 0 ? 1 : 0);
            if (y > 0) return (byte)(x > 0 ? 2 : x < 0 ? 8 : 1);
            if (y < 0) return (byte)(x > 0 ? 4 : x < 0 ? 6 : 5);
            return (byte)(x > 0 ? 3 : x < 0 ? 7 : 0);
        }
    }
}
