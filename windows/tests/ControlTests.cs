using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Net;
using System.Threading;
using TandemDesk.Control;
using TandemDesk.Network;

namespace TandemDesk.Tests
{
    // Recording injector
    class RecordingInjector : IInputInjector
    {
        public readonly List<string> Events = new List<string>();
        public Action<string> Written = delegate { };

        public void Move(int x, int y) { Record("move " + x + " " + y); }
        public void Button(int button, bool isDown) { Record("button " + button + " " + (isDown ? 1 : 0)); }
        public void Wheel(int vertical, int horizontal) { Record("wheel " + vertical + " " + horizontal); }

        public void Key(int scanCode, bool isExtended, bool isDown)
        {
            Record("key " + scanCode.ToString("X2") + (isExtended ? "e" : "") + " " + (isDown ? 1 : 0));
        }

        void Record(string text)
        {
            Events.Add(text);
            Written(text);
        }
    }

    // Recording gamepad
    class RecordingGamepad : IGamepad
    {
        public readonly List<string> Events = new List<string>();
        public Action<string> Written = delegate { };
        bool isAttached;

        public void Submit(byte[] report)
        {
            isAttached = true;
            Record("pad " + BitConverter.ToString(report).Replace("-", ""));
        }

        public void Detach()
        {
            if (!isAttached) return;
            isAttached = false;
            Record("pad detach");
        }

        void Record(string text)
        {
            if (Events.Count > 0 && Events[Events.Count - 1] == text) return;
            Events.Add(text);
            Written(text);
        }
    }

    // Control tests
    static class ControlTests
    {
        public static void Run()
        {
            IgnoresInputUntilEntered();
            ReleasesHeldInput();
            OpensOnlyAuthenticFrames();
            ValidatesUserInput();
            SurvivesCodeChangesWhileConnecting();
            BuildsGamepadReports();
        }

        static void BuildsGamepadReports()
        {
            RecordingGamepad gamepad = new RecordingGamepad();
            GamepadState state = new GamepadState(gamepad);
            state.Apply(Message(MessageType.PadButtons, 0, 0));
            state.Apply(Message(MessageType.PadLeftStick, 0, 0));
            state.Apply(Message(MessageType.PadRightStick, 0, 0));
            Check.That("an idle pad is centered", gamepad.Events[0] == "pad 010080FF7F0080FF7F0000000000000000");
            state.Apply(Message(MessageType.PadButtons, 0x4001, unchecked((short)0x00FF)));
            state.Apply(Message(MessageType.PadLeftStick, 32767, 32767));
            state.Apply(Message(MessageType.PadRightStick, -32767, -32767));
            Check.That("sticks, triggers, hat and buttons are mapped",
                gamepad.Events[1] == "pad 01FFFF00000100FEFFFF03000003010000");
            state.Apply(Message(MessageType.PadButtons, 0x07FE, unchecked((short)0xFF00)));
            state.Apply(Message(MessageType.PadRightStick, 0, 0));
            Check.That("every button has its own bit",
                gamepad.Events[2].EndsWith("0000FF0300" + "DA7C" + "00"));
            state.Apply(Message(MessageType.PadDetach, 0, 0));
            Check.That("detaching removes the pad", gamepad.Events[3] == "pad detach");
            Check.That("keyboard messages are not taken", !state.Apply(Message(MessageType.Key, 30, 2)));
            state.Apply(Message(MessageType.PadRightStick, 100, 0));
            state.ReleaseIfSilent();
            Check.That("a fresh state is kept", gamepad.Events.Count == 5);
            Thread.Sleep(600);
            state.ReleaseIfSilent();
            Check.That("a silent pad is released", gamepad.Events.Count == 6 && gamepad.Events[5] == "pad detach");
        }

        static void SurvivesCodeChangesWhileConnecting()
        {
            Status status = new Status();
            status.MacAddress = IPAddress.Parse("10.255.255.1");
            PairingCode code = PairingCode.Parse("ABCDEFGHJKLMNPQR");
            ControlClient client = new ControlClient(status, new RecordingInjector(), new RecordingGamepad(), code, Wire.Port);
            client.Start();
            for (int i = 0; i < 40; i++)
            {
                Thread.Sleep(30);
                client.UseCode(PairingCode.Parse("ABCDEFGHJKLMNPQ" + (i % 2 == 0 ? "S" : "T")));
            }
            Check.That("changing the code while connecting is safe", status.Control != ControlState.Connected);
            Stopwatch clock = Stopwatch.StartNew();
            client.Stop();
            Check.That("stopping interrupts a pending connection", clock.Elapsed.TotalSeconds < 1);
        }

        static ControlMessage Message(MessageType type, short first, short second)
        {
            return new ControlMessage(type, first, second);
        }

        static void IgnoresInputUntilEntered()
        {
            RecordingInjector injector = new RecordingInjector();
            InputState state = new InputState(injector);
            state.Apply(Message(MessageType.Key, 30, 2));
            Check.That("input is ignored before entering", injector.Events.Count == 0);
        }

        static void ReleasesHeldInput()
        {
            RecordingInjector injector = new RecordingInjector();
            InputState state = new InputState(injector);
            state.Apply(Message(MessageType.Enter, 0, 0));
            state.Apply(Message(MessageType.Key, 0x2A, 2));
            state.Apply(Message(MessageType.Key, 0x4B, 3));
            state.Apply(Message(MessageType.Button, 1, 1));
            state.Apply(Message(MessageType.Button, 9, 1));
            state.Apply(Message(MessageType.Key, 500, 2));
            injector.Events.Clear();
            state.Apply(Message(MessageType.Leave, 0, 0));
            Check.That("held keys and buttons are released",
                string.Join(",", injector.Events.ToArray()) == "key 4Be 0,key 2A 0,button 1 0");
        }

        static void OpensOnlyAuthenticFrames()
        {
            byte[] key = Authentication.Random(32), authentication = Authentication.Random(32);
            SecureChannel sender = new SecureChannel(key, authentication);
            SecureChannel receiver = new SecureChannel(key, authentication);
            byte[] message = Message(MessageType.Move, 3, -4).ToBytes();
            byte[] frame = sender.Seal(message);
            byte[] body = Authentication.Slice(frame, 2, frame.Length - 2);
            byte[] tampered = (byte[])body.Clone();
            tampered[20] ^= 1;
            Check.That("tampered frames are rejected", receiver.Open(tampered) == null);
            Check.That("authentic frames open", Authentication.Matches(receiver.Open(body), message));
            Check.That("replayed frames are rejected", receiver.Open(body) == null);
        }

        static void ValidatesUserInput()
        {
            PairingCode code = PairingCode.Parse("abcd-efgh-jklm-npqr");
            Check.That("pairing codes ignore formatting", code != null && code.Value == "ABCDEFGHJKLMNPQR");
            Check.That("short pairing codes are refused", PairingCode.Parse("abc") == null);
            Check.That("characters outside the alphabet are refused", PairingCode.Parse("OBCDEFGHJKLMNPQR") == null);
            IPAddress address;
            Check.That("addresses are validated", Wire.TryParseAddress("192.168.1.2", out address)
                && !Wire.TryParseAddress("12", out address) && !Wire.TryParseAddress("a.b.c.d", out address));
        }
    }
}
