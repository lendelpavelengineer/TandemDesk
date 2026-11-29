using System;

namespace TandemDesk.Audio
{
    // Downmixer
    class Downmixer
    {
        const float Attenuated = 0.7071f;
        const float Shared = 0.5f;
        const int SpeakerPositions = 18;
        const int FrontLeft = 0x1;
        const int FrontRight = 0x2;
        const int FrontCenter = 0x4;
        const int BackLeft = 0x10;
        const int BackRight = 0x20;
        const int CenterLeft = 0x40;
        const int CenterRight = 0x80;
        const int BackCenter = 0x100;
        const int SideLeft = 0x200;
        const int SideRight = 0x400;

        readonly MixFormat format;
        readonly float[] leftWeights;
        readonly float[] rightWeights;
        float gain = 1;

        public Downmixer(MixFormat format)
        {
            this.format = format;
            leftWeights = new float[format.Channels];
            rightWeights = new float[format.Channels];
            if (format.Channels > 2) AssignWeights(format.ChannelMask != 0 ? format.ChannelMask : DefaultMask(format.Channels));
        }

        public void Mix(byte[] data, int frame, out float left, out float right)
        {
            if (format.Channels <= 2)
            {
                left = format.Sample(data, frame, 0);
                right = format.Channels == 2 ? format.Sample(data, frame, 1) : left;
                return;
            }
            left = 0;
            right = 0;
            for (int channel = 0; channel < format.Channels; channel++)
            {
                float value = format.Sample(data, frame, channel);
                left += value * leftWeights[channel];
                right += value * rightWeights[channel];
            }
            Limit(ref left, ref right);
        }

        void Limit(ref float left, ref float right)
        {
            float peak = Math.Max(Math.Abs(left), Math.Abs(right));
            if (peak * gain > 1) gain = 1 / peak;
            else gain = Math.Min(1, gain + 2f / format.Rate);
            left *= gain;
            right *= gain;
        }

        void AssignWeights(int mask)
        {
            int channel = 0;
            for (int bit = 0; bit < SpeakerPositions && channel < format.Channels; bit++)
            {
                int speaker = 1 << bit;
                if ((mask & speaker) == 0) continue;
                leftWeights[channel] = Weight(speaker, FrontLeft, BackLeft, CenterLeft, SideLeft);
                rightWeights[channel] = Weight(speaker, FrontRight, BackRight, CenterRight, SideRight);
                channel++;
            }
        }

        static float Weight(int speaker, int front, int back, int center, int side)
        {
            if (speaker == front) return 1;
            if (speaker == FrontCenter || speaker == back || speaker == center || speaker == side) return Attenuated;
            return speaker == BackCenter ? Shared : 0;
        }

        static int DefaultMask(int channels)
        {
            if (channels == 8) return 0x63F;
            if (channels == 6) return 0x3F;
            return channels == 4 ? 0x33 : FrontLeft | FrontRight;
        }
    }
}
