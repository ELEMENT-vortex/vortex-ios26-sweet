#!/usr/bin/env python3
"""Receive sweet's live kernel console (UDP 192.168.7.1:5140, bsd/dev/sweet_usb.c ud_log_thread) into a file."""
import socket, sys, time
out = sys.argv[1]
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(('0.0.0.0', 5140))
with open(out, 'ab', buffering=0) as f:
    while True:
        d, _ = s.recvfrom(65536)
        f.write(d)
