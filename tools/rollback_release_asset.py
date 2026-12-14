#!/usr/bin/env python3
"""把 Release v4.0.0 的 iOS 附件从 build33 换回 build32。"""
import json, os, mimetypes, urllib.request, urllib.error, urllib.parse

TOKEN = open('/tmp/gh_token').read().strip()
REPO = '1100-docx/CommissionBook'
TAG = 'v4.0.0'
NEW_IPA = os.path.expanduser('~/Desktop/CommissionBook_4.0.0_build32.ipa')
WANT_NAME = 'CommissionBook_4.0.0_build32.ipa'

def api(url, method='GET', data=None, ctype=None, raw=False):
    req = urllib.request.Request(url, data=data, method=method)
    req.add_header('Authorization', 'token ' + TOKEN)
    req.add_header('Accept', 'application/vnd.github+json')
    if ctype:
        req.add_header('Content-Type', ctype)
    try:
        with urllib.request.urlopen(req, timeout=120) as r:
            body = r.read()
            return r.status, (body if raw else json.loads(body or b'{}'))
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode('utf-8', 'replace')

# 1. 取 release
st, rel = api(f'https://api.github.com/repos/{REPO}/releases/tags/{TAG}')
if st != 200:
    print('取 release 失败', st, rel); raise SystemExit(1)
rid = rel['id']
print('release id:', rid)
assets = rel.get('assets', [])
for a in assets:
    print('  现有附件:', a['id'], a['name'], a['size'])

# 2. 删掉 build33
for a in list(assets):
    if 'build33' in a['name']:
        st, body = api(f"https://api.github.com/repos/{REPO}/releases/assets/{a['id']}", method='DELETE')
        print('删除', a['name'], '->', st)
        if st not in (204, 200):
            print('  删除失败:', body)
    elif a['name'] == WANT_NAME:
        print('build32 已存在，跳过上传:', a['name'])

# 3. 上传 build32
have = [a for a in assets if a['name'] == WANT_NAME and 'build33' not in a['name']]
if not have:
    data = open(NEW_IPA, 'rb').read()
    print('上传', WANT_NAME, len(data), '字节 ...')
    st, body = api(
        f'https://uploads.github.com/repos/{REPO}/releases/{rid}/assets?name={urllib.parse.quote(WANT_NAME)}',
        method='POST', data=data, ctype='application/octet-stream')
    print('上传结果:', st)
    if st not in (201, 200):
        print(body); raise SystemExit(1)
    print('  size:', body['size'], 'state:', body['state'])

# 4. 把说明里的 build33 字样换回 build32
body_txt = rel.get('body') or ''
if 'build33' in body_txt:
    new_body = body_txt.replace('build33', 'build32').replace('build 33', 'build 32')
    st, _ = api(f'https://api.github.com/repos/{REPO}/releases/{rid}', method='PATCH',
                data=json.dumps({'body': new_body}).encode(), ctype='application/json')
    print('更新说明文字 ->', st)
else:
    print('说明里没有 build33 字样，不改')

# 5. 复核
st, rel2 = api(f'https://api.github.com/repos/{REPO}/releases/tags/{TAG}')
print('--- 最终附件 ---')
for a in rel2.get('assets', []):
    print(' ', a['name'], a['size'])
