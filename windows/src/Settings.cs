using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Windows.Forms;
using Microsoft.Win32;
using TandemDesk.Control;
using TandemDesk.Network;

namespace TandemDesk
{
    // Settings
    class Settings
    {
        const string SettingsKey = @"Software\TandemDesk";
        const string StartupKey = @"Software\Microsoft\Windows\CurrentVersion\Run";
        const string StartupName = "TandemDesk";
        const string AddressValue = "MacAddress";
        const string CodeValue = "PairingCode";
        const string DriverValue = "DriverPromptAnswered";

        public IPAddress MacAddress
        {
            get
            {
                IPAddress address;
                return Wire.TryParseAddress(Read(AddressValue) as string, out address) ? address : null;
            }
            set { Write(AddressValue, value != null ? value.ToString() : "", RegistryValueKind.String); }
        }

        public PairingCode PairingCode
        {
            get
            {
                byte[] data = Read(CodeValue) as byte[];
                if (data == null) return null;
                try
                {
                    byte[] plain = ProtectedData.Unprotect(data, null, DataProtectionScope.CurrentUser);
                    return PairingCode.Parse(Encoding.UTF8.GetString(plain));
                }
                catch (CryptographicException) { return null; }
            }
            set
            {
                byte[] data = ProtectedData.Protect(Encoding.UTF8.GetBytes(value.Value), null, DataProtectionScope.CurrentUser);
                Write(CodeValue, data, RegistryValueKind.Binary);
            }
        }

        public bool DriverPromptAnswered
        {
            get
            {
                object value = Read(DriverValue);
                return value is int && (int)value != 0;
            }
            set { Write(DriverValue, value ? 1 : 0, RegistryValueKind.DWord); }
        }

        public bool StartsWithWindows
        {
            get
            {
                using (RegistryKey key = Registry.CurrentUser.OpenSubKey(StartupKey))
                    return key != null && key.GetValue(StartupName) != null;
            }
            set
            {
                using (RegistryKey key = Registry.CurrentUser.CreateSubKey(StartupKey))
                {
                    if (value) key.SetValue(StartupName, "\"" + Application.ExecutablePath + "\"");
                    else key.DeleteValue(StartupName, false);
                }
            }
        }

        static object Read(string name)
        {
            using (RegistryKey key = Registry.CurrentUser.OpenSubKey(SettingsKey))
                return key != null ? key.GetValue(name) : null;
        }

        static void Write(string name, object value, RegistryValueKind kind)
        {
            using (RegistryKey key = Registry.CurrentUser.CreateSubKey(SettingsKey))
                key.SetValue(name, value, kind);
        }
    }
}
