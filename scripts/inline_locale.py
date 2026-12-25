#!/usr/bin/env python3
"""inline_locale.py v2 — рекурсивно разворачивает copy/include в исходнике локали.
copy "X" внутри секции S -> вставляется ТЕЛО секции S из файла X (как делает localedef).
include "X"  -> вставляется весь файл (фрагмент секции).
Использование: inline_locale.py <src> <dir> <out>
"""
import re, sys

src, ldir, out = sys.argv[1], sys.argv[2], sys.argv[3]
seen = set()

SEC_RE = re.compile(r'^(LC_[A-Z]+)\s*$')
END_RE = re.compile(r'^END\s+(LC_[A-Z]+)\s*$')
CP_RE = re.compile(r'\s*copy\s+"([^"]+)"')
INC_RE = re.compile(r'\s*include\s+"([^"]+)"')

def file_lines(name):
    with open(f"{ldir}/{name.rsplit('/',1)[-1]}", encoding="utf-8", errors="replace") as f:
        return f.readlines()

def translit_body(name):
    """Содержимое translit_start..translit_end файла (вложенные include — рекурсивно)."""
    key = f"translit:{name.rsplit('/',1)[-1]}"
    if key in seen:
        return []
    seen.add(key)
    out, inside = [], False
    for ln in file_lines(name):
        if re.match(r'\s*translit_start\s*$', ln):
            inside = True
            continue
        if re.match(r'\s*translit_end\s*$', ln):
            inside = False
            continue
        if not inside:
            continue
        mi = INC_RE.match(ln)
        if mi:
            out.append(f"% inline include {mi.group(1)}\n")
            out.extend(translit_body(mi.group(1)))
            continue
        out.append(ln)
    return out

def include_body(name):
    """Файл-фрагмент: если есть translit_start — берём только тело транслитерации."""
    lines = file_lines(name)
    for ln in lines:
        if re.match(r'\s*translit_start\s*$', ln):
            return translit_body(name)
    # не транслит-файл: целиком, но без заголовков escape_char/comment_char
    skip = re.compile(r'\s*(escape_char|comment_char)\s')
    return [ln for ln in lines if not skip.match(ln)]

def section_body(name, sec):
    """Тело секции sec из файла name (без LC_/END-строк), с рекурсивным copy/include."""
    key = f"{sec}:{name.rsplit('/',1)[-1]}"
    if key in seen:
        return []
    seen.add(key)
    lines = file_lines(name)
    body, inside = [], False
    for ln in lines:
        if not inside:
            if SEC_RE.match(ln) and SEC_RE.match(ln).group(1) == sec:
                inside = True
            continue
        m = END_RE.match(ln)
        if m and m.group(1) == sec:
            break
        mc = CP_RE.match(ln)
        if mc:
            body.append(f"% inline copy {mc.group(1)} in {sec}\n")
            body.extend(section_body(mc.group(1), sec))
            continue
        mi = INC_RE.match(ln)
        if mi:
            body.append(f"% inline include {mi.group(1)}\n")
            body.extend(include_body(mi.group(1)))
            continue
        body.append(ln)
    return body

out_lines, cur = [], None
for ln in file_lines(src):
    ms = SEC_RE.match(ln)
    if ms:
        cur = ms.group(1)
        out_lines.append(ln)
        continue
    me = END_RE.match(ln)
    if me:
        cur = None
        out_lines.append(ln)
        continue
    mc = CP_RE.match(ln)
    if mc and cur:
        out_lines.append(f"% inline copy {mc.group(1)} in {cur}\n")
        out_lines.extend(section_body(mc.group(1), cur))
        continue
    mi = INC_RE.match(ln)
    if mi:
        out_lines.append(f"% inline include {mi.group(1)}\n")
        out_lines.extend(include_body(mi.group(1)))
        continue
    out_lines.append(ln)

open(out, "w", encoding="utf-8").write("".join(out_lines))
n = sum(1 for _ in open(out))
print(f"инлайн: {out} ({n} строк)")
