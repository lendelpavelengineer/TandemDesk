using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;

namespace TandemDesk.Network
{
    // Receiver link
    class ReceiverLink : IDisposable
    {
        const int BufferSize = 1 << 20;
        const int DisableConnectionReset = -1744830452;
        static readonly TimeSpan PingInterval = TimeSpan.FromSeconds(1);
        static readonly TimeSpan AnswerTimeout = TimeSpan.FromSeconds(5);

        readonly int port;
        readonly UdpClient socket = new UdpClient(new IPEndPoint(IPAddress.Any, 0));
        IPAddress fixedAddress;
        IPEndPoint target;
        readonly Stopwatch sincePing = new Stopwatch();
        readonly Stopwatch sinceAnswer = new Stopwatch();

        public event Action<uint, uint> ResendRequested;

        public string PeerName { get; private set; }

        public IPAddress PeerAddress { get { return PeerName != null ? target.Address : null; } }

        public ReceiverLink(int port, IPAddress address)
        {
            this.port = port;
            socket.EnableBroadcast = true;
            socket.Client.SendBufferSize = BufferSize;
            socket.Client.ReceiveBufferSize = BufferSize;
            IgnoreConnectionReset();
            Use(address);
        }

        public void Use(IPAddress address)
        {
            fixedAddress = address;
            target = address != null ? new IPEndPoint(address, port) : null;
            PeerName = null;
            sincePing.Reset();
        }

        public void Poll()
        {
            while (socket.Available > 0) Receive();
            if (sincePing.IsRunning && sincePing.Elapsed < PingInterval) return;
            if (PeerName != null && sinceAnswer.Elapsed > AnswerTimeout) Use(fixedAddress);
            sincePing.Restart();
            if (target != null) Send(Wire.DiscoveryRequest, target);
            else foreach (IPAddress address in BroadcastAddresses()) Send(Wire.DiscoveryRequest, new IPEndPoint(address, port));
        }

        public void SendToPeer(byte[] data)
        {
            if (target != null) Send(data, target);
        }

        public void Dispose()
        {
            socket.Close();
        }

        void Receive()
        {
            IPEndPoint from = new IPEndPoint(IPAddress.Any, 0);
            byte[] data;
            try { data = socket.Receive(ref from); }
            catch (SocketException) { return; }
            if (data.Length <= Wire.Magic.Length || !Wire.HasMagic(data)) return;
            if (target != null && !from.Address.Equals(target.Address)) return;
            byte marker = data[Wire.Magic.Length];
            if (marker == Wire.ResendMarker && PeerName != null) RequestResend(data);
            if (marker != Wire.ReplyMarker) return;
            int start = Wire.Magic.Length + 1;
            PeerName = Encoding.UTF8.GetString(data, start, data.Length - start);
            target = new IPEndPoint(from.Address, port);
            sinceAnswer.Restart();
        }

        void RequestResend(byte[] data)
        {
            const int StreamOffset = 5;
            const int CountOffset = 9;
            const int ListOffset = 10;
            if (data.Length < ListOffset || ResendRequested == null) return;
            uint stream = BitConverter.ToUInt32(data, StreamOffset);
            for (int i = 0; i < data[CountOffset] && ListOffset + (i + 1) * 4 <= data.Length; i++)
                ResendRequested(stream, BitConverter.ToUInt32(data, ListOffset + i * 4));
        }

        void Send(byte[] data, IPEndPoint to)
        {
            try { socket.Send(data, data.Length, to); }
            catch (SocketException) { }
        }

        void IgnoreConnectionReset()
        {
            try { socket.Client.IOControl(DisableConnectionReset, new byte[4], null); }
            catch (SocketException) { }
        }

        static IEnumerable<IPAddress> BroadcastAddresses()
        {
            yield return IPAddress.Broadcast;
            foreach (NetworkInterface adapter in NetworkInterface.GetAllNetworkInterfaces())
            {
                if (adapter.OperationalStatus != OperationalStatus.Up) continue;
                foreach (UnicastIPAddressInformation info in adapter.GetIPProperties().UnicastAddresses)
                {
                    if (info.Address.AddressFamily != AddressFamily.InterNetwork || info.IPv4Mask == null) continue;
                    if (IPAddress.IsLoopback(info.Address)) continue;
                    byte[] address = info.Address.GetAddressBytes();
                    byte[] mask = info.IPv4Mask.GetAddressBytes();
                    for (int i = 0; i < address.Length; i++) address[i] |= (byte)~mask[i];
                    yield return new IPAddress(address);
                }
            }
        }
    }
}
