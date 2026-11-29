using System;
using System.IO;
using System.Security.Cryptography;

namespace TandemDesk.Control
{
    // Secure channel
    class SecureChannel
    {
        public const int MaximumFrame = 256;
        const int BlockSize = 16;
        const int MinimumFrame = BlockSize * 2 + Authentication.TagSize;

        readonly byte[] cipherKey;
        readonly byte[] authenticationKey;
        ulong counter;

        public SecureChannel(byte[] cipherKey, byte[] authenticationKey)
        {
            this.cipherKey = cipherKey;
            this.authenticationKey = authenticationKey;
        }

        public byte[] Seal(byte[] message)
        {
            byte[] vector = Authentication.Random(BlockSize);
            byte[] encrypted;
            using (Aes cipher = Aes.Create())
            using (ICryptoTransform transform = cipher.CreateEncryptor(cipherKey, vector))
                encrypted = transform.TransformFinalBlock(message, 0, message.Length);
            byte[] body = Join(vector, encrypted);
            byte[] tag = Authentication.Tag(authenticationKey, BitConverter.GetBytes(counter), body);
            counter++;
            byte[] length = BitConverter.GetBytes((ushort)(body.Length + tag.Length));
            return Join(length, body, tag);
        }

        public byte[] Open(byte[] data)
        {
            if (data.Length < MinimumFrame) return null;
            byte[] body = Authentication.Slice(data, 0, data.Length - Authentication.TagSize);
            byte[] tag = Authentication.Slice(data, body.Length, Authentication.TagSize);
            if (!Authentication.Matches(tag, Authentication.Tag(authenticationKey, BitConverter.GetBytes(counter), body))) return null;
            counter++;
            using (Aes cipher = Aes.Create())
            using (ICryptoTransform transform = cipher.CreateDecryptor(cipherKey, Authentication.Slice(body, 0, BlockSize)))
                return transform.TransformFinalBlock(body, BlockSize, body.Length - BlockSize);
        }

        static byte[] Join(params byte[][] parts)
        {
            using (MemoryStream result = new MemoryStream())
            {
                foreach (byte[] part in parts) result.Write(part, 0, part.Length);
                return result.ToArray();
            }
        }
    }
}
