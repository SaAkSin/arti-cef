#!/usr/bin/env python3
"""받아 둔 MSVC와 Windows SDK를 Chromium이 리눅스에서 쓸 수 있게 꾸민다.
사용: wintc.py 도구폴더 chromium/src
1. depot_tools의 package_from_installed.py와 같은 SetEnv.x64.json, VS_VERSION, win_toolchain.json을 만든다.
2. 대소문자만 다른 #include와 .lib 이름을 찾아 그 이름의 링크를 만든다(리눅스는 대소문자를 구별한다)."""
import collections, json, os, re, sys
T, S = map(os.path.abspath, sys.argv[1:3]); SDK = '10.0.28000.0'
def one(d): x = sorted(os.listdir(os.path.join(T, d))); assert len(x) == 1, (d, x); return d + '/' + x[0]
K = 'Windows Kits/10'
for a, b in (('VC/Tools/MSVC', None), (K + '/Include/' + SDK, None), (K + '/Lib/' + SDK, None)): assert os.path.isdir(os.path.join(T, a)), a
VC = one('VC/Tools/MSVC'); p = lambda s: s.split('/')
inc = [f'{K}/Include/{SDK}/{x}' for x in ('um', 'shared', 'winrt', 'ucrt')] + [VC + '/include', VC + '/atlmfc/include']
def libs(c): return [f'{VC}/lib/{c}', f'{K}/Lib/{SDK}/um/{c}', f'{K}/Lib/{SDK}/ucrt/{c}', f'{VC}/atlmfc/lib/{c}']
for c in ('x64', 'x86'):
    e = collections.OrderedDict(VSINSTALLDIR=[['.\\']], VCINSTALLDIR=[['VC\\']], INCLUDE=[p(x) for x in inc], LIBPATH=[p(f'{K}/UnionMetadata/{SDK}')],
        VCToolsInstallDir=[p(VC)[:-1] + [p(VC)[-1] + '/']], PATH=[p(f'{K}/bin/{SDK}/x64'), p(f'{VC}/bin/Hostx64/{c}')], LIB=[p(x) for x in libs(c)])
    os.makedirs(f'{T}/{K}/bin', exist_ok=True); json.dump({'env': e}, open(f'{T}/{K}/bin/SetEnv.{c}.json', 'w'))
open(T + '/VS_VERSION', 'w').write('2026\n')
run = {c: [os.path.join(d) for d, _, f in os.walk(T + '/VC/Redist') if 'vcruntime140.dll' in [x.lower() for x in f] and f'/{c}/' in d and 'debug' not in d.lower() and 'onecore' not in d.lower()] for c in ('x64', 'x86')}
print('runtime', run)
json.dump({'path': T, 'version': '2026', 'win_sdk': f'{T}/{K}', 'wdk': T + '/wdk', 'runtime_dirs': [(run[c] or [T])[0] for c in ('x64', 'x86')] + ['Arm64Unused']}, open(S + '/build/win_toolchain.json', 'w'))
# 디버깅 도구는 받지 않았다. 같은 SDK의 App Certification Kit에 있는 것을 쓴다.
D = f'{T}/{K}/Debuggers/x64'; os.makedirs(D, exist_ok=True)
if not os.path.lexists(D + '/dbghelp.dll'): os.symlink('../../App Certification Kit/DbgHelp.dll', D + '/dbghelp.dll')
for a in ('dbghelp.dll', 'dbgcore.dll'): print(a, os.path.exists(f'{T}/{K}/Debuggers/x64/{a}'))

# 이름 링크
have, low = set(), collections.defaultdict(list)   # 폴더마다: 소문자 상대 경로 -> 실제 상대 경로
for r in inc + libs('x64') + libs('x86'):
    for d, _, fs in os.walk(os.path.join(T, r)):
        for f in fs: q = os.path.relpath(os.path.join(d, f), os.path.join(T, r)); have.add((r, q)); low[q.lower()].append((r, q))
want = set(); rx = re.compile(rb'^[ \t]*#[ \t]*(?:include|import)[ \t]*[<"]([^>"\n]+)[>"]', re.M); rl = re.compile(rb'([A-Za-z0-9_.\-]+\.lib)\b', re.I)
def scan(path, rxs):
    try: b = open(path, 'rb').read()
    except OSError: return
    for x in rxs:
        for m in x.findall(b): want.add(m.decode('latin1').replace('\\', '/'))
for r in inc:
    for d, _, fs in os.walk(os.path.join(T, r)):
        for f in fs: scan(os.path.join(d, f), (rx, rl))
skip = {'out', '.git', 'node_modules', 'test_data', 'testdata', 'web_tests', 'wpt_internal'}
for d, ds, fs in os.walk(S):
    ds[:] = [x for x in ds if x not in skip and not os.path.islink(os.path.join(d, x))]
    for f in fs:
        if f.endswith(('.h', '.hpp', '.hh', '.inc', '.c', '.cc', '.cpp', '.cxx', '.rc', '.inl', '.idl')): scan(os.path.join(d, f), (rx, rl))
        elif f.endswith(('.gn', '.gni', '.rs')): scan(os.path.join(d, f), (rl,))
n = 0
def link(r, q, w):
    global n
    a = os.path.join(T, r, w)
    if (r, w) in have or os.path.lexists(a): return
    os.makedirs(os.path.dirname(a), exist_ok=True); os.symlink(os.path.relpath(os.path.join(T, r, q), os.path.dirname(a)), a); n += 1
for w in want:
    for r, q in low.get(w.lower(), ()): link(r, q, w)
for l, x in list(low.items()):
    for r, q in x: link(r, q, l)   # 모두 소문자인 이름도 준다
print('링크', n)
