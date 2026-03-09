from __future__ import print_function
import os
import sys

if sys.version_info[0] < 3:
    from BaseHTTPServer import BaseHTTPRequestHandler, HTTPServer
else:
    from http.server import BaseHTTPRequestHandler, HTTPServer

CACHE_FILE = '/tmp/home_usage_metrics.txt'


class MetricsHandler(BaseHTTPRequestHandler):

    def do_GET(self):
        if self.path == '/metrics':
            if os.path.exists(CACHE_FILE):
                with open(CACHE_FILE, 'r') as f:
                    content = f.read()
            else:
                content = '# no data yet; waiting for first cron run\n'

            encoded = content.encode('utf-8') if sys.version_info[0] >= 3 else content
            self.send_response(200)
            self.send_header('Content-Type', 'text/plain; version=0.0.4; charset=utf-8')
            self.send_header('Content-Length', str(len(encoded)))
            self.end_headers()
            self.wfile.write(encoded)
        else:
            self.send_response(404)
            self.end_headers()

    def log_message(self, format, *args):  # pylint: disable=redefined-builtin
        pass  # suppress per-request access log noise


def run_server():
    port = 9106
    print("Starting server on port {}".format(port))
    httpd = HTTPServer(('0.0.0.0', port), MetricsHandler)
    httpd.serve_forever()


if __name__ == "__main__":
    run_server()
