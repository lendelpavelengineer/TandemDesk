<p align="center">
  <img src="docs/images/banner.svg" alt="TandemDesk: audio flows from a Windows PC to a Mac, keyboard and trackpad input flows from the Mac to the PC" width="100%">
</p>

<p align="center">
  <a href="https://github.com/lendelpavelengineer/TandemDesk/actions/workflows/ci.yml"><img src="https://github.com/lendelpavelengineer/TandemDesk/actions/workflows/ci.yml/badge.svg" alt="CI status"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-111827" alt="macOS 14 or later">
  <img src="https://img.shields.io/badge/Windows-10%20%7C%2011-2563eb" alt="Windows 10 or 11">
  <img src="https://img.shields.io/badge/dependencies-none-16a34a" alt="No third-party dependencies">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-eab308" alt="MIT license"></a>
</p>

<p align="center">
  <a href="#quick-start">Quick start</a> ·
  <a href="#using-it">Using it</a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="#security">Security</a> ·
  <a href="#troubleshooting">Troubleshooting</a>
</p>

You have a Mac and a Windows PC on the same desk. TandemDesk lets the Mac be the only thing you touch and listen to:
**the PC's sound plays through your Mac**, and **a double tap turns the Mac keyboard and trackpad into the PC's**.

No cables, no hardware switch, no account, no server. Two small native apps talk to each other over your local network.

## Features

| | |
|---|---|
| **Hear the PC on your Mac** | Windows system audio plays on the Mac's current output, mixed with everything else the Mac plays. |
| **One keyboard and trackpad** | Pointer, clicks, dragging, two-finger scrolling and the keyboard, with familiar shortcuts such as ⌘C, ⌘V and ⌘Tab. |
| **Two controllers, one player** | Gamepads connected to the Mac reach the PC as a single virtual pad, so two people can play one character. Needs the [gamepad driver](#shared-controllers). |
| **Instant switching** | Double-tap the right ⌘ key to move to the PC and back. A banner shows where your input goes. |
| **Off in one gesture** | Hold the right ⌘ key to switch the whole app off, and again to bring it back. |
| **Never stranded** | If the PC stops answering, input returns to the Mac in about a second. |
| **Built for audio quality** | 32-bit float transport, packet loss recovery, an adaptive buffer and a sinc resampler for clock drift. |
| **Private control channel** | Keyboard and mouse traffic is encrypted, and the PC obeys only a Mac that knows its pairing code. |
| **Pairs once** | The code is remembered on both sides. The PC finds the Mac by itself. |

## Quick start

### Requirements

| Mac | Windows PC |
|---|---|
| macOS 14 or later | Windows 10 or 11 |
| Swift 6 to build (Xcode 16 or its Command Line Tools) | Nothing to install: the C# compiler that ships with Windows is enough |

Both computers need to be on the same trusted local network.

### 1. Build the Mac app

```sh
git clone https://github.com/lendelpavelengineer/TandemDesk.git
cd TandemDesk
mac/scripts/build-app.sh
cp -R mac/build/TandemDesk.app /Applications/
open /Applications/TandemDesk.app
```

A speaker icon appears in the menu bar.

### 2. Run the Windows app

Download `TandemDesk.exe` from [Releases](../../releases) and run it. The file is not code signed, so SmartScreen
asks once: **More info → Run anyway**. The gamepad driver is inside the same file and is installed from the tray menu,
or by the question that appears on the first start; it needs Windows 11 and administrator rights once.

To build it yourself instead, get the repository (for example with **Code → Download ZIP**), then run:

```bat
windows\build.cmd
windows\build\TandemDesk.exe
```

A speaker icon appears next to the clock. Windows may hide it behind the `^` arrow.

### 3. Pair them

1. **Mac:** menu bar icon → **Allow keyboard and trackpad control…** → enable TandemDesk under Accessibility.
2. **Mac:** the same menu → **Pairing code**. Clicking it copies the code.
3. **PC:** right-click the tray icon → **Enter pairing code…** and type or paste it.

The Mac menu now reads **PC ready**. Play something on the PC, then double-tap the right ⌘ key.

## Using it

### Gestures

| Right ⌘ key | Effect | Banner on the Mac |
|---|---|---|
| Double tap | Move keyboard and trackpad to the PC, or back | `PC control ON` / `PC control OFF` |
| Hold alone for 1 to 4 seconds, then release | Switch TandemDesk off or on, audio included | `TandemDesk OFF` / `TandemDesk ON` |

Using the key in a shortcut, a click or a scroll never triggers either gesture.

### Keyboard mapping

| On the Mac | On Windows |
|---|---|
| ⌘ | Ctrl, or the Windows key if you turn off **⌘ works as Ctrl** |
| ⌃ | Windows key (Ctrl when the option above is off) |
| ⌥ | Alt |
| ⌘ Tab | Alt Tab (only while ⌘ works as Ctrl) |
| ⌃ Space | Windows + Space, which switches the input language |

Keys are sent as scan codes, so the layout selected in Windows decides what they type.

### Settings

| Where | Setting | What it does |
|---|---|---|
| Mac | **Audio buffer** | `Automatic` adapts to your network. Smaller values mean less delay, larger ones fewer dropouts. |
| Mac | **Pointer speed** | Scales trackpad movement on the PC. |
| Mac | **New pairing code** | Revokes the old code. Enter the new one on the PC. |
| PC | **Set the Mac address…** | Skips discovery and connects to one address. |
| PC | **Start with Windows** | Launches TandemDesk when you sign in. |

## Shared controllers

Connect two (or more) controllers to the Mac over Bluetooth. TandemDesk merges them and the PC sees one controller:

| Input | Rule |
|---|---|
| Buttons | Pressed if anyone presses them |
| Sticks | Added together and limited to full deflection, so opposite directions cancel |
| Triggers | The one pressed further wins |
| Drift | Each stick has its own dead zone before merging |

The PC needs Windows 11. Windows ships no way to create a controller that XInput games can see, so TandemDesk brings
its own user mode driver. The release already contains it: **Install the gamepad driver…** in the tray menu, or the
question on the first start, installs it in one step with administrator rights. Nothing else has to be downloaded.

For a build from source, `windows\driver\setup.cmd` as administrator compiles the driver in
[`windows/driver`](windows/driver), which needs the Visual Studio C++ compiler, the Windows SDK and the Windows Driver
Kit of the same version. `windows\driver\remove.cmd` removes the driver and the certificate it added.

The certificate is created for this PC and its private key is deleted after signing. While the driver is installed,
any program run by a signed in user of that PC can send gamepad input through it. Games with anti-cheat software may
refuse virtual controllers. Vibration is not forwarded.

Turn the feature off with **Share controllers with the PC as one** in the Mac menu.

## How it works

```mermaid
flowchart LR
    subgraph PC["Windows PC"]
        capture["WASAPI loopback capture"] --> packets["Packetizer<br/>float32, sends each packet twice"]
        injector["SendInput"] 
        client["Control client"] --> injector
    end
    subgraph Mac
        buffer["Jitter buffer<br/>adaptive target"] --> resampler["Sinc resampler<br/>only while clocks drift"] --> output["Core Audio"]
        tap["Event tap"] --> router["Input router"] --> server["Control server"]
    end
    packets -- "UDP: audio" --> buffer
    buffer -. "UDP: resend requests" .-> packets
    server -- "TCP: AES-256 + HMAC" --> client
```

### Audio

- Samples travel as 32-bit float, exactly as the Windows mixer produces them. Surround setups are downmixed to stereo
  with a limiter that prevents clipping.
- Every packet is sent a second time about 20 ms later, and the Mac asks again for anything still missing.
- The jitter buffer starts at 60 ms, grows when the network drops out and shrinks again after a calm period.
  A packet that cannot be recovered is faded out rather than cut, which avoids clicks.
- The two computers' clocks never agree exactly. While they are close, samples pass through unmodified. When they
  drift apart, a 128-tap windowed sinc resampler adjusts the speed by 0.05%. The tests require better than 90 dB
  signal to noise from 100 Hz to 20 kHz.

"Unmodified" describes what TandemDesk hands to Core Audio. The macOS mixer and output device are outside its control,
and macOS resamples if the output device runs at a different rate than Windows. The menu says when that happens.

### Input

- A macOS event tap captures the keyboard and trackpad only while you control the PC.
- Movement, buttons, scrolling and scan codes cross an authenticated TCP session. Windows applies them with
  `SendInput`.
- Both ends exchange heartbeats. A silent link returns control to the Mac, and the PC releases every key and button
  it was still holding.

The wire format is described in [docs/protocol.md](docs/protocol.md).

## Security

| Traffic | Encrypted | Authenticated |
|---|---|---|
| Keyboard and mouse | Yes, AES-256-CBC | Yes, HMAC-SHA256 with keys derived per session |
| Audio | **No** | **No** |
| Discovery | **No** | **No** |

- The PC accepts input only from a Mac that proves it knows the 16 character pairing code (80 bits of entropy).
- Someone on your network could listen to the audio, send audio to your Mac, or pose as your Mac so that the PC streams
  its sound to them. Such an impostor cannot control the PC. Setting the Mac's address by hand prevents the redirect.
- There is no forward secrecy: someone who recorded your traffic and later learns the pairing code can decrypt it.
  Create a new code from the Mac menu if you think it leaked.
- The pairing code is stored in the macOS user defaults, and on Windows encrypted with DPAPI.
- The protocol has not been independently audited.

**Use TandemDesk only on a network you trust.**

## Troubleshooting

| Symptom | What to do |
|---|---|
| No tray icon on the PC | Look behind the `^` arrow. Starting the app again tells you if it is already running. |
| SmartScreen warns about the app | The build is not code signed. Choose **More info → Run anyway** for a build you made yourself. |
| The PC does not find the Mac | Choose **Set the Mac address…** and enter the address shown in the Mac menu. Check that neither side is on a guest network or VPN. |
| **Control: permission needed** although Accessibility is on | Remove TandemDesk from the Accessibility list, then allow it again. macOS asks again after every rebuild. |
| **Rejected a wrong pairing code** | Copy the code from the Mac menu again and re-enter it on the PC. |
| No pointer on the PC | Windows hides the pointer when no mouse is attached. While you control the PC, TandemDesk turns on Windows Mouse Keys so the system pointer appears, and falls back to a software pointer if it is still hidden. |
| Crackles or dropouts | Pick a larger **Audio buffer**, such as 80 or 150 ms. |
| Menu shows **Mac output is … Hz** | Set the output device to the PC's sample rate in Audio MIDI Setup. |

## Limitations

- Windows ignores injected input in programs running as administrator unless TandemDesk runs as administrator too.
  The lock screen and Ctrl+Alt+Del cannot be controlled.
- The pointer is moved to absolute positions, so programs that read raw mouse input, such as many games, will not
  follow it correctly.
- Multi-finger trackpad gestures keep acting on the Mac.
- macOS secure input, used by some password fields, can keep keystrokes from reaching TandemDesk.
- The Mac app is signed ad hoc, so macOS asks for the Accessibility permission again after you rebuild it.
- To freeze and hide the Mac cursor while you control the PC, the menu bar app sets one undocumented window server
  property (`SetsCursorInBackground`). Without it macOS lets only the frontmost app do that. A future macOS release
  could stop honouring it, and the app could not be distributed through the Mac App Store.

## Development

```sh
mac/scripts/test.sh
```

```bat
windows\test.cmd
```

| Check | What it covers |
|---|---|
| Swift tests | Jitter buffer, resampler quality, clock drift, packet parsing, loss tracking, encryption, input translation |
| Windows tests | Sample formats, downmixing, packetizing, input release, encryption, connection handling |
| `tools/integration.py` | The Windows networking and control code under Mono in Docker against the macOS code, through a lossy network and with tampered traffic. Needs Docker and Python 3. |
| CI | Builds and unit tests on macOS and Windows runners |

Audio capture, input injection, the registry settings and the tray interface need real Windows and are not covered by
automated tests.

`windows/build-with-docker.sh` cross-compiles the Windows app on a Mac against the .NET Framework reference libraries.

| Path | Contents |
|---|---|
| [`mac/Sources/TandemCore`](mac/Sources/TandemCore) | Audio buffering, networking, encryption, input translation |
| [`mac/Sources/TandemDesk`](mac/Sources/TandemDesk) | The menu bar app |
| [`windows/src`](windows/src) | Capture, networking, input injection, tray app |
| [`windows/driver`](windows/driver) | Virtual gamepad driver and its install scripts |

## License

[MIT](LICENSE)
