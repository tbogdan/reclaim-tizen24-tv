#!/usr/bin/env python3
# Tiny TCP relay so sdb can reach the TV: sdb connects to 127.0.0.1:<listen_port>; the outgoing
# connection uses <source_ip>, which must be the "Host PC IP" configured in the TV's Developer Mode.
# usage: relay.py <listen_port> <tv_ip> <tv_port> <source_ip>
import socket, threading, sys

if len(sys.argv) < 5:
    print("usage: relay.py <listen_port> <tv_ip> <tv_port> <source_ip>")
    sys.exit(2)

LPORT = int(sys.argv[1]); THOST = sys.argv[2]; TPORT = int(sys.argv[3]); SRC = (sys.argv[4], 0)

def pipe(a, b):
    try:
        while True:
            d = a.recv(65536)
            if not d:
                break
            b.sendall(d)
    except Exception:
        pass
    try:
        b.shutdown(socket.SHUT_WR)
    except Exception:
        pass

def handle(c):
    s = socket.socket()
    try:
        s.bind(SRC)
        s.connect((THOST, TPORT))
    except Exception as e:
        print("relay connect error:", e, flush=True)
        try:
            s.close()
        except Exception:
            pass
        c.close()
        return
    threading.Thread(target=pipe, args=(c, s), daemon=True).start()
    pipe(s, c)
    try:
        c.close()
    except Exception:
        pass

srv = socket.socket()
srv.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
srv.bind(('127.0.0.1', LPORT))
srv.listen(8)
print("relay listening on 127.0.0.1:%d -> %s:%d (source %s)" % (LPORT, THOST, TPORT, SRC[0]), flush=True)
while True:
    c, _ = srv.accept()
    threading.Thread(target=handle, args=(c,), daemon=True).start()
