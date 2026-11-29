using System;
using System.Runtime.InteropServices;

namespace TandemDesk.Audio
{
    // Loopback capture
    class LoopbackCapture : IDisposable
    {
        const int RenderFlow = 0;
        const int ConsoleRole = 0;
        const int ShareMode = 0;
        const int AllContexts = 23;
        const uint LoopbackFlag = 0x00020000;
        const uint DiscontinuityFlag = 0x1;
        const uint SilentFlag = 0x2;
        const long BufferDuration = 2000000;

        readonly IMMDeviceEnumerator enumerator;
        readonly string deviceId;
        IAudioClient client;
        IAudioCaptureClient capture;
        byte[] data = new byte[0];
        bool hasData;

        public MixFormat Format { get; private set; }
        public int Glitches { get; private set; }

        public LoopbackCapture()
        {
            enumerator = (IMMDeviceEnumerator)new MMDeviceEnumeratorClass();
            IMMDevice device = DefaultDevice();
            try
            {
                Check(device.GetId(out deviceId));
                Open(device);
            }
            catch
            {
                Dispose();
                throw;
            }
            finally { Marshal.ReleaseComObject(device); }
        }

        public bool IsDefaultDeviceChanged()
        {
            IMMDevice device = DefaultDevice();
            try
            {
                string current;
                Check(device.GetId(out current));
                return current != deviceId;
            }
            finally { Marshal.ReleaseComObject(device); }
        }

        public void Drain(Action<byte[], int, bool> consume)
        {
            uint available;
            Check(capture.GetNextPacketSize(out available));
            while (available > 0)
            {
                IntPtr pointer;
                uint frames, flags;
                ulong devicePosition, timestamp;
                Check(capture.GetBuffer(out pointer, out frames, out flags, out devicePosition, out timestamp));
                int length = (int)frames * Format.BlockAlign;
                if (data.Length < length) data = new byte[length];
                bool isSilent = (flags & SilentFlag) != 0;
                if (!isSilent) Marshal.Copy(pointer, data, 0, length);
                Check(capture.ReleaseBuffer(frames));
                if (hasData && (flags & DiscontinuityFlag) != 0) Glitches++;
                hasData = true;
                consume(data, (int)frames, isSilent);
                Check(capture.GetNextPacketSize(out available));
            }
        }

        public void Dispose()
        {
            if (client != null)
            {
                client.Stop();
                Marshal.ReleaseComObject(client);
                client = null;
            }
            if (capture != null)
            {
                Marshal.ReleaseComObject(capture);
                capture = null;
            }
            Marshal.ReleaseComObject(enumerator);
        }

        void Open(IMMDevice device)
        {
            Guid clientId = typeof(IAudioClient).GUID;
            object activated;
            Check(device.Activate(ref clientId, AllContexts, IntPtr.Zero, out activated));
            client = (IAudioClient)activated;

            IntPtr format;
            Check(client.GetMixFormat(out format));
            try
            {
                Format = MixFormat.Read(format);
                Check(client.Initialize(ShareMode, LoopbackFlag, BufferDuration, 0, format, IntPtr.Zero));
            }
            finally { Marshal.FreeCoTaskMem(format); }

            Guid captureId = typeof(IAudioCaptureClient).GUID;
            object service;
            Check(client.GetService(ref captureId, out service));
            capture = (IAudioCaptureClient)service;
            Check(client.Start());
        }

        IMMDevice DefaultDevice()
        {
            IMMDevice device;
            Check(enumerator.GetDefaultAudioEndpoint(RenderFlow, ConsoleRole, out device));
            return device;
        }

        static void Check(int result)
        {
            if (result < 0) Marshal.ThrowExceptionForHR(result);
        }
    }
}
