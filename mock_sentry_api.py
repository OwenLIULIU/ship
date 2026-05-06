from http.server import BaseHTTPRequestHandler, HTTPServer
import json

served = False

class MockSentryHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        global served
        self.send_response(200)
        self.send_header('Content-type', 'application/json')
        self.end_headers()
        
        if not served:
            served = True
            response = {
                "data": [
                    {
                        "id": "123456789",
                        "project": {
                            "name": "harness_test_1"
                        },
                        "title": "ZeroDivisionError: division by zero",
                        "culprit": "app.crash",
                        "metadata": {
                            "type": "ZeroDivisionError",
                            "value": "division by zero",
                            "filename": "app.py",
                            "function": "crash",
                            "display_title_with_tree_label": "ZeroDivisionError in app.crash"
                        }
                    }
                ]
            }
        else:
            response = {"data": []}
            
        self.wfile.write(json.dumps(response).encode('utf-8'))

def run(server_class=HTTPServer, handler_class=MockSentryHandler, port=8091):
    server_address = ('', port)
    httpd = server_class(server_address, handler_class)
    print(f'Starting mock Sentry server on port {port}...')
    httpd.serve_forever()

if __name__ == '__main__':
    run()
