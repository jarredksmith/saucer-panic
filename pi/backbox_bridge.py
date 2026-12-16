#!/usr/bin/env python3
"""Passes score lines from the game to the backbox display.

The game sends short text lines over UDP to port 47800 on this machine. This script
forwards them to the display's USB serial port (115200 baud). It keeps looking for the
display, so the display can be plugged in at any time, and the game runs the same without it.

  backbox_bridge.py            run the bridge (pi/play.sh starts it for you)
  backbox_bridge.py colour     try the next colour setting on the display
  backbox_bridge.py flip       turn the display's picture upside down
  backbox_bridge.py version    print the firmware version the display reports (blank if it is too old to say)
  backbox_bridge.py --port /dev/ttyUSB0 ...   use one particular port
"""
import glob, os, select, socket, sys, termios, time

UDP_PORT = 47800


def find_port(wanted):
    if wanted:
        return wanted if os.path.exists(wanted) else None
    ports = sorted(glob.glob("/dev/ttyUSB*") + glob.glob("/dev/ttyACM*"))
    return ports[0] if ports else None


def open_serial(path):
    fd = os.open(path, os.O_RDWR | os.O_NOCTTY | os.O_NONBLOCK)
    try:
        a = termios.tcgetattr(fd)
        a[0] = 0                                            # no input processing
        a[1] = 0                                            # no output processing
        a[2] = termios.CS8 | termios.CREAD | termios.CLOCAL  # 8 data bits, ignore modem lines
        a[3] = 0                                            # raw
        a[4] = a[5] = termios.B115200
        termios.tcsetattr(fd, termios.TCSANOW, a)
    except termios.error:
        pass          # not a real serial port (a test pipe, say): use it as it is
    return fd


def main():
    args = sys.argv[1:]
    wanted = None
    if "--port" in args:
        i = args.index("--port")
        wanted = args[i + 1]
        del args[i:i + 2]
    if args and args[0] == "version":
        path = find_port(wanted)
        if not path:
            sys.exit(2)                                     # no display plugged in
        fd = open_serial(path)
        time.sleep(2.2)                                     # the board restarts when the port opens
        try:
            os.read(fd, 4096)                               # throw away its start-up chatter
        except OSError:
            pass
        got = b""
        for attempt in range(3):
            os.write(fd, b"V\n")
            end = time.time() + 0.7
            while time.time() < end:
                try:
                    got += os.read(fd, 256)
                except OSError:
                    time.sleep(0.02)
                at = got.find(b"V,")
                if at >= 0 and b"\n" in got[at:]:
                    break
            at = got.find(b"V,")
            if at >= 0 and b"\n" in got[at:]:
                break
        os.close(fd)
        if b"V," in got:
            print(got[got.find(b"V,") + 2:].split(b"\n")[0].decode("ascii", "replace").strip())
        return
    if args and args[0] in ("colour", "color", "flip"):
        path = find_port(wanted)
        if not path:
            sys.exit("No display found. Is its USB cable plugged into the Pi?")
        fd = open_serial(path)
        time.sleep(2.0)                                     # the board restarts when the port opens
        os.write(fd, b"F\n" if args[0] == "flip" else b"C\n")
        time.sleep(0.3)
        os.close(fd)
        print("Sent to", path)
        return

    sock = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    sock.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    try:
        sock.bind(("127.0.0.1", UDP_PORT))
    except OSError:
        sys.exit(0)                                         # another bridge is already running
    fd, path, next_look = None, None, 0.0
    while True:
        now = time.time()
        if fd is None and now >= next_look:
            next_look = now + 2.0
            path = find_port(wanted)
            if path:
                try:
                    fd = open_serial(path)
                    print("display on", path, flush=True)
                except OSError:
                    fd = None
        ready, _, _ = select.select([sock], [], [], 0.5)
        if not ready:
            continue
        data, sender = sock.recvfrom(256)
        # tell the game whether a display is there, so it can free the score area on the main screen
        try:
            sock.sendto(b"1" if fd is not None else b"0", sender)
        except OSError:
            pass
        if fd is None:
            continue
        try:
            os.write(fd, data)
        except BlockingIOError:
            pass                                            # display is busy; the game repeats itself
        except OSError:
            try:
                os.close(fd)
            except OSError:
                pass
            fd = None                                       # unplugged: go back to looking
            print("display gone", flush=True)


if __name__ == "__main__":
    main()
