using System.Security.Cryptography;
using System.Text;

namespace TandemDesk.Control
{
    // Pairing code
    class PairingCode
    {
        public const int Length = 16;
        const string Alphabet = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";

        public string Value { get; private set; }

        PairingCode(string value)
        {
            Value = value;
        }

        public static PairingCode Parse(string text)
        {
            StringBuilder cleaned = new StringBuilder();
            foreach (char character in (text ?? "").ToUpperInvariant())
            {
                if (character == '-' || char.IsWhiteSpace(character)) continue;
                if (Alphabet.IndexOf(character) < 0) return null;
                cleaned.Append(character);
            }
            return cleaned.Length == Length ? new PairingCode(cleaned.ToString()) : null;
        }

        public byte[] DeriveKey()
        {
            using (SHA256 hash = SHA256.Create())
                return hash.ComputeHash(Encoding.UTF8.GetBytes("tandemdesk:" + Value));
        }
    }
}
