#!/usr/bin/env python3
"""TCP echo server for grid-battle networking spike test.

Usage:
    python3 tools/echo_server.py

Echoes back all received bytes. The client embeds its measured RTT in each
8-byte ping packet (4 bytes timestamp + 4 bytes last RTT). The server
decodes and logs the client-reported RTT.

Results logged to tools/net_test_results.log
"""

import socket
import struct
import threading
import time
import os

PORT = 9000
LOG_DIR = os.path.dirname(os.path.abspath(__file__))
LOG_FILE = os.path.join(LOG_DIR, "net_test_results.log")


def handle_client(conn, addr):
    log(f"[+] Connected: {addr}")
    ping_count = 0
    rtt_values = []

    try:
        while True:
            data = conn.recv(1024)
            if not data:
                break
            conn.sendall(data)

            # Decode RTT from 8-byte packets
            i = 0
            while i + 8 <= len(data):
                _timestamp = struct.unpack_from("<I", data, i)[0]
                client_rtt = struct.unpack_from("<I", data, i + 4)[0]
                i += 8
                ping_count += 1

                if client_rtt > 0:
                    rtt_values.append(client_rtt)
                    log(f"    Ping #{ping_count} from {addr[0]} — client RTT: {client_rtt}ms")

    except ConnectionResetError:
        pass
    finally:
        # Summary on disconnect
        log(f"[-] Disconnected: {addr}")
        log(f"    Total pings: {ping_count}")
        if rtt_values:
            avg = sum(rtt_values) / len(rtt_values)
            mn = min(rtt_values)
            mx = max(rtt_values)
            log(f"    RTT samples: {len(rtt_values)}")
            log(f"    RTT min/avg/max: {mn}/{avg:.1f}/{mx} ms")

            # Verdict
            if avg < 33:
                log(f"    VERDICT: Excellent — lockstep at 30fps viable")
            elif avg < 66:
                log(f"    VERDICT: Good — 1-frame input buffer needed")
            elif avg < 100:
                log(f"    VERDICT: Marginal — 2-frame buffer, noticeable delay")
            else:
                log(f"    VERDICT: Poor — consider async/turn-based")
        else:
            log(f"    No RTT data received (first ping has no prior RTT)")

        log("")
        conn.close()


def log(msg):
    timestamp = time.strftime("%Y-%m-%d %H:%M:%S")
    line = f"[{timestamp}] {msg}"
    print(line)
    with open(LOG_FILE, "a") as f:
        f.write(line + "\n")


def main():
    with open(LOG_FILE, "w") as f:
        f.write(f"=== Grid Battle Net Test Results ===\n")
        f.write(f"Started: {time.strftime('%Y-%m-%d %H:%M:%S')}\n")
        f.write(f"Port: {PORT}\n\n")

    srv = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    srv.bind(("0.0.0.0", PORT))
    srv.listen(4)

    import subprocess
    result = subprocess.run(["ifconfig"], capture_output=True, text=True)
    for line in result.stdout.splitlines():
        line = line.strip()
        if line.startswith("inet ") and "127.0.0.1" not in line:
            ip = line.split()[1]
            log(f"  -> Local IP: {ip}")

    log(f"Echo server listening on 0.0.0.0:{PORT}")
    log("Waiting for connections...")
    log("(Client RTT values will be logged as they arrive)")
    log("")

    while True:
        conn, addr = srv.accept()
        threading.Thread(target=handle_client, args=(conn, addr), daemon=True).start()


if __name__ == "__main__":
    main()
