"""Run the standalone API 9+ FFmpeg HTTPS probe against an Android device."""
import argparse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import ssl
import subprocess
import threading


def main():
    p = argparse.ArgumentParser()
    p.add_argument('--serial', required=True)
    p.add_argument('--host', required=True, help='PC LAN IPv4 reachable by the device')
    p.add_argument('--exe', required=True, type=Path)
    p.add_argument('--library', required=True, type=Path)
    p.add_argument('--media', required=True, type=Path)
    p.add_argument('--cert', required=True, type=Path)
    p.add_argument('--key', required=True, type=Path)
    args = p.parse_args()
    media = args.media.read_bytes()

    class Handler(BaseHTTPRequestHandler):
        protocol_version = 'HTTP/1.1'

        def do_GET(self):
            if self.path != '/probe.ts':
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header('Content-Type', 'video/mp2t')
            self.send_header('Content-Length', str(len(media)))
            self.end_headers()
            self.wfile.write(media)

        def log_message(self, fmt, *values):
            print('HTTPS', fmt % values, flush=True)

    server = ThreadingHTTPServer(('0.0.0.0', 0), Handler)
    context = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version = ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(str(args.cert), str(args.key))
    server.socket = context.wrap_socket(server.socket, server_side=True)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    port = server.server_port
    remote_exe = '/data/local/tmp/ijk-wolfssl-https-probe'
    remote_lib = '/data/local/tmp/libijkffmpeg.so'
    remote_ca = '/data/local/tmp/ijk-wolfssl-ca.pem'
    for local, remote in ((args.exe, remote_exe), (args.library, remote_lib),
                          (args.cert, remote_ca)):
        subprocess.check_call(['adb', '-s', args.serial, 'push', str(local), remote])
    subprocess.check_call(['adb', '-s', args.serial, 'shell', 'chmod', '755', remote_exe])
    try:
        for verification in (None, 'verify'):
            cmd = (f'LD_LIBRARY_PATH=/data/local/tmp /data/local/tmp/ijk-wolfssl-https-probe '
                   f'https://{args.host}:{port}/probe.ts'
                   + (f' {verification}' if verification else ''))
            print('PROBE', 'chain-and-host-verification' if verification else 'verification-disabled', flush=True)
            print(subprocess.check_output(['adb', '-s', args.serial, 'shell', cmd],
                                          stderr=subprocess.STDOUT, timeout=60).decode(errors='replace'))
    finally:
        server.shutdown()


if __name__ == '__main__':
    main()
