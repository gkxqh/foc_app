#!/usr/bin/env python3
"""静态预览服务器（no-store：保证刷新永远拿到最新构建）"""
import http.server
import functools
import sys

# 端口默认 8091：IdP 的 focapp_native 客户端登记的本地回调是
# http://127.0.0.1:8091/auth.html（oidc_service 用「当前 origin + /auth.html」
# 动态生成回调地址，端口不在登记名单里统一登录就会被拒）。换端口要连登记一起改。
HOST = "127.0.0.1"
PORT = int(sys.argv[1]) if len(sys.argv) > 1 else 8091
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
