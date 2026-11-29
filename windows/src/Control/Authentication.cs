using System;
using System.IO;
using System.Security.Cryptography;

namespace TandemDesk.Control
{
    // Authentication
    static class Authentication
    {
        public const int TagSize = 32;

        public static byte[] Tag(byte[] key, params byte[][] parts)
        {
            using (HMACSHA256 code = new HMACSHA256(key))
            using (MemoryStream data = new MemoryStream())
            {
                foreach (byte[] part in parts) data.Write(part, 0, part.Length);
                return code.ComputeHash(data.ToArray());
            }
        }

        public static bool Matches(byte[] left, byte[] right)
        {
            if (left.Length != right.Length) return false;
            int difference = 0;
            for (int i = 0; i < left.Length; i++) difference |= left[i] ^ right[i];
            return difference == 0;
        }

        public static byte[] Slice(byte[] data, int offset, int length)
        {
            byte[] result = new byte[length];
            Buffer.BlockCopy(data, offset, result, 0, length);
            return result;
        }

        public static byte[] Random(int length)
        {
            byte[] result = new byte[length];
            using (RNGCryptoServiceProvider generator = new RNGCryptoServiceProvider()) generator.GetBytes(result);
            return result;
        }
    }
}
