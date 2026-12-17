#!/usr/bin/env python3
"""Extract GDScript symbols with tree-sitter and rebuild the graphify map."""
import os
import sys
from pathlib import Path


def _bootstrap_runtime():
    """Re-exec under uv with graphify + tree-sitter-gdscript available."""
    try:
        import graphify  # noqa: F401
        import tree_sitter  # noqa: F401
        import tree_sitter_gdscript  # noqa: F401
        return
    except ImportError:
        pass
    script = Path(__file__).resolve()
    root = script.parent.parent
    pyfile = root / 'graphify-out' / '.graphify_python'
    cmd = ['uv', 'run']
    if pyfile.is_file():
        py = pyfile.read_text(encoding='utf-8').strip()
        if py and Path(py).is_file():
            cmd += ['--python', py]
        else:
            cmd += ['--with', 'graphifyy']
    else:
        cmd += ['--with', 'graphifyy']
    cmd += ['--with', 'tree-sitter', '--with', 'tree-sitter-gdscript', 'python', str(script), *sys.argv[1:]]
    os.execvp(cmd[0], cmd)


_bootstrap_runtime()

import copy
import fcntl
import json
import re
import shutil
import subprocess
from collections import Counter
from pathlib import Path

from tree_sitter import Language, Parser
import tree_sitter_gdscript as tsg
ROOT = Path(__file__).resolve().parent.parent
os.chdir(ROOT)
OUT_DIR = ROOT / 'graphify-out'
OUT = OUT_DIR / 'gd_ast.json'
RES_ROOT = ROOT / 'yggdrasil'


LANG = Language(tsg.language())
PARSER = Parser(LANG)

def norm(s: str) -> str:
    s = s.casefold()
    return re.sub(r'[^a-z0-9_]', '_', s)

def node_text(n) -> str:
    return n.text.decode('utf-8', errors='ignore')

def line(n) -> int:
    return n.start_point[0] + 1

def parse(source: bytes):
    return PARSER.parse(source).root_node

def child_field(n, field):
    try:
        return n.child_by_field_name(field)
    except Exception:
        return None

def named_children(n):
    return [c for c in n.children if c.is_named]

def res_to_rel(res_path: str):
    if not res_path.startswith('res://'):
        return None
    rel = 'yggdrasil/' + res_path[len('res://'):]
    return rel if (ROOT / rel).is_file() else None

def string_value(n):
    if n is None or n.type != 'string':
        return None
    t = node_text(n).strip()
    if len(t) >= 2 and t[0] == t[-1] and t[0] in ('"', "'"):
        return t[1:-1]
    return None

CLASS_NAME_TO_REL = {}

def resolve_expr_rel(n, info):
    if n is None:
        return None
    if n.type == 'call':
        nc = named_children(n)
        if nc and nc[0].type == 'identifier':
            fname = node_text(nc[0])
            if fname in ('preload', 'load'):
                args = child_field(n, 'arguments')
                if args is not None:
                    sargs = [c for c in args.children if c.is_named]
                    if sargs:
                        rp = string_value(sargs[0])
                        tr = res_to_rel(rp) if rp else None
                        if tr and tr.endswith('.gd'):
                            return tr
    if n.type == 'attribute':
        ch = named_children(n)
        if len(ch) >= 2 and ch[-1].type == 'attribute_call':
            ac = ch[-1]
            if named_children(ac) and node_text(named_children(ac)[0]) == 'new':
                return resolve_expr_rel(ch[0], info)
    if n.type == 'identifier':
        name = node_text(n)
        if name in info['preloads']:
            return info['preloads'][name]
    return None

def resolve_type_node(tnode, info):
    if tnode is None:
        return None
    t = node_text(tnode).strip()
    base = re.split(r'[\[\s]', t)[0]
    if not base:
        return None
    if base in info['preloads']:
        return info['preloads'][base]
    if base in CLASS_NAME_TO_REL:
        return CLASS_NAME_TO_REL[base]
    return None

# ---------- CLI extras: hook install/uninstall ----------
HOOK_MARKER_START = '# >>> gd-graphify >>>'
HOOK_MARKER_END = '# <<< gd-graphify <<<'
HOOK_NAMES = ('post-commit', 'post-checkout', 'post-merge', 'post-rewrite')


def _hook_snippet(name: str) -> str:
    if name == 'post-commit':
        changed_cmd = 'changed=$(git diff-tree --no-commit-id --name-only -r HEAD 2>/dev/null || true)'
    elif name == 'post-merge':
        changed_cmd = 'changed=$(git diff --name-only ORIG_HEAD HEAD 2>/dev/null || true)'
    elif name == 'post-checkout':
        changed_cmd = 'changed=$(git diff --name-only HEAD@{1} HEAD 2>/dev/null || true)'
    else:
        changed_cmd = 'changed=$(git diff-tree --no-commit-id --name-only -r HEAD 2>/dev/null || true)'
    return (
        f"{HOOK_MARKER_START}\n"
        f"{changed_cmd}\n"
        'repo=$(git rev-parse --show-toplevel 2>/dev/null || true)\n'
        'if [ -n "$repo" ] && [ -f "$repo/tools/gd_graphify.py" ] && [ -d "$repo/graphify-out" ] && command -v python3 >/dev/null 2>&1 && printf "%s\\n" "$changed" | grep -q "\\.gd$"; then\n'
        '  ( cd "$repo" && python3 tools/gd_graphify.py --quiet >/dev/null 2>&1 & )\n'
        'fi\n'
        f"{HOOK_MARKER_END}\n"
    )


def install_hooks() -> None:
    hooks_dir = ROOT / '.git' / 'hooks'
    hooks_dir.mkdir(parents=True, exist_ok=True)
    for name in HOOK_NAMES:
        snippet = _hook_snippet(name)
        path = hooks_dir / name
        if path.exists():
            text = path.read_text(encoding='utf-8', errors='replace')
            if HOOK_MARKER_START in text and HOOK_MARKER_END in text:
                start = text.index(HOOK_MARKER_START)
                end = text.index(HOOK_MARKER_END, start) + len(HOOK_MARKER_END)
                if end < len(text) and text[end] == '\n':
                    end += 1
                text = text[:start] + snippet + text[end:]
                path.write_text(text, encoding='utf-8')
                path.chmod(path.stat().st_mode | 0o111)
                print(f'hook {name}: updated')
                continue
            if not text.endswith('\n'):
                text += '\n'
            text += snippet
        else:
            text = '#!/usr/bin/env bash\n' + snippet
        path.write_text(text, encoding='utf-8')
        path.chmod(path.stat().st_mode | 0o111)
        print(f'hook {name}: installed')


def uninstall_hooks() -> None:
    hooks_dir = ROOT / '.git' / 'hooks'
    for name in HOOK_NAMES:
        path = hooks_dir / name
        if not path.exists():
            continue
        text = path.read_text(encoding='utf-8', errors='replace')
        if HOOK_MARKER_START not in text:
            continue
        start = text.index(HOOK_MARKER_START)
        end = text.index(HOOK_MARKER_END, start) + len(HOOK_MARKER_END)
        if end < len(text) and text[end] == '\n':
            end += 1
        new = text[:start] + text[end:]
        if new.strip() in ('', '#!/usr/bin/env bash'):
            path.unlink()
        else:
            path.write_text(new, encoding='utf-8')
        print(f'hook {name}: removed')


if '--install-hook' in sys.argv:
    install_hooks()
    sys.exit(0)
if '--uninstall-hook' in sys.argv:
    uninstall_hooks()
    sys.exit(0)

QUIET = '--quiet' in sys.argv
NO_HTML = '--no-html' in sys.argv
OUT_DIR.mkdir(parents=True, exist_ok=True)
_LOCK_FILE = open(OUT_DIR / '.gd_graphify.lock', 'w')
fcntl.flock(_LOCK_FILE, fcntl.LOCK_EX)

# ---------- first pass: parse scripts, collect symbols & metadata ----------
gd_files = sorted(
    p.relative_to(ROOT).as_posix()
    for p in ROOT.rglob('*.gd')
    if '.git' not in p.parts and 'graphify-out' not in p.parts and '.godot' not in p.parts
)

scripts = {}
for rel in gd_files:
    path = ROOT / rel
    src = path.read_bytes()
    root = parse(src)
    stem = norm(rel[:-3])  # drop .gd
    info = {
        'rel': rel, 'path': path, 'stem': stem, 'lines': src.count(b'\n') + 1,
        'class_name': None, 'extends_raw': None, 'extends_line': 1,
        'extends_kind': None,  # 'string' or 'ident'
        'functions': {},  # name -> {id, line, node}
        'inner': {},      # class_name -> {id,line,base_raw,base_kind,base_line,methods:{name:{id,line}}}
        'signals': {},    # name -> {id,line}
        'preloads': {},   # alias -> rel
        'preload_imports': [],  # (rel,line)
        'var_types': {},  # top-level var/const name -> rel (inferred)
    }
    # include all preload/load refs anywhere (imports)
    stack = [root]
    while stack:
        n = stack.pop()
        if n.type == 'call':
            ident = named_children(n)
            if ident and ident[0].type == 'identifier':
                fname = node_text(ident[0])
                if fname in ('preload', 'load'):
                    args = child_field(n, 'arguments')
                    if args is not None:
                        sargs = [c for c in args.children if c.is_named]
                        if sargs:
                            rp = string_value(sargs[0])
                            tr = res_to_rel(rp) if rp else None
                            if tr and tr.endswith('.gd'):
                                info['preload_imports'].append((tr, line(n)))
        stack.extend(n.children)
    # top-level statements
    for stmt in root.children:
        if not stmt.is_named:
            continue
        if stmt.type == 'class_name_statement':
            nm = child_field(stmt, 'name')
            if nm is not None:
                info['class_name'] = node_text(nm)
        elif stmt.type == 'extends_statement':
            info['extends_line'] = line(stmt)
            tc = named_children(stmt)
            if tc:
                c0 = tc[0]
                if c0.type == 'string':
                    info['extends_kind'] = 'string'
                    info['extends_raw'] = string_value(c0)
                else:
                    info['extends_kind'] = 'ident'
                    info['extends_raw'] = node_text(c0)
        elif stmt.type == 'const_statement':
            nm = child_field(stmt, 'name')
            val = child_field(stmt, 'value')
            if nm is not None and val is not None:
                alias = node_text(nm)
                # const Alias = preload("...gd")
                resolved = resolve_expr_rel(val, info)
                if resolved:
                    info['preloads'][alias] = resolved
                    info['var_types'][alias] = resolved
                elif val.type == 'identifier':
                    info['var_types'][alias] = ('ident', node_text(val))
        elif stmt.type == 'variable_statement':
            nm = child_field(stmt, 'name')
            if nm is not None:
                alias = node_text(nm)
                typ = resolve_type_node(child_field(stmt, 'type'), info)
                val = child_field(stmt, 'value')
                resolved = typ or (resolve_expr_rel(val, info) if val is not None else None)
                if resolved:
                    info['var_types'][alias] = resolved if isinstance(resolved, str) else None
        elif stmt.type == 'signal_statement':
            nm = child_field(stmt, 'name')
            if nm is not None:
                name = node_text(nm)
                info['signals'][name] = {'id': f"{stem}_sig_{norm(name)}", 'line': line(stmt)}
        elif stmt.type == 'function_definition':
            nm = child_field(stmt, 'name')
            if nm is not None:
                name = node_text(nm)
                info['functions'][name] = {'id': f"{stem}_{norm(name)}", 'line': line(stmt), 'node': stmt}
        elif stmt.type == 'class_definition':
            nm = child_field(stmt, 'name')
            cname = node_text(nm) if nm is not None else 'Inner'
            cid = f"{stem}_{norm(cname)}"
            cinfo = {'id': cid, 'line': line(stmt), 'base_raw': None, 'base_kind': None,
                     'base_line': line(stmt), 'methods': {}}
            for ch in stmt.children:
                if ch.is_named and ch.type == 'extends_statement':
                    cinfo['base_line'] = line(ch)
                    tc = named_children(ch)
                    if tc:
                        c0 = tc[0]
                        if c0.type == 'string':
                            cinfo['base_kind'] = 'string'
                            cinfo['base_raw'] = string_value(c0)
                        else:
                            cinfo['base_kind'] = 'ident'
                            cinfo['base_raw'] = node_text(c0)
                elif ch.is_named and ch.type == 'class_body':
                    for m in ch.children:
                        if m.is_named and m.type == 'function_definition':
                            mnm = child_field(m, 'name')
                            if mnm is not None:
                                mname = node_text(mnm)
                                cinfo['methods'][mname] = {
                                    'id': f"{stem}_{norm(cname)}_{norm(mname)}",
                                    'line': line(m), 'node': m,
                                }
            info['inner'][cname] = cinfo
    scripts[rel] = info

# ---------- build global registries ----------
for rel, info in scripts.items():
    if info['class_name']:
        CLASS_NAME_TO_REL[info['class_name']] = rel

# autoloads from project.godot
AUTOLOADS = {}
pg = ROOT / 'yggdrasil' / 'project.godot'
if pg.is_file():
    in_autoload = False
    for ln in pg.read_text(encoding='utf-8', errors='ignore').splitlines():
        if ln.strip() == '[autoload]':
            in_autoload = True
            continue
        if ln.startswith('[') and ln.strip().endswith(']'):
            in_autoload = False
        if in_autoload and '=' in ln:
            k, v = ln.split('=', 1)
            v = v.strip().strip('"')
            if v.startswith('*'):
                v = v[1:]
            tr = res_to_rel(v)
            if tr and tr in scripts:
                AUTOLOADS[k.strip()] = tr

# resolve extends for files
for rel, info in scripts.items():
    raw, kind = info['extends_raw'], info['extends_kind']
    base = None
    if kind == 'string':
        base = res_to_rel(raw) if raw else None
    elif kind == 'ident' and raw:
        base = info['preloads'].get(raw) or CLASS_NAME_TO_REL.get(raw)
    info['base_rel'] = base if base in scripts else None
    info['base_external'] = raw if (raw and not info['base_rel']) else None

# resolve extends for inner classes
for rel, info in scripts.items():
    for cname, cinfo in info['inner'].items():
        raw, kind = cinfo['base_raw'], cinfo['base_kind']
        base = None
        if kind == 'string':
            base = res_to_rel(raw) if raw else None
        elif kind == 'ident' and raw:
            base = info['preloads'].get(raw) or CLASS_NAME_TO_REL.get(raw)
        cinfo['base_rel'] = base if base in scripts else None
        cinfo['base_external'] = raw if (raw and not cinfo['base_rel']) else None

# second pass: resolve top-level var types now that class_name/preload maps exist
for rel, info in scripts.items():
    for stmt in parse(info['path'].read_bytes()).children:
        if not stmt.is_named:
            continue
        if stmt.type == 'const_statement':
            nm = child_field(stmt, 'name')
            val = child_field(stmt, 'value')
            if nm is not None:
                alias = node_text(nm)
                if alias not in info['var_types'] and val is not None:
                    resolved = resolve_expr_rel(val, info)
                    if resolved:
                        info['preloads'].setdefault(alias, resolved)
                        info['var_types'][alias] = resolved
                    elif val.type == 'identifier':
                        tr = resolve_type_name(val.text.decode(), info) if False else CLASS_NAME_TO_REL.get(node_text(val))
                        if tr:
                            info['var_types'][alias] = tr
        elif stmt.type == 'variable_statement':
            nm = child_field(stmt, 'name')
            if nm is not None:
                alias = node_text(nm)
                if not isinstance(info['var_types'].get(alias), str):
                    typ = resolve_type_node(child_field(stmt, 'type'), info)
                    val = child_field(stmt, 'value')
                    resolved = typ or (resolve_expr_rel(val, info) if val is not None else None)
                    if resolved:
                        info['var_types'][alias] = resolved

# ---------- resolution helpers ----------
def resolve_chain_method(rel, cname, method, seen=None):
    """Resolve method/func in script (top-level or inner class) following base chain."""
    if seen is None:
        seen = set()
    key = (rel, cname)
    if key in seen or rel not in scripts:
        return None
    seen.add(key)
    info = scripts[rel]
    if cname is None:
        f = info['functions'].get(method)
        if f:
            return f['id']
        base = info.get('base_rel')
        if base:
            return resolve_chain_method(base, None, method, seen)
    else:
        c = info['inner'].get(cname)
        if c:
            f = c['methods'].get(method)
            if f:
                return f['id']
            base = c.get('base_rel')
            if base:
                # inner class inherits top-level methods of base script
                return resolve_chain_method(base, None, method, seen)
    return None

def resolve_type_name(name, info, local_types=None):
    if local_types and name in local_types:
        return local_types[name]
    if name in info['preloads']:
        return info['preloads'][name]
    if name in CLASS_NAME_TO_REL:
        return CLASS_NAME_TO_REL[name]
    if name in AUTOLOADS:
        return AUTOLOADS[name]
    vt = info['var_types'].get(name)
    if isinstance(vt, str):
        return vt
    if isinstance(vt, tuple) and vt[0] == 'ident':
        return resolve_type_name(vt[1], info, local_types)
    return None

def resolve_receiver(n, info, local_types=None):
    """Return script rel for a receiver expression, or None."""
    if n is None:
        return None
    if n.type == 'identifier':
        name = node_text(n)
        if name in ('self',):
            return info['rel']
        return resolve_type_name(name, info, local_types)
    if n.type == 'call':
        nc = named_children(n)
        if nc and nc[0].type == 'identifier':
            fname = node_text(nc[0])
            args = child_field(n, 'arguments')
            if fname in ('preload', 'load') and args is not None:
                sargs = [c for c in args.children if c.is_named]
                if sargs:
                    rp = string_value(sargs[0])
                    tr = res_to_rel(rp) if rp else None
                    if tr and tr in scripts:
                        return tr
            if fname == 'get_node' and args is not None:
                sargs = [c for c in args.children if c.is_named]
                if sargs:
                    rp = string_value(sargs[0])
                    if rp and rp.startswith('/root/'):
                        al = rp[len('/root/'):].split('/')[0]
                        if al in AUTOLOADS:
                            return AUTOLOADS[al]
    if n.type == 'attribute':
        ch = named_children(n)
        if len(ch) >= 2 and ch[-1].type == 'attribute_call':
            ac = ch[-1]
            acn = named_children(ac)
            if acn and node_text(acn[0]) == 'new':
                return resolve_receiver(ch[0], info, local_types)
            # e.g. get_node(...).start_score(): attribute receiver is call
        # attribute used as receiver (rare)
        return resolve_receiver(ch[0], info, local_types) if ch else None
    if n.type == 'parenthesized_expression':
        ch = named_children(n)
        return resolve_receiver(ch[0], info, local_types) if ch else None
    return None

def collect_local_types(func_node, info):
    types = {}
    # parameters
    params = child_field(func_node, 'parameters')
    if params is not None:
        for p in named_children(params):
            if p.type == 'typed_parameter':
                ch = named_children(p)
                if len(ch) >= 2:
                    pname = node_text(ch[0])
                    tnode = child_field(p, 'type') or ch[-1]
                    tr = resolve_type_node(tnode, info)
                    if tr:
                        types[pname] = tr
            elif p.type == 'identifier':
                pass
    # local variable declarations (recursive)
    stack = [func_node]
    while stack:
        n = stack.pop()
        if n.type == 'variable_statement' and n is not func_node:
            nm = child_field(n, 'name')
            if nm is not None:
                name = node_text(nm)
                typ = child_field(n, 'type')
                tr = resolve_type_node(typ, info) if typ is not None else None
                if not tr:
                    val = child_field(n, 'value')
                    if val is not None:
                        tr = resolve_expr_rel(val, info)
                if tr:
                    types[name] = tr
        # don't descend into nested function defs / class defs
        if n.type in ('function_definition', 'class_definition') and n is not func_node:
            continue
        stack.extend(n.children)
    return types

# ---------- build nodes & edges ----------
nodes = []
edges = []
edge_keys = set()

def add_node(node):
    nodes.append(node)

def add_edge(source, target, relation, rel, lineno, confidence='EXTRACTED', score=1.0):
    key = (source, target, relation)
    if key in edge_keys:
        return
    edge_keys.add(key)
    edges.append({
        'source': source,
        'target': target,
        'relation': relation,
        'confidence': confidence,
        'confidence_score': score,
        'source_file': rel,
        'source_location': f'L{lineno}',
        'weight': 1.0,
        '_origin': 'ast',
    })

external_nodes = {}

def get_external(name):
    nid = 'godot_' + norm(name)
    if nid not in external_nodes:
        external_nodes[nid] = True
        add_node({
            'id': nid, 'label': name, 'file_type': 'concept',
            'external': True, 'type': 'external', 'source_file': '',
            'norm_label': name.lower(), '_origin': 'ast',
        })
    return nid

# create file / symbol nodes
for rel, info in scripts.items():
    stem = info['stem']
    add_node({
        'id': stem, 'label': Path(rel).name, 'file_type': 'code',
        'source_file': rel, 'source_location': 'L1', '_origin': 'ast',
        'norm_label': Path(rel).name.lower(),
        'metadata': {
            'kind': 'gdscript',
            **({'class_name': info['class_name']} if info['class_name'] else {}),
            **({'extends': info['extends_raw']} if info['extends_raw'] else {}),
        },
    })
    for fname, f in info['functions'].items():
        add_node({
            'id': f['id'], 'label': f'{fname}()', 'file_type': 'code',
            'source_file': rel, 'source_location': f"L{f['line']}", '_origin': 'ast',
            'norm_label': f'{fname}()'.lower(), '_callable': True,
        })
        add_edge(stem, f['id'], 'contains', rel, f['line'])
    for sname, s in info['signals'].items():
        add_node({
            'id': s['id'], 'label': f'signal {sname}', 'file_type': 'code',
            'source_file': rel, 'source_location': f"L{s['line']}", '_origin': 'ast',
            'norm_label': f'signal {sname}'.lower(),
        })
        add_edge(stem, s['id'], 'contains', rel, s['line'])
    for cname, c in info['inner'].items():
        add_node({
            'id': c['id'], 'label': cname, 'file_type': 'code',
            'source_file': rel, 'source_location': f"L{c['line']}", '_origin': 'ast',
            'norm_label': cname.lower(), '_callable': True, '_callable_class': True,
            'metadata': {'type_path': cname},
        })
        add_edge(stem, c['id'], 'contains', rel, c['line'])
        for mname, m in c['methods'].items():
            add_node({
                'id': m['id'], 'label': f'.{mname}()', 'file_type': 'code',
                'source_file': rel, 'source_location': f"L{m['line']}", '_origin': 'ast',
                'norm_label': f'.{mname}()'.lower(), '_callable': True,
            })
            add_edge(c['id'], m['id'], 'method', rel, m['line'])

# imports + inherits edges
for rel, info in scripts.items():
    stem = info['stem']
    for tr, ln in info['preload_imports']:
        if tr in scripts:
            add_edge(stem, scripts[tr]['stem'], 'imports', rel, ln)
    # file extends
    base = info.get('base_rel')
    raw = info.get('extends_raw')
    if base:
        add_edge(stem, scripts[base]['stem'], 'inherits', rel, info['extends_line'])
    elif raw:
        add_edge(stem, get_external(raw), 'inherits', rel, info['extends_line'])
    # inner class extends
    for cname, c in info['inner'].items():
        b = c.get('base_rel')
        r = c.get('base_raw')
        if b:
            add_edge(c['id'], scripts[b]['stem'], 'inherits', rel, c['base_line'])
        elif r:
            add_edge(c['id'], get_external(r), 'inherits', rel, c['base_line'])

# helper to resolve attribute call
def process_function(rel, info, func_node, func_id, cname=None, local_types=None):
    if local_types is None:
        local_types = collect_local_types(func_node, info)
    body = child_field(func_node, 'body')
    if body is None:
        return

    def walk(n):
        if n.type == 'attribute':
            ch = named_children(n)
            if len(ch) >= 2 and ch[-1].type == 'attribute_call':
                ac = ch[-1]
                acn = named_children(ac)
                if acn and acn[0].type == 'identifier':
                    callee = node_text(acn[0])
                    ln = line(ac)
                    # connect(_handler) / Callable(self, "_handler")
                    if callee == 'connect':
                        args = child_field(ac, 'arguments')
                        if args is not None:
                            sargs = [c for c in args.children if c.is_named]
                            if sargs:
                                a0 = sargs[0]
                                if a0.type == 'identifier':
                                    tgt = resolve_chain_method(rel, cname, node_text(a0))
                                    if tgt:
                                        add_edge(func_id, tgt, 'references', rel, ln)
                                elif a0.type == 'call':
                                    # Callable(self, "_handler")
                                    a0ch = named_children(a0)
                                    if a0ch and node_text(a0ch[0]) == 'Callable':
                                        aargs = child_field(a0, 'arguments')
                                        if aargs is not None:
                                            sa = [c for c in aargs.children if c.is_named]
                                            if len(sa) >= 2:
                                                sv = string_value(sa[1])
                                                if sv:
                                                    tgt = resolve_chain_method(rel, cname, sv)
                                                    if tgt:
                                                        add_edge(func_id, tgt, 'references', rel, ln)
                    elif callee == 'new':
                        # constructor reference; ignore as call
                        pass
                    elif callee == 'emit':
                        # signal.emit() from signal identifier
                        pass
                    else:
                        receiver = ch[0]
                        rrel = resolve_receiver(receiver, info, local_types)
                        if receiver.type == 'identifier' and node_text(receiver) == 'super':
                            rrel = info.get('base_rel') or info['rel']
                        if rrel:
                            tgt = resolve_chain_method(rrel, None, callee)
                            if tgt:
                                add_edge(func_id, tgt, 'calls', rel, ln)
                    # walk receiver subexpressions only (avoid reprocessing callee node)
                    walk(ch[0])
                    # Also walk arguments for nested calls
                    args = child_field(ac, 'arguments')
                    if args is not None:
                        for c in args.children:
                            walk(c)
                    return
            # non-call attribute: walk children
            for c in n.children:
                if c.is_named:
                    walk(c)
            return
        if n.type == 'call':
            nc = named_children(n)
            if nc and nc[0].type == 'identifier':
                callee = node_text(nc[0])
                ln = line(n)
                if callee in ('preload', 'load'):
                    pass
                elif callee == 'emit_signal':
                    args = child_field(n, 'arguments')
                    if args is not None:
                        sargs = [c for c in args.children if c.is_named]
                        if sargs:
                            sv = string_value(sargs[0])
                            if sv:
                                sig_id = None
                                # search own signals then base chain
                                cur = rel
                                seen = set()
                                cname_cur = cname
                                while cur in scripts and (cur, cname_cur) not in seen:
                                    seen.add((cur, cname_cur))
                                    s = scripts[cur]['signals'].get(sv)
                                    if s:
                                        sig_id = s['id']; break
                                    cur = scripts[cur].get('base_rel') if cname_cur is None else None
                                if sig_id:
                                    add_edge(func_id, sig_id, 'references', rel, ln)
                elif callee == 'Callable':
                    args = child_field(n, 'arguments')
                    if args is not None:
                        sargs = [c for c in args.children if c.is_named]
                        if len(sargs) >= 2:
                            sv = string_value(sargs[1])
                            if sv:
                                tgt = resolve_chain_method(rel, cname, sv)
                                if tgt:
                                    add_edge(func_id, tgt, 'references', rel, ln)
                else:
                    # direct call: resolve in current class/script chain
                    tgt = resolve_chain_method(rel, cname, callee)
                    if tgt:
                        add_edge(func_id, tgt, 'calls', rel, ln)
                # walk arguments for nested calls
                args = child_field(n, 'arguments')
                if args is not None:
                    for c in args.children:
                        walk(c)
                # do not rewalk identifier callee
                return
            # call on expression (e.g. get_node(...) handled in attribute)
            for c in n.children:
                if c.is_named:
                    walk(c)
            return
        if n.type in ('function_definition', 'class_definition') and n is not func_node:
            return
        for c in n.children:
            if c.is_named:
                walk(c)

    walk(body)

# process all top-level funcs and inner methods
for rel, info in scripts.items():
    for fname, f in info['functions'].items():
        process_function(rel, info, f['node'], f['id'], cname=None)
    for cname, c in info['inner'].items():
        for mname, m in c['methods'].items():
            process_function(rel, info, m['node'], m['id'], cname=cname)

# ---------- write output ----------
out = {
    'nodes': nodes,
    'edges': edges,
    'hyperedges': [],
    'input_tokens': 0,
    'output_tokens': 0,
}
OUT.write_text(json.dumps(out, ensure_ascii=False, indent=2), encoding='utf-8')

if not QUIET:
    from collections import Counter
    print(f'GDScript files: {len(scripts)}')
    print(f'Nodes: {len(nodes)} (external: {len(external_nodes)})')
    print(f'Edges: {len(edges)}')
    print('Relations:', dict(Counter(e["relation"] for e in edges)))


# ---------- merge GDScript extraction into graphify graph and rebuild ----------
def rebuild_graph() -> None:
    from graphify.build import build_from_json
    from graphify.cluster import cluster, score_all
    from graphify.analyze import god_nodes, surprising_connections, suggest_questions
    from graphify.report import generate
    from graphify.export import to_json
    from graphify.detect import detect
    from graphify.paths import out_path
    from graphify.watch import _read_build_excludes, _read_build_gitignore

    graph_file = OUT_DIR / 'graph.json'
    if not graph_file.is_file():
        raise SystemExit('ERROR: graphify-out/graph.json not found; run a graphify build first.')
    old = json.loads(graph_file.read_text(encoding='utf-8'))
    gd = json.loads(OUT.read_text(encoding='utf-8'))
    old_names = {n['id']: n.get('community_name') for n in old['nodes'] if n.get('community_name')}

    # strip previously generated GDScript tier so re-runs stay clean
    old_gd_ids = set()
    for n in old['nodes']:
        sf = n.get('source_file') or ''
        if (sf.endswith('.gd') and n.get('_origin') == 'ast') or str(n.get('id', '')).startswith('godot_'):
            old_gd_ids.add(n['id'])
    base_nodes = [copy.deepcopy(n) for n in old['nodes'] if n['id'] not in old_gd_ids]
    for n in base_nodes:
        n.pop('community', None)
        n.pop('community_name', None)
    base_edges = [copy.deepcopy(e) for e in old['links']
                  if e.get('source') not in old_gd_ids and e.get('target') not in old_gd_ids]
    hyperedges = old.get('hyperedges', [])

    script_nodes = [n for n in gd['nodes'] if n.get('source_file', '').endswith('.gd') and n.get('label') == Path(n['source_file']).name]
    by_basename = {}
    for n in script_nodes:
        by_basename.setdefault(Path(n['source_file']).name, []).append(n)
    existing_pairs = {(e.get('source'), e.get('target'), e.get('relation')) for e in base_edges + gd['edges']}
    ref_added = 0
    for n in base_nodes:
        sf = n.get('source_file') or ''
        if sf.endswith('.gd'):
            continue
        label = n.get('label') or ''
        for token in sorted(set(re.findall(r'[\w./-]+\.gd', label))):
            candidates = ([x for x in script_nodes if x['source_file'].endswith(token)]
                          if '/' in token else by_basename.get(token, []))
            if len(candidates) == 1:
                tgt = candidates[0]['id']
                key = (n['id'], tgt, 'references')
                if key not in existing_pairs:
                    base_edges.append({
                        'source': n['id'], 'target': tgt, 'relation': 'references',
                        'confidence': 'EXTRACTED', 'confidence_score': 1.0,
                        'source_file': sf, 'source_location': None, 'weight': 1.0,
                        '_origin': 'semantic',
                    })
                    existing_pairs.add(key)
                    ref_added += 1

    extraction = {
        'nodes': base_nodes + gd['nodes'],
        'edges': base_edges + gd['edges'],
        'hyperedges': hyperedges,
        'input_tokens': 0, 'output_tokens': 0,
    }
    (OUT_DIR / '.graphify_extract_gd.json').write_text(json.dumps(extraction, ensure_ascii=False), encoding='utf-8')

    G = build_from_json(extraction, root=str(ROOT), directed=False)
    if G.number_of_nodes() == 0:
        raise SystemExit('ERROR: Graph is empty')
    communities = cluster(G)
    cohesion = score_all(G, communities)
    gods = god_nodes(G)
    surprises = surprising_connections(G, communities)

    labels = {}
    used = set()
    node_lookup = {n['id']: n for n in extraction['nodes']}

    def derive_label(cid, ids):
        srcs = Counter(Path(node_lookup.get(i, {}).get('source_file', '')).stem
                       for i in ids if node_lookup.get(i, {}).get('source_file'))
        stem = srcs.most_common(1)[0][0] if srcs else f'community {cid}'
        name = stem.replace('_', ' ').title()
        return name + (' Tests' if stem.endswith('_test') else ' Module')

    for cid, ids in communities.items():
        oldc = Counter(old_names[i] for i in ids if i in old_names and old_names[i])
        name = oldc.most_common(1)[0][0] if oldc else derive_label(cid, ids)
        if name in used:
            name = derive_label(cid, ids)
        if name in used:
            name = f'{name} {cid}'
        labels[cid] = name
        used.add(name)

    questions = suggest_questions(G, communities, labels)

    gd_files = sorted(p.relative_to(ROOT).as_posix() for p in ROOT.rglob('*.gd')
                      if '.git' not in p.parts and 'graphify-out' not in p.parts and '.godot' not in p.parts)
    gd_words = sum(len((ROOT / f).read_text(encoding='utf-8', errors='ignore').split()) for f in gd_files)
    try:
        detection = detect(ROOT, extra_excludes=_read_build_excludes(out_path()), gitignore=_read_build_gitignore(out_path()))
        detection['total_files'] = detection.get('total_files', 0) + len(gd_files)
        detection['total_words'] = detection.get('total_words', 0) + gd_words
        detection['unclassified'] = []
        detection['unclassified_warning'] = None
        detection['warning'] = None
    except Exception:
        detection = {'total_files': len(gd_files), 'total_words': gd_words, 'warning': None,
                     'unclassified': [], 'unclassified_warning': None}

    tokens = {'input': 0, 'output': 0}
    report = generate(G, communities, cohesion, labels, gods, surprises, detection, tokens, str(ROOT), suggested_questions=questions)
    (OUT_DIR / 'GRAPH_REPORT.md').write_text(report, encoding='utf-8')
    (OUT_DIR / '.graphify_labels.json').write_text(json.dumps({str(k): v for k, v in labels.items()}, ensure_ascii=False), encoding='utf-8')
    analysis = {
        'communities': {str(k): v for k, v in communities.items()},
        'cohesion': {str(k): v for k, v in cohesion.items()},
        'gods': gods, 'surprises': surprises, 'questions': questions,
    }
    (OUT_DIR / '.graphify_analysis.json').write_text(json.dumps(analysis, ensure_ascii=False), encoding='utf-8')
    if not to_json(G, communities, str(graph_file), community_labels=labels, force=True, built_at_commit=''):
        raise SystemExit('ERROR: failed to write graph.json')

    if not NO_HTML:
        exe = shutil.which('graphify')
        if exe:
            r = subprocess.run([exe, 'export', 'html'], cwd=str(ROOT), capture_output=True, text=True)
            if r.returncode != 0 and not QUIET:
                print('WARN: graphify export html failed:', (r.stderr or r.stdout).strip()[-300:])
        elif not QUIET:
            print('WARN: graphify CLI not in PATH; skipped graph.html')

    if not QUIET:
        print(f'Rebuilt graph: {G.number_of_nodes()} nodes, {G.number_of_edges()} edges, {len(communities)} communities')
        print(f'GDScript files: {len(scripts)} | doc->code links: {ref_added}')


rebuild_graph()
