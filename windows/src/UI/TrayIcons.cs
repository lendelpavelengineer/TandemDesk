using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;

namespace TandemDesk.UI
{
    // Tray icons
    static class TrayIcons
    {
        const int Size = 32;

        [DllImport("user32.dll")]
        static extern bool DestroyIcon(IntPtr handle);

        public static Icon Idle()
        {
            return Draw(Color.FromArgb(150, 150, 150), false);
        }

        public static Icon Active()
        {
            return Draw(Color.FromArgb(26, 115, 232), true);
        }

        static Icon Draw(Color color, bool hasWaves)
        {
            using (Bitmap bitmap = new Bitmap(Size, Size))
            {
                using (Graphics graphics = Graphics.FromImage(bitmap))
                using (SolidBrush brush = new SolidBrush(color))
                using (Pen pen = new Pen(color, 3))
                {
                    graphics.SmoothingMode = SmoothingMode.AntiAlias;
                    graphics.FillRectangle(brush, 2, 11, 7, 10);
                    graphics.FillPolygon(brush, new Point[] { new Point(8, 11), new Point(17, 3), new Point(17, 29), new Point(8, 21) });
                    if (hasWaves)
                    {
                        graphics.DrawArc(pen, 12, 9, 12, 14, -55, 110);
                        graphics.DrawArc(pen, 12, 3, 18, 26, -55, 110);
                    }
                }
                IntPtr handle = bitmap.GetHicon();
                Icon icon = (Icon)Icon.FromHandle(handle).Clone();
                DestroyIcon(handle);
                return icon;
            }
        }
    }
}
