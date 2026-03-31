# Playdate WiFi RTT Test

Measures round-trip TCP latency from a Playdate to a server. Displays per-frame RTT on screen. Used to validate networking viability for real-time multiplayer on Playdate hardware.

## What it does

Connects to a TCP echo server, sends 8-byte ping packets (timestamp + last RTT), measures round-trip time. Displays RTT in milliseconds on the Playdate screen.

## Results

On local WiFi (2014-era router, moderate interference):
- Min: 32ms
- Avg: 46ms
- Typical: 32-33ms (75% of samples)

RTT clusters at 33ms intervals due to the Playdate's frame-quantized TCP polling at 30fps. Actual network latency is under 10ms — the 33ms floor is the polling interval.

## Setup

### Prerequisites

```sh
brew install odin arm-none-eabi-gcc python3
```

Download the [Playdate SDK](https://play.date/dev/) and set `PLAYDATE_SDK_PATH`.

### Clone with bindings

```sh
git clone https://github.com/samuelmueller-dev/playdate-nettest.git
cd playdate-nettest
mkdir -p libs
git clone https://github.com/samuelmueller-dev/odin-playdate.git libs/odin-playdate
```

### Build

```sh
./build.sh
```

### Deploy

```sh
# Connect Playdate via USB, put in Data Disk mode
cp -R build/out/nettest.pdx /Volumes/PLAYDATE/Games/
```

### Run the echo server

```sh
python3 echo_server.py
```

Update the server IP in `src/main.odin` to match your machine's local IP before building.

## Files

| File | Purpose |
|------|---------|
| `src/main.odin` | Playdate app — connects, pings, displays RTT |
| `echo_server.py` | TCP echo server with RTT logging |
| `build.sh` | ARM cross-compilation pipeline |
| `tools/device_stubs/` | C runtime stubs for freestanding ARM |
