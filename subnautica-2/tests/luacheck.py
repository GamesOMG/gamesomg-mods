"""A structural check for Lua files, for a machine with no Lua interpreter (Borg-Cube). Not a full parser: it tokenises
(strings, long strings, comments, numbers, names) and checks that every block closes (function / if / do / for / while ...
end, repeat ... until), that brackets balance, that every `if` / `elseif` has its `then` and every `for` / `while` its
`do`, and that no string runs to the end of a line. What it catches is what usually breaks a mod at load.

    python -I tests/luacheck.py FILE.lua [...]      exit 0 = every file passes
    python -I tests/luacheck.py --plant             each planted defect must fail
"""
import re, sys

TOKEN = re.compile(r'''
    (?P<lcomment>--\[(?P<le>=*)\[.*?\](?P=le)\])
  | (?P<comment>--[^\n]*)
  | (?P<lstring>\[(?P<se>=*)\[.*?\](?P=se)\])
  | (?P<string>"(?:\\.|[^"\\\n])*"|'(?:\\.|[^'\\\n])*')
  | (?P<badstring>["'][^\n]*)
  | (?P<number>0[xX][0-9a-fA-F]+|\d+\.?\d*(?:[eE][+-]?\d+)?|\.\d+(?:[eE][+-]?\d+)?)
  | (?P<name>[A-Za-z_][A-Za-z0-9_]*)
  | (?P<op>\.\.\.|\.\.|==|~=|<=|>=|<<|>>|//|::|[-+*/%^#&~|<>=(){}\[\];:,.])
  | (?P<nl>\n)
  | (?P<ws>[ \t\r]+)
  | (?P<other>.)
''', re.S | re.X)
OPEN_BR = {'(': ')', '{': '}', '[': ']'}


def check(src):
    errs, stack, brs, line = [], [], [], 1
    pend = []          # an if/elseif waiting for its then, a for/while waiting for its do
    prev = None
    for m in TOKEN.finditer(src):
        kind, tok = m.lastgroup, m.group()
        if kind in ('le', 'se'):
            kind = 'lcomment' if tok.startswith('--') else 'lstring'
        if kind == 'nl':
            line += 1
            continue
        if kind in ('ws', 'comment'):
            continue
        if kind in ('lcomment', 'lstring'):
            line += tok.count('\n')
            prev = 'value'
            continue
        if kind == 'badstring':
            errs.append(f'line {line}: a string that never closes')
            continue
        if kind == 'other':
            errs.append(f'line {line}: unexpected character {tok!r}')
            continue
        if kind == 'name':
            if tok in ('function',):
                stack.append(('function', line))
            elif tok in ('if',):
                stack.append(('if', line)); pend.append(('then', line))
            elif tok == 'elseif':
                if not stack or stack[-1][0] != 'if':
                    errs.append(f'line {line}: elseif outside an if')
                pend.append(('then', line))
            elif tok == 'then':
                if not pend or pend[-1][0] != 'then':
                    errs.append(f'line {line}: then with no if')
                else:
                    pend.pop()
            elif tok in ('for', 'while'):
                pend.append(('do', line))
            elif tok == 'do':
                if pend and pend[-1][0] == 'do':
                    pend.pop()
                stack.append(('do', line))
            elif tok == 'repeat':
                stack.append(('repeat', line))
            elif tok == 'end':
                if not stack or stack[-1][0] == 'repeat':
                    errs.append(f'line {line}: end with nothing open')
                else:
                    stack.pop()
            elif tok == 'until':
                if not stack or stack[-1][0] != 'repeat':
                    errs.append(f'line {line}: until with no repeat')
                else:
                    stack.pop()
            elif tok == 'else':
                if not stack or stack[-1][0] != 'if':
                    errs.append(f'line {line}: else outside an if')
        elif kind == 'op':
            if tok in OPEN_BR:
                brs.append((tok, line))
            elif tok in (')', '}', ']'):
                if not brs or OPEN_BR[brs[-1][0]] != tok:
                    errs.append(f'line {line}: {tok} does not close ' + (f'{brs[-1][0]} of line {brs[-1][1]}' if brs else 'anything'))
                else:
                    brs.pop()
        prev = kind
    for k, l in stack:
        errs.append(f'line {l}: {k} never closed')
    for k, l in pend:
        errs.append(f'line {l}: no {k}')
    for b, l in brs:
        errs.append(f'line {l}: {b} never closed')
    return errs


if '--plant' in sys.argv:
    good = 'local function f(a)\n  if a then return {a, [1] = "x"} elseif b then x = 1 else y = 2 end\n  for i = 1, 3 do print(i) end\n  repeat z = z + 1 until z > 3\n  local s = [[long\nstring]] -- c\nend\n'
    assert not check(good), check(good)
    plants = {'a missing end': good.replace('end\n', '', 1),
              'an extra end': good + 'end\n',
              'an unclosed string': good.replace('"x"', '"x'),
              'a missing then': good.replace('if a then', 'if a'),
              'a missing do': good.replace('3 do', '3'),
              'an unbalanced bracket': good.replace('{a,', '{a, (b'),
              'until without repeat': good.replace('repeat ', '')}
    red = sum(1 for n, s in plants.items() if check(s) or print('GREEN (missed): ' + n))
    print(f'{red} of {len(plants)} planted Lua defects caught')
    sys.exit(0 if red == len(plants) else 1)

bad = 0
for fn in sys.argv[1:]:
    e = check(open(fn, encoding='utf-8').read())
    for x in e:
        print(f'{fn}: {x}')
    bad += len(e)
    print(f'{fn}: {"ok" if not e else str(len(e)) + " problems"}')
sys.exit(1 if bad else 0)
