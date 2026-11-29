using System.Collections.Generic;

namespace TandemDesk.Control
{
    // Input state
    class InputState
    {
        const int ExtendedFlag = 1;
        const int DownFlag = 2;
        const int ExtendedOffset = 256;
        const int MaximumScanCode = 127;
        const int MaximumButton = 4;

        readonly IInputInjector injector;
        readonly List<int> keys = new List<int>();
        readonly List<int> buttons = new List<int>();
        bool isActive;

        public InputState(IInputInjector injector)
        {
            this.injector = injector;
        }

        public void Apply(ControlMessage message)
        {
            if (message.Type == MessageType.Enter) isActive = true;
            if (message.Type == MessageType.Leave) Release();
            if (!isActive) return;
            switch (message.Type)
            {
                case MessageType.Move:
                    injector.Move(message.First, message.Second);
                    break;
                case MessageType.Button:
                    Button(message.First, message.Second != 0);
                    break;
                case MessageType.Wheel:
                    injector.Wheel(message.First, message.Second);
                    break;
                case MessageType.Key:
                    Key(message.First, (message.Second & ExtendedFlag) != 0, (message.Second & DownFlag) != 0);
                    break;
            }
        }

        public void Release()
        {
            for (int i = keys.Count - 1; i >= 0; i--)
                injector.Key(keys[i] % ExtendedOffset, keys[i] >= ExtendedOffset, false);
            foreach (int button in buttons) injector.Button(button, false);
            keys.Clear();
            buttons.Clear();
            isActive = false;
        }

        void Button(int button, bool isDown)
        {
            if (button < 0 || button > MaximumButton) return;
            buttons.Remove(button);
            if (isDown) buttons.Add(button);
            injector.Button(button, isDown);
        }

        void Key(int scanCode, bool isExtended, bool isDown)
        {
            if (scanCode <= 0 || scanCode > MaximumScanCode) return;
            int key = scanCode + (isExtended ? ExtendedOffset : 0);
            keys.Remove(key);
            if (isDown) keys.Add(key);
            injector.Key(scanCode, isExtended, isDown);
        }
    }
}
