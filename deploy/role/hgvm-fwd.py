#!/usr/bin/env python3
"""Bộ chuyển tiếp TCP nhỏ cho HOME (D-2/D-3, GĐ C) – chạy trong container hgvm-fwd (mạng host), chỉ thư viện chuẩn.
FWD_MAP="nghe=đích,..."  vd  "http+0.0.0.0:8092=192.168.88.178:8092,127.0.0.1:8093=192.168.88.178:8090"
Mặc định: chuyển nguyên luồng TCP (không đọc/sửa nội dung; header X-Forwarded-For của hgvm-gate giữ nguyên) – CHỈ dùng
cho cổng nghe 127.0.0.1 (chỉ gate gọi).
Tiền tố "http+": cổng mở cho LAN (TV). Đích (.178) tin nguồn home là proxy, nên ở chế độ này MỖI yêu cầu được:
  - NỐI IP thật của khách vào CUỐI X-Forwarded-For (đích lấy IP ngoài cùng bên phải không phải proxy tin cậy -> khách giả
    X-Forwarded-For vẫn ra IP thật; gate (127.0.0.1, được tin) vẫn ra 10.77.x), bỏ X-Real-IP/Forwarded;
  - đặt Connection: close (một yêu cầu một kết nối; phần còn lại của kết nối bị bỏ khi đích trả lời xong);
  - header lạ (dòng gập, \r lẻ, tên không hợp lệ, quá 64 KB, quá 30 s) -> 400 và đóng.
Lỗi nối đích -> đóng kết nối khách (không treo). Không ghi nhật ký nội dung, chỉ đếm."""
import asyncio
import os
import signal
import sys


import re

TOKEN = re.compile(rb"^[!#$%&'*+.^_`|~0-9A-Za-z-]+$")
DROP = {b"connection", b"keep-alive", b"proxy-connection", b"x-real-ip", b"forwarded", b"x-forwarded-for", b"upgrade"}
MAXHDR = 65536


def parse(m):
    """-> [((host, port), (host, port), mode)]  mode = 'tcp' | 'http'"""
    out = []
    for item in [x.strip() for x in (m or "").split(",") if x.strip()]:
        mode = "tcp"
        if item.startswith("http+"):
            mode, item = "http", item[5:]
        lst, _, dst = item.partition("=")
        lh, _, lp = lst.rpartition(":")
        dh, _, dp = dst.rpartition(":")
        if not (lh and lp.isdigit() and dh and dp.isdigit()):
            raise ValueError("FWD_MAP sai: %r" % item)
        out.append(((lh, int(lp)), (dh, int(dp)), mode))
    if not out:
        raise ValueError("FWD_MAP trống")
    return out


async def pipe(r, w):
    """Chép một chiều tới EOF, rồi nửa-đóng chiều ghi (giữ chiều kia cho trả lời – như TCP gốc)."""
    try:
        while True:
            b = await r.read(65536)
            if not b:
                break
            w.write(b)
            await w.drain()
        if w.can_write_eof():
            w.write_eof()
    except (ConnectionError, asyncio.CancelledError, OSError):
        pass


def rewrite(head, peer):
    """head = khối header (không gồm dòng trống cuối). Trả bytes header mới (kết thúc \r\n\r\n) hoặc None nếu lạ."""
    lines = head.split(b"\n")
    lines = [ln[:-1] if ln.endswith(b"\r") else ln for ln in lines]
    if not lines or not lines[0] or any(b"\r" in ln for ln in lines):
        return None
    req = lines[0]
    if len(req.split(b" ")) != 3 or not req.split(b" ")[2].startswith(b"HTTP/1."):
        return None
    xff, keep = [], []
    for ln in lines[1:]:
        if not ln or ln[:1] in (b" ", b"\t"):
            return None                      # dòng trống giữa chừng / dòng gập (obs-fold)
        name, sep, val = ln.partition(b":")
        if not sep or not TOKEN.match(name):
            return None
        n = name.lower()
        if n == b"x-forwarded-for":
            xff.append(val.strip())
        elif n not in DROP:
            keep.append(ln)
    xff = [v for v in xff if v] + [peer.encode()]
    keep += [b"X-Forwarded-For: " + b", ".join(xff), b"Connection: close"]
    return b"\r\n".join([req] + keep) + b"\r\n\r\n"


async def read_head(r):
    buf = b""
    while True:
        i = buf.find(b"\r\n\r\n"); j = buf.find(b"\n\n")
        k = min(x for x in (i if i >= 0 else 1 << 30, j if j >= 0 else 1 << 30))
        if k < 1 << 30:
            end = k + (4 if k == i else 2)
            return buf[:k], buf[end:]
        if len(buf) > MAXHDR:
            return None, b""
        b = await r.read(65536)
        if not b:
            return None, b""
        buf += b


def handler(dst, timeout, mode="tcp", head_timeout=30.0):
    async def h(cr, cw):
        first = b""
        if mode == "http":
            try:
                head, rest = await asyncio.wait_for(read_head(cr), head_timeout)   # hạn TỔNG (chống gửi nhỏ giọt)
            except (OSError, asyncio.TimeoutError, ConnectionError):
                head, rest = None, b""
            peer = (cw.get_extra_info("peername") or ("0.0.0.0",))[0]
            if peer.startswith("::ffff:"):
                peer = peer[7:]
            new = rewrite(head, peer) if head is not None else None
            if new is None:
                try:
                    cw.write(b"HTTP/1.1 400 Bad Request\r\nConnection: close\r\nContent-Length: 0\r\n\r\n")
                    await cw.drain()
                except (OSError, ConnectionError):
                    pass
                cw.close()
                return
            first = new + rest
        try:
            ur, uw = await asyncio.wait_for(asyncio.open_connection(*dst), timeout)
        except (OSError, asyncio.TimeoutError):
            cw.close()
            return
        try:
            if first:
                uw.write(first)
            if mode == "http":
                up = asyncio.ensure_future(pipe(cr, uw))
                await pipe(ur, cw)           # đích trả lời xong (Connection: close) -> bỏ phần còn lại của khách
                up.cancel()
            else:
                await asyncio.gather(pipe(cr, uw), pipe(ur, cw))
        finally:
            for w in (uw, cw):
                try:
                    w.close()
                except Exception:
                    pass
    return h


async def main(m, timeout=5.0, ready=None):
    servers = []
    for lst, dst, mode in parse(m):
        servers.append(await asyncio.start_server(handler(dst, timeout, mode), lst[0], lst[1], reuse_address=True))
        print("hgvm-fwd: %s:%d -> %s:%d (%s)" % (lst + dst + (mode,)), flush=True)
    if ready:
        ready.set()
    stop = asyncio.Event()
    for s in (signal.SIGTERM, signal.SIGINT):
        try:
            asyncio.get_running_loop().add_signal_handler(s, stop.set)
        except (NotImplementedError, RuntimeError):
            pass
    await stop.wait()
    for s in servers:
        s.close()


if __name__ == "__main__":
    try:
        asyncio.run(main(os.environ.get("FWD_MAP", "")))
    except ValueError as e:
        print(e, file=sys.stderr)
        sys.exit(2)
