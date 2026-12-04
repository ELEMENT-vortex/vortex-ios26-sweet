#!/usr/bin/env python3
"""Extract one member of a remote IPSW (zip) with HTTP range requests, without downloading the whole file.
Meant for Apple's CDN (updates.cdn-apple.com). Output is an Apple file: keep it out of git and do not redistribute.
  fetch-ipsw-member.py URL MEMBER OUT       e.g. MEMBER = Firmware/all_flash/DeviceTree.n104ap.im4p
"""
import io, sys, urllib.request, zipfile


class HttpFile(io.RawIOBase):
    def __init__(self, url):
        self.url, self.pos = url, 0
        req = urllib.request.Request(url, method='HEAD', headers={'User-Agent': 'fetch-ipsw-member/1'})
        with urllib.request.urlopen(req, timeout=60) as r:
            self.size = int(r.headers['Content-Length'])
            if r.headers.get('Accept-Ranges') != 'bytes':
                raise SystemExit('server does not support range requests')

    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos

    def seek(self, off, whence=0):
        self.pos = {0: off, 1: self.pos + off, 2: self.size + off}[whence]
        return self.pos

    def readinto(self, b):
        n = min(len(b), self.size - self.pos)
        if n <= 0:
            return 0
        rng = f'bytes={self.pos}-{self.pos + n - 1}'
        for attempt in range(5):
            try:
                req = urllib.request.Request(self.url, headers={'Range': rng, 'User-Agent': 'fetch-ipsw-member/1'})
                with urllib.request.urlopen(req, timeout=120) as r:
                    data = r.read()
                break
            except OSError:
                if attempt == 4:
                    raise
        b[:len(data)] = data
        self.pos += len(data)
        return len(data)


def main():
    url, member, out = sys.argv[1:4]
    z = zipfile.ZipFile(io.BufferedReader(HttpFile(url), buffer_size=1 << 20))
    if member == '--list':
        for i in z.infolist():
            print(f'{i.file_size:>12} {i.filename}')
        return
    info = z.getinfo(member)
    with z.open(info) as src, open(out, 'wb') as dst:
        dst.write(src.read())
    print(f'{member}: {info.file_size} bytes, CRC {info.CRC:08x} (verified by zipfile) -> {out}')


if __name__ == '__main__':
    main()
