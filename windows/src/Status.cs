using System.Net;

namespace TandemDesk
{
    // Control state
    enum ControlState
    {
        NeedsCode,
        WaitingForMac,
        Connecting,
        Connected,
        CodeRejected,
        ConnectionLost
    }

    // Gamepad status
    enum GamepadStatus
    {
        Idle,
        Active,
        DriverMissing,
        Failed
    }

    // Status
    class Status
    {
        volatile string macName;
        volatile IPAddress macAddress;
        volatile string captureFormat;
        volatile string audioError;
        volatile int control;
        volatile int resentPackets;
        volatile int captureGlitches;
        volatile int gamepad;

        public string MacName { get { return macName; } set { macName = value; } }
        public IPAddress MacAddress { get { return macAddress; } set { macAddress = value; } }
        public string CaptureFormat { get { return captureFormat; } set { captureFormat = value; } }
        public string AudioError { get { return audioError; } set { audioError = value; } }
        public ControlState Control { get { return (ControlState)control; } set { control = (int)value; } }
        public int ResentPackets { get { return resentPackets; } set { resentPackets = value; } }
        public int CaptureGlitches { get { return captureGlitches; } set { captureGlitches = value; } }
        public GamepadStatus Gamepad { get { return (GamepadStatus)gamepad; } set { gamepad = (int)value; } }
    }
}
