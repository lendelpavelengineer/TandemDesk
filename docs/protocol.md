# Protocol

Everything uses port 47800: UDP for discovery and audio, TCP for keyboard, mouse and gamepad.
All integers are little-endian.

## Discovery

The PC broadcasts `TDSK?`, then sends it to the Mac once a second. The Mac answers `TDSK!` followed by its name in UTF-8.
If the Mac stays silent for 5 s the PC searches again.

## Audio (UDP, PC to Mac)

| Offset | Size | Field |
|---|---|---|
| 0 | 4 | `TDSK` |
| 4 | 1 | version, 1 |
| 5 | 1 | sample format, 3 = float32 |
| 6 | 2 | frames in the packet, 1 to 180 |
| 8 | 4 | sample rate in Hz, 8000 to 384000 |
| 12 | 4 | sequence number, starts at 0 |
| 16 | 4 | stream id, random per capture session |
| 20 | frames × 8 | interleaved stereo float32 |

The packet size is fixed within a stream, so a packet starts at frame `sequence × frames`.

### Loss recovery

- The PC sends every packet a second time about 20 ms later. When capture goes idle it repeats the tail after 30 ms.
- The Mac asks for packets still missing after 4 ms, then every 15 ms until their playback time passes:
  `TDSKN`, stream id (4), count (1), then `count` sequence numbers (4 each).
- The PC keeps the last 4096 packets.
- A packet that cannot be recovered is faded to silence.
- The Mac stays with one sender until it has been silent for 2 s.

## Control (TCP, PC connects to the Mac)

The shared key is `SHA-256("tandemdesk:" + code)`, where `code` is the 16 character pairing code shown on the Mac.
The code is uppercase, without separators, over the alphabet `ABCDEFGHJKLMNPQRSTUVWXYZ23456789`: 80 bits of entropy.

### Handshake

1. Mac sends `TDSK`, version 1, nonce M (16 bytes).
2. PC sends nonce P (16 bytes) and `HMAC(key, "pc" ‖ M ‖ P)`.
3. Mac verifies it and answers `HMAC(key, "mac" ‖ P ‖ M)`. The PC verifies that before accepting any input.

Each session derives four keys as `HMAC(key, label ‖ M ‖ P)` with the labels
`cipher-to-pc`, `auth-to-pc`, `cipher-to-mac` and `auth-to-mac`.

### Frames

`length (2) ‖ IV (16) ‖ AES-256-CBC ciphertext ‖ HMAC-SHA256(frame counter (8) ‖ IV ‖ ciphertext)`

`length` counts the bytes that follow it and is at most 256.

The counter is implicit and starts at 0 in each direction, so replayed or reordered frames fail authentication.

### Messages

Five bytes: type (1), first (int16), second (int16).

| Type | Meaning | first | second |
|---|---|---|---|
| 1 | move | x delta | y delta |
| 2 | button | 0 left, 1 right, 2 middle, 3 back, 4 forward | 1 down, 0 up |
| 3 | wheel, 120 per notch | vertical | horizontal |
| 4 | key | scan code (set 1) | 1 extended + 2 down |
| 5 | enter | | |
| 6 | leave | | |
| 7 | ping, every 300 ms | | |
| 8 | pong | | |
| 9 | gamepad buttons and triggers | button bits | left trigger + right trigger × 256 |
| 10 | gamepad left stick | x | y, up is positive |
| 11 | gamepad right stick, completes the state | x | y, up is positive |
| 12 | gamepad detached | | |

### Gamepad

The Mac merges every connected controller into one state and sends it as messages 9, 10 and 11, on each change and
every 100 ms. The PC applies the state when message 11 arrives. Gamepad messages do not depend on `enter` and `leave`.
The PC removes its virtual pad on message 12, when the connection ends, and when no state has arrived for 500 ms.

Button bits from 0: A, B, X, Y, left shoulder, right shoulder, view, menu, guide, left stick, right stick, up, down,
left, right. Sticks are int16, triggers are 0 to 255.

The Mac gives a connection 3 s to finish the handshake and keeps one session; a newer one replaces it.
The Mac drops a session that is silent for 1.2 s and takes input back. The PC drops it after 2 s and releases every
key and button it still holds.
