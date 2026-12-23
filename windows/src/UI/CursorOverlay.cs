using System;
using System.Drawing;
using System.Drawing.Drawing2D;
using System.Runtime.InteropServices;
using System.Windows.Forms;

namespace TandemDesk.UI
{
    // Software pointer shown while the Mac controls the PC.
    // Windows does not draw the system pointer on a PC with no mouse attached.
    class CursorOverlay : IDisposable
    {
        const int WsExTransparent = 0x00000020;
        const int WsExToolWindow = 0x00000080;
        const int WsExLayered = 0x00080000;
        const int WsExNoActivate = 0x08000000;
        const int SwpNoSize = 0x0001;
        const int SwpNoMove = 0x0002;
        const int SwpNoActivate = 0x0010;
        const int SwShowNoActivate = 4;
        const int SwHide = 0;
        const int PointerSize = 24;
        const int CursorShowing = 0x0001;
        static readonly IntPtr TopMost = new IntPtr(-1);

        [StructLayout(LayoutKind.Sequential)]
        struct CursorPoint
        {
            public int X;
            public int Y;
        }

        [StructLayout(LayoutKind.Sequential)]
        struct CursorInfo
        {
            public int Size;
            public int Flags;
            public IntPtr Handle;
            public CursorPoint Position;
        }

        [DllImport("user32.dll")]
        static extern bool GetCursorPos(out CursorPoint point);

        [DllImport("user32.dll")]
        static extern bool GetCursorInfo(ref CursorInfo info);

        [DllImport("user32.dll")]
        static extern bool SetWindowPos(IntPtr window, IntPtr after, int x, int y, int width, int height, uint flags);

        [DllImport("user32.dll")]
        static extern bool ShowWindow(IntPtr window, int command);

        readonly PointerForm form = new PointerForm();
        readonly Timer topmostTimer = new Timer();
        IntPtr handle;
        int x;
        int y;
        bool shown;
        volatile bool visible;

        public CursorOverlay()
        {
            form.AutoScaleMode = AutoScaleMode.None;
            form.BackColor = Color.Magenta;
            form.FormBorderStyle = FormBorderStyle.None;
            form.ShowInTaskbar = false;
            form.StartPosition = FormStartPosition.Manual;
            form.Size = new Size(PointerSize, PointerSize);
            form.TopMost = true;
            form.TransparencyKey = Color.Magenta;
            form.Paint += Paint;
            topmostTimer.Interval = 100;
            topmostTimer.Tick += delegate { Raise(); };
        }

        public bool Visible
        {
            get { return visible; }
            set
            {
                if (visible == value) return;
                visible = value;
                Update();
            }
        }

        public void Prepare()
        {
            if (handle != IntPtr.Zero) return;
            handle = form.Handle;
            topmostTimer.Start();
        }

        public void Follow()
        {
            Update();
        }

        void Raise()
        {
            Update();
        }

        void Update()
        {
            if (!visible || handle == IntPtr.Zero || SystemCursorVisible())
            {
                if (shown)
                {
                    shown = false;
                    ShowWindow(handle, SwHide);
                }
                return;
            }
            CursorPoint cursor;
            if (!GetCursorPos(out cursor)) return;
            if (!shown)
            {
                shown = true;
                ShowWindow(handle, SwShowNoActivate);
            }
            if (cursor.X != x || cursor.Y != y)
            {
                x = cursor.X;
                y = cursor.Y;
                SetWindowPos(handle, TopMost, x, y, 0, 0, SwpNoSize | SwpNoActivate);
            }
            else
                SetWindowPos(handle, TopMost, 0, 0, 0, 0, SwpNoMove | SwpNoSize | SwpNoActivate);
        }

        static bool SystemCursorVisible()
        {
            CursorInfo info = new CursorInfo();
            info.Size = Marshal.SizeOf(typeof(CursorInfo));
            return GetCursorInfo(ref info) && (info.Flags & CursorShowing) != 0;
        }

        void Paint(object sender, PaintEventArgs e)
        {
            e.Graphics.SmoothingMode = SmoothingMode.AntiAlias;
            PointF[] shape = new PointF[]
            {
                new PointF(1.5f, 1.5f),
                new PointF(1.5f, 17.5f),
                new PointF(5.5f, 13.5f),
                new PointF(8.5f, 21.5f),
                new PointF(11.5f, 20f),
                new PointF(8.5f, 12f),
                new PointF(13.5f, 12f)
            };
            using (GraphicsPath path = new GraphicsPath())
            using (SolidBrush fill = new SolidBrush(Color.White))
            using (Pen outline = new Pen(Color.Black, 1.6f))
            {
                path.AddPolygon(shape);
                path.CloseFigure();
                outline.LineJoin = LineJoin.Round;
                e.Graphics.FillPath(fill, path);
                e.Graphics.DrawPath(outline, path);
            }
        }

        public void Dispose()
        {
            topmostTimer.Stop();
            topmostTimer.Dispose();
            form.Dispose();
        }

        class PointerForm : Form
        {
            protected override bool ShowWithoutActivation
            {
                get { return true; }
            }

            protected override CreateParams CreateParams
            {
                get
                {
                    CreateParams cp = base.CreateParams;
                    cp.ExStyle |= WsExTransparent | WsExToolWindow | WsExLayered | WsExNoActivate;
                    return cp;
                }
            }
        }
    }
}
