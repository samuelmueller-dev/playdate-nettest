package main

import "base:runtime"
import "core:c"
import playdate "ext:odin-playdate"

global_ctx: runtime.Context
pd_api: ^playdate.Api
frame: u32 = 0

// Net test state
NET_SERVER :: "YOUR_SERVER_IP"
NET_PORT :: c.int(9000)

tcp_conn: ^playdate.TCP_Connection
net_state: enum { Idle, Connecting, Pinging, Failed }
send_time: u32
rtt: i32 = -1
ping_count: int
ping_timer: int
waiting: bool
connected: bool

@(export)
eventHandler :: proc "c" (api: ^playdate.Api, event: playdate.System_Event, arg: u32) -> i32 {
	#partial switch event {
	case .Init:
		global_ctx = playdate.playdate_context_create(api)
		context = global_ctx
		pd_api = api
		api.system.log_to_console("nettest started!")
		api.system.set_update_callback(update, nil)
	case .Terminate:
		playdate.playdate_context_destroy(&global_ctx)
	}
	return 0
}

write_num :: proc(buf: []byte, start: int, val: int) -> int {
	if val == 0 {
		buf[start] = '0'
		return start + 1
	}
	v := val
	if v < 0 {
		buf[start] = '-'
		return write_num(buf, start + 1, -v)
	}
	digits: [10]byte
	di := 0
	for v > 0 {
		digits[di] = byte('0' + v % 10)
		di += 1
		v /= 10
	}
	i := start
	for j := di - 1; j >= 0; j -= 1 {
		buf[i] = digits[j]
		i += 1
	}
	return i
}

draw_str :: proc(text: cstring, x, y: c.int) {
	len := 0
	ptr := transmute([^]byte)text
	for ptr[len] != 0 do len += 1
	pd_api.graphics.draw_text(text, uint(len), nil, x, y)
}

// TCP open callback
tcp_open_callback :: proc "c" (connection: ^playdate.TCP_Connection, err: playdate.Net_Err, userdata: rawptr) {
	if err == .OK {
		connected = true
	} else {
		net_state = .Failed
	}
}

update :: proc "c" (userdata: rawptr) -> playdate.Update_Result {
	context = global_ctx
	gfx := pd_api.graphics
	sys := pd_api.system

	gfx.clear({solid = .White})
	draw_str("NET TEST", 140, 10)
	draw_str("Server:", 20, 40)
	draw_str(NET_SERVER, 90, 40)

	frame += 1

	switch net_state {
	case .Idle:
		draw_str("Press A to connect", 20, 80)
		current, pushed, released: playdate.Buttons
		sys.get_button_state(&current, &pushed, &released)
		if .A in pushed {
			if pd_api.network != nil && pd_api.network.tcp != nil {
				sys.log_to_console("Creating TCP connection...")
				tcp_conn = pd_api.network.tcp.new_connection(NET_SERVER, NET_PORT, false)
				if tcp_conn != nil {
					sys.log_to_console("Opening connection...")
					pd_api.network.tcp.open(tcp_conn, tcp_open_callback, nil)
					net_state = .Connecting
					ping_timer = 0
					connected = false
				} else {
					sys.log_to_console("new_connection returned nil")
					net_state = .Failed
				}
			} else {
				sys.log_to_console("Network API nil!")
				net_state = .Failed
			}
		}

	case .Connecting:
		draw_str("Connecting...", 20, 80)
		ping_timer += 1
		if connected {
			sys.log_to_console("Connected! Starting pings...")
			ping_timer = 0
			send_ping()
			net_state = .Pinging
		} else if ping_timer > 300 { // 10 second timeout
			sys.log_to_console("Connection timeout")
			net_state = .Failed
		}

	case .Pinging:
		draw_str("Connected!", 20, 80)

		if waiting && pd_api.network != nil && pd_api.network.tcp != nil {
			avail := pd_api.network.tcp.get_bytes_available(tcp_conn)
			if avail >= 8 {
				buf: [8]byte
				n := pd_api.network.tcp.read(tcp_conn, &buf[0], 8)
				if n >= 8 {
					now := sys.get_current_time_milliseconds()
					rtt = i32(now - send_time)
					ping_count += 1
					waiting = false
				}
			}
		}

		if !waiting {
			ping_timer += 1
			if ping_timer >= 60 {
				send_ping()
			}
		}

		// Display RTT
		if rtt >= 0 {
			rtt_buf: [32]byte
			i := 0
			for b in transmute([]byte)string("RTT: ") {
				rtt_buf[i] = b
				i += 1
			}
			i = write_num(rtt_buf[:], i, int(rtt))
			for b in transmute([]byte)string("ms") {
				rtt_buf[i] = b
				i += 1
			}
			rtt_buf[i] = 0
			draw_str(cstring(raw_data(rtt_buf[:])), 20, 120)
		}

		count_buf: [32]byte
		ci := 0
		for b in transmute([]byte)string("Pings: ") {
			count_buf[ci] = b
			ci += 1
		}
		ci = write_num(count_buf[:], ci, ping_count)
		count_buf[ci] = 0
		draw_str(cstring(raw_data(count_buf[:])), 20, 140)

	case .Failed:
		draw_str("Connection Failed", 20, 80)
		draw_str("Check server/wifi", 20, 100)
	}

	// WiFi status
	if pd_api.network != nil {
		status := pd_api.network.get_status()
		switch status {
		case .Not_Connected: draw_str("WiFi: OFF", 20, 180)
		case .Connected:     draw_str("WiFi: ON", 20, 180)
		case .Not_Available: draw_str("WiFi: N/A", 20, 180)
		}
	} else {
		draw_str("WiFi: no API", 20, 180)
	}

	draw_str("B: Reset", 20, 200)
	current2, pushed2, released2: playdate.Buttons
	sys.get_button_state(&current2, &pushed2, &released2)
	if .B in pushed2 {
		if tcp_conn != nil && pd_api.network != nil && pd_api.network.tcp != nil {
			pd_api.network.tcp.close(tcp_conn)
			pd_api.network.tcp.release(tcp_conn)
			tcp_conn = nil
		}
		net_state = .Idle
		rtt = -1
		ping_count = 0
		connected = false
	}

	return .Update_Display
}

send_ping :: proc() {
	if tcp_conn == nil || pd_api.network == nil || pd_api.network.tcp == nil do return

	send_time = pd_api.system.get_current_time_milliseconds()

	ping_data: [8]byte
	ts := send_time
	last_rtt := u32(max(rtt, 0))
	ping_data[0] = byte(ts & 0xFF)
	ping_data[1] = byte((ts >> 8) & 0xFF)
	ping_data[2] = byte((ts >> 16) & 0xFF)
	ping_data[3] = byte((ts >> 24) & 0xFF)
	ping_data[4] = byte(last_rtt & 0xFF)
	ping_data[5] = byte((last_rtt >> 8) & 0xFF)
	ping_data[6] = byte((last_rtt >> 16) & 0xFF)
	ping_data[7] = byte((last_rtt >> 24) & 0xFF)
	pd_api.network.tcp.write(tcp_conn, &ping_data[0], 8)
	waiting = true
	ping_timer = 0
}
