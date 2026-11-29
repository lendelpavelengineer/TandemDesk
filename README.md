# TandemDesk

Use a Windows PC and a Mac as one desk, over your local network:

- **Hear the PC through the Mac.** Windows system audio plays on whatever the Mac is playing to.
- **Control the PC from the Mac.** Double-tap the right ⌘ key and the Mac keyboard and trackpad drive Windows.
  Double-tap again to come back.
- **Switch it off for a while.** Hold the right ⌘ key alone for about a second and release it: audio and control stop
  until you do it again. A banner on the Mac shows what is on and what is off.

TandemDesk is a menu bar app on macOS and a tray app on Windows. It has no third-party dependencies, no account
and no server.

## Requirements

- macOS 14 or later, with Swift 6 to build (Xcode 16 or later, or its Command Line Tools).
- Windows 10 or 11. The app builds with the C# compiler that ships with Windows, so nothing has to be installed.
- Both computers on the same trusted local network.

## Build

On the Mac:

```sh
mac/scripts/build-app.sh
cp -R mac/build/TandemDesk.app /Applications/
open /Applications/TandemDesk.app
```

On the PC, from a copy of this repository:

```bat
windows\build.cmd
windows\build\TandemDesk.exe
```

## Set up

1. On the Mac, open the menu bar icon, choose **Allow keyboard and trackpad control…** and enable TandemDesk under
   Accessibility.
2. In the same menu, click **Pairing code** to copy it.
3. On the PC, right-click the tray icon, choose **Enter pairing code…** and paste or type the code.

The PC finds the Mac by itself. If it cannot, set the Mac's IP address from the tray menu.

## Keyboard mapping

| Mac | Windows |
|---|---|
| ⌘ | Ctrl (can be switched to the Windows key) |
| ⌃ | Windows key |
| ⌥ | Alt |
| ⌘ Tab | Alt Tab |

When ⌘ is switched to the Windows key, ⌃ becomes Ctrl and ⌘ Tab is sent as Windows Tab.

Keys are sent as scan codes, so the layout selected in Windows decides what they type.

## How the audio works

- Samples travel as 32-bit float, exactly as the Windows mixer produces them. Surround setups are downmixed to stereo.
- Every packet is sent twice and missing ones are requested again.
- An adaptive jitter buffer starts at 60 ms and grows when the network drops out.
- The two computers' clocks never agree exactly. While they are close, samples play unmodified. When they drift,
  a 128-tap windowed sinc resampler corrects the speed by 0.05%.

The tests measure the resampler at better than 90 dB signal to noise from 100 Hz to 20 kHz.
"Unmodified" refers to what TandemDesk hands to Core Audio. The macOS mixer and output device are outside its control,
and macOS resamples if the output device runs at a different rate than Windows. The menu says when that happens.

## Security

- Keyboard and mouse traffic is encrypted and authenticated (AES-256-CBC with HMAC-SHA256) with a key derived from the
  pairing code. The PC accepts input only from a Mac that proves it knows the code.
- **Audio and discovery are neither encrypted nor authenticated.** Anyone on your network could listen to the audio,
  send audio to your Mac, or pose as your Mac so that the PC streams its sound to them. Such an impostor cannot control
  the PC. Setting the Mac's address by hand prevents the redirect. Use TandemDesk only on a network you trust.
- There is no forward secrecy: someone who recorded your traffic and later learns the pairing code can decrypt it.
  Create a new code from the Mac menu if you think it leaked.
- The pairing code is stored in the macOS user defaults, and on Windows encrypted with DPAPI.
- The protocol has not been independently audited. See [docs/protocol.md](docs/protocol.md).

## Limitations

- The pointer is moved to absolute positions, so programs that read raw mouse input, such as many games, will not
  follow it correctly.
- Windows ignores injected input in programs running as administrator unless TandemDesk runs as administrator too.
  The lock screen and Ctrl+Alt+Del cannot be controlled.
- Multi-finger trackpad gestures keep acting on the Mac.
- To freeze and hide the Mac cursor while you control the PC, the menu bar app sets one undocumented window server
  property (`SetsCursorInBackground`). Without it macOS lets only the frontmost app do that. A future macOS release
  could stop honouring it, and the app could not be distributed through the Mac App Store.
- macOS secure input, used by some password fields, can keep keystrokes from reaching TandemDesk.
- The app is signed ad hoc, so macOS asks for the Accessibility permission again after you rebuild it.

## Development

```sh
mac/scripts/test.sh
```

```bat
windows\test.cmd
```

`tools/integration.py` runs the Windows networking and control code under Mono in Docker against the macOS code on one
Mac, including a lossy network and tampered control traffic. It needs Docker and Python 3.

Audio capture, input injection, the registry settings and the tray interface need real Windows and are not covered by
automated tests.

| Path | Contents |
|---|---|
| `mac/Sources/TandemCore` | audio buffering, networking, encryption, input translation |
| `mac/Sources/TandemDesk` | the menu bar app |
| `windows/src` | capture, networking, input injection, tray app |

## License

[MIT](LICENSE)
