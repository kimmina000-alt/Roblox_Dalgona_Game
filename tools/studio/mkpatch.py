"""Studio 동기화용 줄 단위 패치 만들기 (2026-11-30 인수인계: docs/HANDOFF_1130.md 4장).
Make a Luau patch script that turns Studio sources (== git base) into the working files.
usage: python mkpatch.py <repo> <base-ref> <out.lua> <file>=<StudioPath> ...
Applies line-range replacements (difflib opcodes) in reverse order, then prints checksums."""
import sys, subprocess, difflib

repo, base, out = sys.argv[1], sys.argv[2], sys.argv[3]
pairs = [a.split('=', 1) for a in sys.argv[4:]]


def lua_str(t):
    # Lua 긴 문자열은 [=[ 바로 뒤 줄바꿈 하나를 버림 → 빈 줄로 시작하는 덩어리는 줄바꿈을 하나 더 붙임 (1214 시험에서 빈 줄이 빠졌음)
    if t.startswith('\n'):
        t = '\n' + t
    n = 1
    while ']' + '=' * n + ']' in t:
        n += 1
    return '[' + '=' * n + '[' + t + ']' + '=' * n + ']'


parts = ['local function ck(s) local x=0 for i=1,#s do x=(x*31+string.byte(s,i))%2147483647 end return x end',
         'local res={}']
for f, path in pairs:
    old = subprocess.run(['git', '-C', repo, 'show', f'{base}:{f}'], capture_output=True).stdout
    old = old.decode('utf-8').replace('\r\n', '\n') if old else None
    new = open(f'{repo}/{f}', encoding='utf-8', newline='').read().replace('\r\n', '\n')
    obj = 'game.' + path
    if old is None:
        parts.append(f'do local s={obj} s.Source={lua_str(new)} table.insert(res,s.Name.."="..ck(s.Source)) end')
        continue
    a, b = old.split('\n'), new.split('\n')
    ops = [o for o in difflib.SequenceMatcher(None, a, b, autojunk=False).get_opcodes() if o[0] != 'equal']
    parts.append(f'do local s={obj} local L=s.Source:gsub("\\r",""):split("\\n")')  # Studio 소스에 CR이 섞여 있어도
    parts.append(f'assert(#L=={len(a)}, s.Name.." base lines "..#L)')
    for tag, i1, i2, j1, j2 in reversed(ops):
        repl = '\n'.join(b[j1:j2])
        body = lua_str(repl) if j2 > j1 else 'nil'
        parts.append(f'do local n={body} local new = n and n:split("\\n") or {{}} for _=1,{i2 - i1} do table.remove(L,{i1 + 1}) end for k=#new,1,-1 do table.insert(L,{i1 + 1},new[k]) end end')
    parts.append('s.Source=table.concat(L,"\\n") table.insert(res,s.Name.."="..ck(s.Source)) end')
parts.append('return table.concat(res," ")')
open(out, 'w', encoding='utf-8', newline='\n').write('\n'.join(parts))
import os
print(os.path.getsize(out))
