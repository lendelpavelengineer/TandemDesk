using System.Net;
using System.Net.Sockets;
using System.Text;

namespace TandemDesk.Network
{
    // Wire
    static class Wire
    {
        public const int Port = 47800;
        public const byte ReplyMarker = (byte)'!';
        public const byte ResendMarker = (byte)'N';
        public static readonly byte[] Magic = Encoding.ASCII.GetBytes("TDSK");
        public static readonly byte[] DiscoveryRequest = Encoding.ASCII.GetBytes("TDSK?");

        public static bool HasMagic(byte[] data)
        {
            if (data.Length < Magic.Length) return false;
            for (int i = 0; i < Magic.Length; i++)
                if (data[i] != Magic[i]) return false;
            return true;
        }

        public static bool TryParseAddress(string text, out IPAddress address)
        {
            address = null;
            if (text == null || text.Split('.').Length != 4) return false;
            IPAddress parsed;
            if (!IPAddress.TryParse(text, out parsed) || parsed.AddressFamily != AddressFamily.InterNetwork) return false;
            address = parsed;
            return true;
        }
    }
}
