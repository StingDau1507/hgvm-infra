"""D-2: hgvm-fwd.py – chuyển nguyên luồng TCP (2 chiều, nhiều kết nối), đích chết thì đóng khách, FWD_MAP sai bị từ chối."""
import asyncio
import importlib.util
import os
import socket

import pytest

spec = importlib.util.spec_from_file_location("hgvm_fwd", os.path.join(os.path.dirname(__file__), "..", "deploy", "role", "hgvm-fwd.py"))
F = importlib.util.module_from_spec(spec)
spec.loader.exec_module(F)


def free_port():
    s = socket.socket(); s.bind(("127.0.0.1", 0)); p = s.getsockname()[1]; s.close(); return p


def test_parse():
    assert F.parse("0.0.0.0:8092=192.168.88.178:8092,127.0.0.1:8093=127.0.0.1:8090") == [
        (("0.0.0.0", 8092), ("192.168.88.178", 8092)), (("127.0.0.1", 8093), ("127.0.0.1", 8090))]
    for bad in ("", "8092=1.2.3.4:1", "a:b=c:d", "1.2.3.4:1"):
        with pytest.raises(ValueError):
            F.parse(bad)


def test_forward_bidirectional_and_dead_target():
    async def run():
        up = free_port(); lp = free_port(); dead = free_port(); lp2 = free_port()
        async def echo(r, w):
            d = await r.read(-1)
            w.write(b"OK:" + d); await w.drain(); w.close()
        srv = await asyncio.start_server(echo, "127.0.0.1", up)
        ready = asyncio.Event()
        task = asyncio.create_task(F.main("127.0.0.1:%d=127.0.0.1:%d,127.0.0.1:%d=127.0.0.1:%d" % (lp, up, lp2, dead), 2, ready))
        await ready.wait()
        async def one(i):
            r, w = await asyncio.open_connection("127.0.0.1", lp)
            body = b"GET / HTTP/1.1\r\nX-Forwarded-For: 10.77.1.%d\r\n\r\n" % i + b"x" * 70000
            w.write(body); w.write_eof(); await w.drain()
            got = await r.read(-1); w.close()
            return got == b"OK:" + body
        assert all(await asyncio.gather(*[one(i) for i in range(5)]))     # nguyên vẹn, header giữ nguyên
        r, w = await asyncio.open_connection("127.0.0.1", lp2)               # đích chết -> khách bị đóng, không treo
        assert await asyncio.wait_for(r.read(-1), 5) == b""
        task.cancel(); srv.close()
    asyncio.run(run())
