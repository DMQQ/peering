import subprocess, sys, re
R = subprocess.run(['git', 'rev-parse', '--show-toplevel'], capture_output=True, text=True, check=True).stdout.strip()
def hunks(path):
    d = subprocess.run(['git', '-C', R, 'diff', '-U0', '--', path], capture_output=True, text=True).stdout
    lines = d.split('\n')
    head, body, cur = [], [], None
    for l in lines:
        if l.startswith('@@'):
            cur = [l]; body.append(cur)
        elif cur is None:
            head.append(l)
        else:
            cur.append(l)
    return head, body
def show(path, pat, invert=True):
    head, body = hunks(path)
    rx = re.compile(pat, re.I)
    for i, h in enumerate(body):
        hit = any(rx.search(l) for l in h[1:] if l[:1] in '+-')
        if hit != invert:
            print('  [%d] %s' % (i, h[0][:40]))
            for l in h[1:6]:
                if l: print('      ' + l[:150])
def stage(path, pat=None, picks=None, drop=None):
    head, body = hunks(path)
    rx = re.compile(pat, re.I) if pat else None
    chosen = []
    for i, h in enumerate(body):
        hit = rx is not None and any(rx.search(l) for l in h[1:] if l[:1] in '+-')
        if picks is not None and i in picks: hit = True
        if drop is not None and i in drop: hit = False
        if hit: chosen.append(h)
    if not chosen: print('nothing chosen for', path); return
    patch = '\n'.join(head + [l for h in chosen for l in h])
    if not patch.endswith('\n'): patch += '\n'
    r = subprocess.run(['git', '-C', R, 'apply', '--cached', '--unidiff-zero', '-'], input=patch, text=True, capture_output=True)
    print(path.split('/')[-1], 'staged %d of %d hunks' % (len(chosen), len(body)), r.stderr.strip()[:200])
