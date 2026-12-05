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
    assert F.parse("http+0.0.0.0:8092=192.168.88.178:8092,127.0.0.1:8093=127.0.0.1:8090") == [
        (("0.0.0.0", 8092), ("192.168.88.178", 8092), "http"), (("127.0.0.1", 8093), ("127.0.0.1", 8090), "tcp")]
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


def test_rewrite_appends_real_ip_and_drops_spoof_headers():
    h = (b"GET /x HTTP/1.1\r\nHost: a\r\nX-Forwarded-For: 192.168.88.5\r\nX-Real-IP: 192.168.88.6\r\n"
         b"Forwarded: for=1.1.1.1\r\nConnection: keep-alive\r\nx-forwarded-for: 10.0.0.9")
    out = F.rewrite(h, "192.168.40.7")
    assert out.endswith(b"\r\n\r\n")
    lines = out[:-4].split(b"\r\n")
    assert lines[0] == b"GET /x HTTP/1.1" and b"Host: a" in lines
    assert [l for l in lines if l.lower().startswith(b"x-forwarded-for")] == [b"X-Forwarded-For: 192.168.88.5, 10.0.0.9, 192.168.40.7"]
    assert not any(l.lower().startswith((b"x-real-ip", b"forwarded", b"connection: keep")) for l in lines)
    assert lines[-1] == b"Connection: close"
    # gate (127.0.0.1) mang XFF 10.77.x -> giữ, nối 127.0.0.1 (đích tin 127/8 -> vẫn ra 10.77.x)
    assert b"X-Forwarded-For: 10.77.0.5, 127.0.0.1" in F.rewrite(b"GET / HTTP/1.1\r\nX-Forwarded-For: 10.77.0.5", "127.0.0.1")


@pytest.mark.parametrize("bad", [
    b"GET / HTTP/1.1\r\nFoo: a\rX-Forwarded-For: 192.168.88.5",     # \r lẻ
    b"GET / HTTP/1.1\r\nFoo: a\r\n X-Forwarded-For: 192.168.88.5",  # dòng gập
    b"GET / HTTP/1.1\r\nX-Forwarded-For : 192.168.88.5",              # tên có khoảng trắng
    b"GET / HTTP/1.1\r\nnocolon",
    b"GARBAGE",
    b"GET / SSH-2.0",
])
def test_rewrite_rejects_odd(bad):
    assert F.rewrite(bad, "1.2.3.4") is None


def test_rewrite_bare_lf_lines_are_separate_headers():
    # \n lẻ được coi là xuống dòng (như h11) -> header XFF giả bị gộp, IP thật nằm CUỐI
    out = F.rewrite(b"GET / HTTP/1.1\nFoo: a\nX-Forwarded-For: 192.168.88.5", "192.168.40.7")
    assert b"X-Forwarded-For: 192.168.88.5, 192.168.40.7" in out and out.count(b"X-Forwarded-For") == 1


def test_http_mode_end_to_end():
    async def run():
        up = free_port(); lp = free_port()
        seen = []
        async def srv_h(r, w):
            head = await r.readuntil(b"\r\n\r\n")
            seen.append(head)
            body = b"y" * 200000
            w.write(b"HTTP/1.1 206 Partial\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % len(body) + body)
            await w.drain(); w.close()
        srv = await asyncio.start_server(srv_h, "127.0.0.1", up)
        ready = asyncio.Event()
        task = asyncio.create_task(F.main("http+127.0.0.1:%d=127.0.0.1:%d" % (lp, up), 2, ready))
        await ready.wait()
        r, w = await asyncio.open_connection("127.0.0.1", lp)
        # hai yêu cầu dồn một lần (pipelining): yêu cầu 2 giả XFF -> không được tới đích
        w.write(b"GET /v HTTP/1.1\r\nHost: a\r\nRange: bytes=0-\r\nX-Forwarded-For: 192.168.88.5\r\n\r\n"
                b"GET /admin HTTP/1.1\r\nX-Forwarded-For: 192.168.88.5\r\n\r\n")
        await w.drain()
        got = await asyncio.wait_for(r.read(-1), 5)
        assert got.startswith(b"HTTP/1.1 206") and got.endswith(b"y" * 1000) and len(got) > 200000
        assert len(seen) == 1 and b"X-Forwarded-For: 192.168.88.5, 127.0.0.1\r\n" in seen[0] and b"Range: bytes=0-" in seen[0]
        w.close()
        # header lạ -> 400, đích không nhận gì
        r, w = await asyncio.open_connection("127.0.0.1", lp)
        w.write(b"GET / HTTP/1.1\r\nFoo: a\r\n X-Forwarded-For: 1.1.1.1\r\n\r\n"); await w.drain()
        assert (await asyncio.wait_for(r.read(-1), 5)).startswith(b"HTTP/1.1 400") and len(seen) == 1
        task.cancel(); srv.close()
    asyncio.run(run())


def test_http_mode_head_timeout():
    async def run():
        lp = free_port()
        srv = await asyncio.start_server(F.handler(("127.0.0.1", 9), 1, "http", head_timeout=0.5), "127.0.0.1", lp)
        r, w = await asyncio.open_connection("127.0.0.1", lp)
        w.write(b"GET / HTTP/1.1\r\nHost: a\r\n"); await w.drain()     # không bao giờ xong header
        assert (await asyncio.wait_for(r.read(-1), 5)).startswith(b"HTTP/1.1 400")
        srv.close()
    asyncio.run(run())
