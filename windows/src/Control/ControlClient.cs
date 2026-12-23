using System;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Security.Cryptography;
using System.Threading;

namespace TandemDesk.Control
{
    // Control client
    class ControlClient
    {
        const int ConnectTimeout = 3000;
        const int SilenceTimeout = 2000;
        const int SendTimeout = 1000;
        const int RetryDelay = 1000;
        const int StopTimeout = 2000;

        readonly Status status;
        readonly InputState input;
        readonly GamepadState gamepad;
        readonly int port;
        readonly ManualResetEvent stopRequested = new ManualResetEvent(false);
        readonly object gate = new object();
        Thread thread;
        PairingCode code;
        Socket connection;

        public ControlClient(Status status, IInputInjector injector, IGamepad gamepad, PairingCode code, int port)
        {
            this.status = status;
            this.code = code;
            this.port = port;
            input = new InputState(injector);
            this.gamepad = new GamepadState(gamepad);
        }

        public void UseCode(PairingCode newCode)
        {
            lock (gate)
            {
                code = newCode;
                status.Control = ControlState.Connecting;
                Disconnect();
            }
        }

        public void Start()
        {
            thread = new Thread(Run);
            thread.IsBackground = true;
            thread.Priority = ThreadPriority.Highest;
            thread.Start();
        }

        public void Stop()
        {
            lock (gate)
            {
                stopRequested.Set();
                Disconnect();
            }
            if (thread != null) thread.Join(StopTimeout);
        }

        void Disconnect()
        {
            if (connection != null) connection.Close();
        }

        void Run()
        {
            do
            {
                IPAddress address = status.MacAddress;
                PairingCode current;
                lock (gate) current = code;
                if (current == null) status.Control = ControlState.NeedsCode;
                else if (address == null) status.Control = ControlState.WaitingForMac;
                else Connect(address, current);
            }
            while (!stopRequested.WaitOne(RetryDelay));
        }

        void Connect(IPAddress address, PairingCode current)
        {
            if (status.Control == ControlState.NeedsCode || status.Control == ControlState.WaitingForMac)
                status.Control = ControlState.Connecting;
            try { Serve(address, current); }
            catch (PairingRejectedException) { status.Control = ControlState.CodeRejected; }
            catch (IOException) { Lose(); }
            catch (SocketException) { Lose(); }
            catch (ObjectDisposedException) { Lose(); }
            catch (CryptographicException) { Lose(); }
            finally
            {
                status.PointerActive = false;
                input.Release();
                gamepad.Release();
                lock (gate) connection = null;
            }
        }

        void Lose()
        {
            if (status.Control != ControlState.CodeRejected) status.Control = ControlState.ConnectionLost;
        }

        void Serve(IPAddress address, PairingCode current)
        {
            using (Socket socket = new Socket(AddressFamily.InterNetwork, SocketType.Stream, ProtocolType.Tcp))
            {
                lock (gate)
                {
                    if (stopRequested.WaitOne(0) || current != code) return;
                    connection = socket;
                }
                IAsyncResult pending = socket.BeginConnect(address, port, null, null);
                if (!pending.AsyncWaitHandle.WaitOne(ConnectTimeout)) throw new IOException("Connection timed out");
                socket.EndConnect(pending);
                socket.NoDelay = true;
                socket.ReceiveTimeout = SilenceTimeout;
                socket.SendTimeout = SendTimeout;
                using (NetworkStream stream = new NetworkStream(socket))
                {
                    Handshake session = Handshake.Perform(stream, current);
                    status.Control = ControlState.Connected;
                    while (address.Equals(status.MacAddress)) Receive(stream, session);
                    throw new IOException("The Mac address changed");
                }
            }
        }

        void Receive(Stream stream, Handshake session)
        {
            int length = BitConverter.ToUInt16(StreamReading.Exactly(stream, 2), 0);
            if (length > SecureChannel.MaximumFrame) throw new IOException("Frame is too long");
            byte[] data = session.Incoming.Open(StreamReading.Exactly(stream, length));
            if (data == null || data.Length != ControlMessage.Size) throw new IOException("Message is not authentic");
            ControlMessage message = ControlMessage.Parse(data);
            if (message.Type == MessageType.Enter) status.PointerActive = true;
            else if (message.Type == MessageType.Leave) status.PointerActive = false;
            if (message.Type != MessageType.Ping)
            {
                if (!gamepad.Apply(message)) input.Apply(message);
                return;
            }
            gamepad.ReleaseIfSilent();
            byte[] pong = session.Outgoing.Seal(new ControlMessage(MessageType.Pong, 0, 0).ToBytes());
            stream.Write(pong, 0, pong.Length);
        }
    }
}
