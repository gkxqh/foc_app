#!/usr/bin/env python3
"""静态预览服务器（no-store：保证刷新永远拿到最新构建）"""
import http.server
import functools

HOST, PORT = "127.0.0.1", 8123
DIR = r"C:\Users\Neko\Documents\feiyang\.tmp\foc_app_v2\build\web"


class NoCacheHandler(http.server.SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header("Cache-Control", "no-store, must-revalidate")
        self.send_header("Expires", "0")
        super().end_headers()

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    handler = functools.partial(NoCacheHandler, directory=DIR)
    http.server.ThreadingHTTPServer((HOST, PORT), handler).serve_forever()
