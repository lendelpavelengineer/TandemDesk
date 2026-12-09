using System;
using System.IO;

namespace TandemDesk.Setup
{
    // Driver package
    static class DriverPackage
    {
        const string Prefix = "TandemDesk.Setup.";
        static readonly string[] names = { "TandemPad.dll", "TandemPad.inf", "TandemPad.cat", "TandemPad.cer" };

        public static bool IsEmbedded
        {
            get
            {
                foreach (string name in names)
                    if (Open(name) == null) return false;
                return true;
            }
        }

        public static string Extract(string directory)
        {
            Directory.CreateDirectory(directory);
            foreach (string name in names)
            {
                using (Stream source = Open(name))
                {
                    if (source == null) throw new InvalidOperationException("This build does not contain " + name + ".");
                    using (FileStream target = File.Create(Path.Combine(directory, name)))
                        source.CopyTo(target);
                }
            }
            return Path.Combine(directory, "TandemPad.inf");
        }

        static Stream Open(string name)
        {
            return typeof(DriverPackage).Assembly.GetManifestResourceStream(Prefix + name);
        }
    }
}
