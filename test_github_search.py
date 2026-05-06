import urllib.request
import urllib.parse
import os

token = os.popen("/opt/homebrew/bin/gh auth token").read().strip()
q1 = urllib.parse.quote("is:pr is:open author:@me -label:ai-reviewed")
q2 = urllib.parse.quote("is:pr is:open author:OwenLIULIU -label:ai-reviewed")

for name, q in [("@me", q1), ("OwenLIULIU", q2)]:
    url = f"https://api.github.com/search/issues?q={q}"
    req = urllib.request.Request(url, headers={"Authorization": f"token {token}", "User-Agent": "test"})
    try:
        resp = urllib.request.urlopen(req)
        print(f"{name} success: {resp.status}")
    except Exception as e:
        if hasattr(e, 'read'):
            print(f"{name} error: {e.read().decode()}")
        else:
            print(f"{name} error: {e}")
