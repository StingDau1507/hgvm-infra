#!/usr/bin/env python3
"""Bộ chuyển tiếp TCP nhỏ cho HOME (D-2/D-3, GĐ C) – chạy trong container hgvm-fwd (mạng host), chỉ thư viện chuẩn.
FWD_MAP="nghe=đích,..."  vd  "0.0.0.0:8092=192.168.88.178:8092,127.0.0.1:8093=192.168.88.178:8090"
Chuyển nguyên luồng TCP (không đọc/sửa nội dung; header X-Forwarded-For của hgvm-gate giữ nguyên).
Lỗi nối đích -> đóng kết nối khách (không treo). Không ghi nhật ký nội dung, chỉ đếm."""
import asyncio
import os
import signal
import sys


def parse(m):
    out = []
    for item in [x.strip() for x in (m or "").split(",") if x.strip()]:
        lst, _, dst = item.partition("=")
        lh, _, lp = lst.rpartition(":")
        dh, _, dp = dst.rpartition(":")
        if not (lh and lp.isdigit() and dh and dp.isdigit()):
            raise ValueError("FWD_MAP sai: %r" % item)
        out.append(((lh, int(lp)), (dh, int(dp))))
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


def handler(dst, timeout):
    async def h(cr, cw):
        try:
            ur, uw = await asyncio.wait_for(asyncio.open_connection(*dst), timeout)
        except (OSError, asyncio.TimeoutError):
            cw.close()
            return
        try:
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
    for lst, dst in parse(m):
        servers.append(await asyncio.start_server(handler(dst, timeout), lst[0], lst[1], reuse_address=True))
        print("hgvm-fwd: %s:%d -> %s:%d" % (lst + dst), flush=True)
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
