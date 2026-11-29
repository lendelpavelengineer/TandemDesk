using System.IO;
using System.Text;

namespace TandemDesk.Control
{
    // Rejected code
    class PairingRejectedException : IOException
    {
        public PairingRejectedException() : base("The pairing code was rejected") { }
    }

    // Handshake
    class Handshake
    {
        const int NonceSize = 16;
        static readonly byte[] Greeting = { (byte)'T', (byte)'D', (byte)'S', (byte)'K', 1 };

        public SecureChannel Incoming { get; private set; }
        public SecureChannel Outgoing { get; private set; }

        public static Handshake Perform(Stream stream, PairingCode code)
        {
            byte[] key = code.DeriveKey();
            byte[] hello = StreamReading.Exactly(stream, Greeting.Length + NonceSize);
            if (!Authentication.Matches(Authentication.Slice(hello, 0, Greeting.Length), Greeting))
                throw new IOException("Unknown receiver");
            byte[] remote = Authentication.Slice(hello, Greeting.Length, NonceSize);
            byte[] local = Authentication.Random(NonceSize);
            byte[] proof = Authentication.Tag(key, Encoding.ASCII.GetBytes("pc"), remote, local);
            stream.Write(local, 0, local.Length);
            stream.Write(proof, 0, proof.Length);

            byte[] answer;
            try { answer = StreamReading.Exactly(stream, Authentication.TagSize); }
            catch (EndOfStreamException) { throw new PairingRejectedException(); }
            if (!Authentication.Matches(answer, Authentication.Tag(key, Encoding.ASCII.GetBytes("mac"), local, remote)))
                throw new IOException("The receiver is not trusted");

            Handshake result = new Handshake();
            result.Incoming = new SecureChannel(Derive(key, "cipher-to-pc", remote, local), Derive(key, "auth-to-pc", remote, local));
            result.Outgoing = new SecureChannel(Derive(key, "cipher-to-mac", remote, local), Derive(key, "auth-to-mac", remote, local));
            return result;
        }

        static byte[] Derive(byte[] key, string label, byte[] remote, byte[] local)
        {
            return Authentication.Tag(key, Encoding.ASCII.GetBytes(label), remote, local);
        }
    }

    // Stream reading
    static class StreamReading
    {
        public static byte[] Exactly(Stream stream, int count)
        {
            byte[] data = new byte[count];
            int done = 0;
            while (done < count)
            {
                int received = stream.Read(data, done, count - done);
                if (received <= 0) throw new EndOfStreamException();
                done += received;
            }
            return data;
        }
    }
}
