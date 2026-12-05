#!/usr/bin/env python3
"""Runs the Windows code (under Mono in Docker) against the macOS code on one Mac."""
import heapq
import os
import random
import select
import shutil
import socket
import subprocess
import sys
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
BUILD = ROOT / "windows" / "build"
CONTAINER = "tandemdesk-peer"
RECEIVER_PORT = 47811
PROXY_PORT = 47812
CONTROL_PORT = 47821
TAMPER_PORT = 47822
CODE = "ABCDEFGHJKLMNPQR"
failures = []


def check(name, passed, detail=""):
    print(("PASS  " if passed else "FAIL  ") + name + ("" if passed else f"  {detail}"), flush=True)
    if not passed:
        failures.append(name)


def collect(process):
    lines = []
    threading.Thread(target=lambda: [lines.append(line.rstrip()) for line in process.stdout], daemon=True).start()
    return lines


def wait_for(lines, prefix, start=0, timeout=15):
    deadline = time.time() + timeout
    while time.time() < deadline:
        if any(line.startswith(prefix) for line in lines[start:]):
            return True
        time.sleep(0.05)
    return False


def build():
    subprocess.run(["swift", "build", "-c", "release", "--product", "TandemProbe"], cwd=ROOT / "mac", check=True)
    BUILD.mkdir(exist_ok=True)
    compile_tests = (
        "csc -noconfig @mono-build.rsp -target:exe -main:TandemDesk.Tests.TestProgram -out:build/Tests.exe "
        "$(find src tests -name '*.cs')"
    )
    subprocess.run(docker_command("sh", "-c", compile_tests), check=True)
    binaries = subprocess.run(["swift", "build", "-c", "release", "--show-bin-path"], cwd=ROOT / "mac",
                              check=True, capture_output=True, text=True).stdout.strip()
    return str(Path(binaries) / "TandemProbe")


def docker_command(*arguments, name=None):
    named = ["--name", name] if name else []
    return ["docker", "run", "--rm", *named, "-v", f"{ROOT / 'windows'}:/work", "-w", "/work", "mono:latest", *arguments]


def windows_unit_tests():
    result = subprocess.run(docker_command("mono", "build/Tests.exe"), capture_output=True, text=True)
    print(result.stdout, end="")
    check("Windows unit tests", result.returncode == 0, result.stderr[-2000:])


class LossyProxy(threading.Thread):
    def __init__(self, loss=0.0, jitter=0.0, outage=0.0, period=3.0):
        super().__init__(daemon=True)
        self.loss, self.jitter, self.outage, self.period = loss, jitter, outage, period
        self.running = True
        self.front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        self.back = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
        for sock in (self.front, self.back):
            sock.setsockopt(socket.SOL_SOCKET, socket.SO_RCVBUF, 1 << 22)
        self.front.bind(("0.0.0.0", PROXY_PORT))
        self.back.bind(("127.0.0.1", 0))

    def run(self):
        client, queue, order, start = None, [], 0, time.monotonic()
        while self.running:
            wait = max(0.0, queue[0][0] - time.monotonic()) if queue else 0.1
            ready = select.select([self.front, self.back], [], [], min(wait, 0.1))[0]
            now = time.monotonic()
            for sock in ready:
                data, address = sock.recvfrom(4096)
                if sock is self.front:
                    client = address
                blackout = len(data) > 100 and now - start > 2 and (now - start) % self.period < self.outage
                if blackout or random.random() < self.loss:
                    continue
                order += 1
                heapq.heappush(queue, (now + random.random() * self.jitter, order, sock is self.front, data))
            while queue and queue[0][0] <= time.monotonic():
                _, _, forward, data = heapq.heappop(queue)
                if forward:
                    self.back.sendto(data, ("127.0.0.1", RECEIVER_PORT))
                elif client:
                    self.front.sendto(data, client)
        self.front.close()
        self.back.close()


def audio_scenario(probe, name, rate, max_lost, min_identical=0.0, **network):
    receiver = subprocess.Popen([probe, "audio", str(RECEIVER_PORT), "20", str(rate)], stdout=subprocess.PIPE, text=True)
    receiver.stdout.readline()
    proxy = LossyProxy(**network)
    proxy.start()
    subprocess.run(docker_command("mono", "build/Tests.exe", "stream", "host.docker.internal",
                                  str(PROXY_PORT), "20", str(rate)), check=True, capture_output=True, timeout=120)
    output = receiver.communicate(timeout=60)[0].strip()
    proxy.running = False
    proxy.join()
    result = dict(field.split("=") for field in output.split()[1:])
    passed = (int(result["lost"]) <= max_lost and int(result["skips"]) == 0
              and float(result["identical"]) >= min_identical)
    print(f"      {output}")
    check(f"audio: {name}", passed, output)


def control_peer(code, port=CONTROL_PORT, name=CONTAINER):
    subprocess.run(["docker", "rm", "-f", name], capture_output=True)
    process = subprocess.Popen(docker_command("mono", "build/Tests.exe", "control", "host.docker.internal",
                                              str(port), code, "90", name=name),
                               stdout=subprocess.PIPE, text=True)
    return process, collect(process)


def stop_peer(process, name=CONTAINER):
    subprocess.run(["docker", "rm", "-f", name], capture_output=True)
    process.wait()


def control_server(probe):
    process = subprocess.Popen([probe, "control", str(CONTROL_PORT), CODE], stdin=subprocess.PIPE,
                               stdout=subprocess.PIPE, text=True)
    lines = collect(process)
    wait_for(lines, "ready")
    return process, lines


def tell(server, command):
    server.stdin.write(command + "\n")
    server.stdin.flush()


def events(lines, start):
    return [line for line in lines[start:] if not line.startswith("state")]


def control_scenarios(probe):
    server, mac = control_server(probe)

    peer, pc = control_peer("ZZZZZZZZZZZZZZZZ")
    check("control: wrong code is rejected", wait_for(pc, "state CodeRejected"), pc)
    tell(server, "script")
    tell(server, "status")
    check("control: wrong code gets no session", wait_for(mac, "status connected=false rejected=true"), mac)
    time.sleep(1)
    check("control: wrong code receives no input", not events(pc, 0), pc)
    stop_peer(peer)

    for junk in [b"", b"x" * 5, os.urandom(48), os.urandom(5000)] * 5:
        with socket.create_connection(("127.0.0.1", CONTROL_PORT), 2) as sock:
            sock.sendall(junk)
    time.sleep(1)

    peer, pc = control_peer(CODE.lower())
    check("control: connects after junk traffic", wait_for(pc, "state Connected") and wait_for(mac, "peer connected"), pc)
    time.sleep(2.5)
    start = len(pc)
    tell(server, "script")
    time.sleep(2)
    expected = ["move 12 -7", "button 0 1", "move 3 4", "button 0 0", "wheel 30 -12", "key 1E 1", "key 1E 0",
                "key 1D 1", "key 2E 1", "key 2E 0", "key 1D 0", "key 4Be 1", "key 4Be 0"]
    check("control: input arrives once and in order", events(pc, start) == expected, events(pc, start))

    shared = "pad " "01" "0080" "0000" "0100" "FF7F" "0000" "0000" "00" "0100" "00"
    start = len(pc)
    tell(server, "pads")
    time.sleep(1.5)
    check("control: two pads reach the PC as one, and silence releases them",
          events(pc, start) == [shared, "pad detach"], events(pc, start))
    start = len(pc)
    tell(server, "pads")
    tell(server, "unplug")
    time.sleep(0.25)
    check("control: unplugging the pads removes the virtual one at once",
          events(pc, start) == [shared, "pad detach"], events(pc, start))
    time.sleep(1)

    released = sorted(["key 11 0", "key 2A 0", "button 1 0"])
    start = len(pc)
    tell(server, "hold")
    time.sleep(1)
    check("control: held input arrives", events(pc, start) == ["key 2A 1", "key 11 1", "button 1 1"], events(pc, start))
    mark, stalled = len(mac), time.time()
    subprocess.run(["docker", "pause", CONTAINER], check=True, capture_output=True)
    returned = wait_for(mac, "peer lost remote=false", mark, timeout=5)
    took = time.time() - stalled
    check(f"control: a silent PC returns control to the Mac ({took:.1f} s)", returned and took < 2.5, mac[mark:])
    time.sleep(1.5)
    start, mark = len(pc), len(mac)
    subprocess.run(["docker", "unpause", CONTAINER], check=True, capture_output=True)
    time.sleep(5)
    check("control: the PC releases held input", sorted(events(pc, start)) == released, events(pc, start))
    check("control: the PC reconnects by itself", wait_for(mac, "peer connected", mark), mac[mark:])

    tell(server, "hold")
    time.sleep(1)
    start = len(pc)
    server.stdin.close()
    server.wait()
    time.sleep(4)
    check("control: quitting the Mac app releases held input", sorted(events(pc, start)) == released, events(pc, start))
    stop_peer(peer)
    replacement_scenario(probe)
    slow_client_scenario(probe)
    tampering_scenario(probe)


def replacement_scenario(probe):
    server, mac = control_server(probe)
    first, first_log = control_peer(CODE)
    wait_for(mac, "peer connected")
    time.sleep(1)
    tell(server, "hold")
    time.sleep(1)
    mark, start = len(mac), len(first_log)
    second_name = CONTAINER + "-second"
    second, second_log = control_peer(CODE, name=second_name)
    check("control: a second PC takes over in Mac mode",
          wait_for(mac, "peer connected remote=false", mark), mac[mark:])
    check("control: the replaced PC releases held input", wait_for(first_log, "button 1 0", start), first_log[start:])
    stop_peer(second, second_name)
    stop_peer(first)
    server.stdin.close()
    server.wait()


def slow_client_scenario(probe):
    server, mac = control_server(probe)
    with socket.create_connection(("127.0.0.1", CONTROL_PORT), 2) as slow:
        started = time.time()
        slow.settimeout(1)
        closed = False
        while not closed and time.time() - started < 8:
            try:
                slow.sendall(b"x")
                closed = slow.recv(64) == b""
            except socket.timeout:
                pass
            except OSError:
                closed = True
        took = time.time() - started
    check(f"control: a trickling client is cut off ({took:.1f} s)", closed and took < 5, took)
    server.stdin.close()
    server.wait()


def pump(source, target, tamper_chunk=None):
    chunk = 0
    try:
        while data := source.recv(4096):
            chunk += 1
            if chunk == tamper_chunk:
                data = data[:20] + bytes([data[20] ^ 1]) + data[21:]
            target.sendall(data)
    except OSError:
        pass
    for sock in (source, target):
        try:
            sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass


def tampering_scenario(probe):
    server, _ = control_server(probe)
    listener = socket.create_server(("0.0.0.0", TAMPER_PORT))

    def accept():
        tamper_chunk = 6
        while True:
            try:
                near = listener.accept()[0]
            except OSError:
                return
            far = socket.create_connection(("127.0.0.1", CONTROL_PORT))
            threading.Thread(target=pump, args=(near, far), daemon=True).start()
            threading.Thread(target=pump, args=(far, near, tamper_chunk), daemon=True).start()
            tamper_chunk = None

    threading.Thread(target=accept, daemon=True).start()
    peer, pc = control_peer(CODE, TAMPER_PORT)
    check("control: tampering drops the connection",
          wait_for(pc, "state Connected") and wait_for(pc, "state ConnectionLost"), pc)
    check("control: tampered data injects nothing", not events(pc, 0), pc)
    stop_peer(peer)
    listener.close()
    server.stdin.close()
    server.wait()


def main():
    if not shutil.which("docker"):
        sys.exit("Docker is required")
    probe = build()
    windows_unit_tests()
    audio_scenario(probe, "clean network, 48 kHz", 48000, 0, min_identical=99.9)
    audio_scenario(probe, "3% loss, 15 ms jitter", 48000, 2, loss=0.03, jitter=0.015)
    audio_scenario(probe, "5% loss, 20 ms jitter, 96 kHz", 96000, 2, loss=0.05, jitter=0.02)
    audio_scenario(probe, "10% loss, 30 ms jitter, 50 ms outages", 48000, 12, loss=0.10, jitter=0.03, outage=0.05)
    control_scenarios(probe)
    print("ALL PASSED" if not failures else f"FAILED {len(failures)}")
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()
