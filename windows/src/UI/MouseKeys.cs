using System;
using System.Runtime.InteropServices;

namespace TandemDesk.UI
{
    // Mouse Keys
    class MouseKeys
    {
        const uint GetMouseKeys = 0x0036;
        const uint SetMouseKeys = 0x0037;
        const uint MouseKeysOn = 0x0001;

        [StructLayout(LayoutKind.Sequential)]
        struct MouseKeysInfo
        {
            public uint Size;
            public uint Flags;
            public uint MaximumSpeed;
            public uint TimeToMaximumSpeed;
            public uint ControlSpeed;
            public uint Reserved1;
            public uint Reserved2;
        }

        [DllImport("user32.dll", SetLastError = true)]
        static extern bool SystemParametersInfo(uint action, uint parameter, ref MouseKeysInfo info, uint update);

        static bool saved;
        static MouseKeysInfo previous;

        public static void Enable()
        {
            if (saved) return;
            MouseKeysInfo info = new MouseKeysInfo();
            info.Size = (uint)Marshal.SizeOf(typeof(MouseKeysInfo));
            if (!SystemParametersInfo(GetMouseKeys, info.Size, ref info, 0)) return;
            previous = info;
            saved = true;
            info.Flags |= MouseKeysOn;
            SystemParametersInfo(SetMouseKeys, info.Size, ref info, 0);
        }

        public static void Restore()
        {
            if (!saved) return;
            saved = false;
            MouseKeysInfo info = previous;
            SystemParametersInfo(SetMouseKeys, info.Size, ref info, 0);
        }
    }
}
