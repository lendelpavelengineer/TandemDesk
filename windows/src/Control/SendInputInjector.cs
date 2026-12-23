using System;
using System.Runtime.InteropServices;

namespace TandemDesk.Control
{
    // Send input injector
    class SendInputInjector : IInputInjector
    {
        readonly Action afterMove;

        public SendInputInjector(Action afterMove)
        {
            this.afterMove = afterMove;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct MouseInput
        {
            public int X;
            public int Y;
            public int Data;
            public uint Flags;
            public uint Time;
            public IntPtr Extra;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct KeyInput
        {
            public ushort Virtual;
            public ushort Scan;
            public uint Flags;
            public uint Time;
            public IntPtr Extra;
        }

        [StructLayout(LayoutKind.Explicit)]
        struct Union
        {
            [FieldOffset(0)] public MouseInput Mouse;
            [FieldOffset(0)] public KeyInput Key;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct Input
        {
            public uint Type;
            public Union Data;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct Point
        {
            public int X;
            public int Y;
        }

        const uint MouseType = 0;
        const uint KeyboardType = 1;
        const uint MoveFlag = 0x0001;
        const uint WheelFlag = 0x0800;
        const uint HorizontalWheelFlag = 0x1000;
        const uint VirtualDesktopFlag = 0x4000;
        const uint AbsoluteFlag = 0x8000;
        const uint ExtendedKeyFlag = 0x0001;
        const uint KeyUpFlag = 0x0002;
        const uint ScanCodeFlag = 0x0008;
        const int DesktopLeft = 76;
        const int DesktopTop = 77;
        const int DesktopWidth = 78;
        const int DesktopHeight = 79;
        const long AbsoluteRange = 65536;

        [DllImport("user32.dll")]
        static extern uint SendInput(uint count, Input[] inputs, int size);

        [DllImport("user32.dll")]
        static extern bool GetCursorPos(out Point point);

        [DllImport("user32.dll")]
        static extern int GetSystemMetrics(int index);

        public void Move(int x, int y)
        {
            Point cursor;
            if (!GetCursorPos(out cursor)) return;
            int width = GetSystemMetrics(DesktopWidth), height = GetSystemMetrics(DesktopHeight);
            if (width <= 0 || height <= 0) return;
            long targetX = Math.Max(0, Math.Min(width - 1, cursor.X + x - GetSystemMetrics(DesktopLeft)));
            long targetY = Math.Max(0, Math.Min(height - 1, cursor.Y + y - GetSystemMetrics(DesktopTop)));
            Mouse(Absolute(targetX, width), Absolute(targetY, height), 0, MoveFlag | AbsoluteFlag | VirtualDesktopFlag);
            if (afterMove != null) afterMove();
        }

        public void Button(int button, bool isDown)
        {
            uint[] pressed = { 0x0002, 0x0008, 0x0020, 0x0080, 0x0080 };
            int extraButton = button == 3 ? 1 : button == 4 ? 2 : 0;
            Mouse(0, 0, extraButton, isDown ? pressed[button] : pressed[button] << 1);
        }

        public void Wheel(int vertical, int horizontal)
        {
            if (vertical != 0) Mouse(0, 0, vertical, WheelFlag);
            if (horizontal != 0) Mouse(0, 0, horizontal, HorizontalWheelFlag);
        }

        public void Key(int scanCode, bool isExtended, bool isDown)
        {
            Input input = new Input();
            input.Type = KeyboardType;
            input.Data.Key.Scan = (ushort)scanCode;
            input.Data.Key.Flags = ScanCodeFlag | (isExtended ? ExtendedKeyFlag : 0) | (isDown ? 0 : KeyUpFlag);
            Send(input);
        }

        static int Absolute(long position, int size)
        {
            return (int)((position * AbsoluteRange + size - 1) / size);
        }

        static void Mouse(int x, int y, int data, uint flags)
        {
            Input input = new Input();
            input.Type = MouseType;
            input.Data.Mouse.X = x;
            input.Data.Mouse.Y = y;
            input.Data.Mouse.Data = data;
            input.Data.Mouse.Flags = flags;
            Send(input);
        }

        static void Send(Input input)
        {
            SendInput(1, new Input[] { input }, Marshal.SizeOf(typeof(Input)));
        }
    }
}
