"""What is wrong with a bodge, or worth knowing, from what it says alone: a name used with no
wire of that name, an `only` that can never hold, keys that run by themselves into whatever
window is in front, a key someone else has... (the codes: pipeline/plan-doctor.md 2.1). Saving
prints these, `vibe bodge --check` asks again, the Bodges window marks the steps. Only the
bodge's own words, the desktop's keys, kinds.json and what the bus says is open go into a
finding: never what a run gave.
"""
import os, re, shlex, types
import pipe, plumb

def context(surface=None):
    """What the checks look at, gathered once. `surface`: ref -> {kind, actions} of what is open, or None."""
    import keys
    saved = pipe.saved()
    try: pk = {k.get("kind") for k in plumb.rules()["kinds"] if isinstance(k, dict)}
    except Exception: pk = set()
    return types.SimpleNamespace(agent=bool(os.environ.get("VIBEOS_AGENT")), saved=saved, live=set(pipe.live(saved)), desk=keys.desk_table(d=saved),
                                 kinds=pipe.kinds_table(), pkinds=pk, surface=surface or (lambda ref: None))

NAME = re.compile(r"\{([a-z][a-z0-9_]*)\}")

def rest_of(s): return (s[3:] if s.startswith("sh:") else s.partition(" ")[2]).strip()

def refs(s, names):
    """The names a step uses."""
    head, rest = pipe.head_of(s), rest_of(s)
    if head in ("text", "notify", "read", "save", "append"): return set(NAME.findall(rest)) - {"input", "date", "time"}
    if head == "sh:":
        used = set(re.findall(r"\$\{?([a-z][a-z0-9_]*)", rest))
        return {x for x in used if not re.search(rf"\b{x}=|\bfor {x}\b|\bread\b[^;|&]*\b{x}\b", rest)}
    if head == "do":
        try: w = shlex.split(rest)[2:]
        except ValueError: return set()
        return {x for a in w for x in NAME.findall(a.partition("=")[2])} - {"input"} | {a for a in w if "=" not in a and a in names}
    if head == "eval": return {x or y for x, y in re.findall(r"inputs\.([A-Za-z_]\w*)|inputs\[[\"'](\w+)", rest)}
    if head == "llm": return set(names)
    return set()

def check(name, b, ctx=None):
    """[FINDING] for one saved bodge; never raises."""
    try: return _check(name, b, ctx or context())
    except Exception as e: return [{"step": "", "title": "", "level": "problem", "code": "broken", "say": f"it couldn't be checked: {e}"[:300]}]

def _check(name, b, ctx):
    import keys, triggers
    try:
        g = pipe.graph(b); seq, into = pipe.order(g)
        for n in g["nodes"].values(): pipe.check(n["stage"])
    except Exception as e: return [{"step": "", "title": "", "level": "problem", "code": "broken", "say": f"it doesn't hold together: {e}"[:300]}]
    out, st = [], {i: g["nodes"][i]["stage"] for i in seq}
    title = {}
    for i in seq:
        try: title[i] = pipe.describe(st[i])["title"]
        except Exception: title[i] = pipe.head_of(st[i])
    qt = lambda i: f"“{title.get(i, '')}”"          # a step's name, as a name in a sentence
    def f(i, level, code, say, **kw): out.append(dict({"step": i, "title": title.get(i, "Starts" if i == "@" else ""), "level": level, "code": code, "say": say}, **kw))
    def up(i, seen=None):          # everything wired into i, however far back
        seen = set() if seen is None else seen
        for a in into[i]:
            if a not in seen: seen.add(a); up(a, seen)
        return seen
    kb = types.SimpleNamespace(kind=lambda ref: (ctx.surface(ref) or {}).get("kind", ""))
    when = None
    if b.get("when"):
        try: when = triggers.parse(b["when"])
        except pipe.Stop: pass
    # Run by itself with no window of its choosing: a time, a file, a copy, an event. A verb or an
    # app opening is about the window in front: that is the point.
    blind_front = bool(when) and when[0] in ("every", "at", "file", "copy", "event") and not str(when[1]).startswith("verb:")
    ends = [i for i in seq if not any(w[0] == i for w in g["wires"])]
    for n, i in enumerate(seq):
        s, head, rest = st[i], pipe.head_of(st[i]), rest_of(st[i])
        names = {w[2] for w in g["wires"] if w[1] == i and len(w) > 2}
        used = refs(s, names)
        for x in sorted(used - names):
            if head == "sh:": f(i, "note", "sh-name", f"`${x}` isn't the name of a wire into {qt(i)} (nor set in the command): it will be empty")
            else: f(i, "problem", "no-wire-named", f"`{{{x}}}` isn't the name of a wire into {qt(i)}: nothing is wired in under that name, so the words {{{x}}} would appear as they are"
                    if head not in ("eval",) else f"`inputs.{x}` isn't the name of a wire into {qt(i)}: it will be undefined")
        plain = any(len(w) == 2 for w in g["wires"] if w[1] == i)
        for x in sorted(names - used):
            if head == "llm": continue
            if head in ("text", "notify", "read", "save", "append", "sh:", "do", "eval"):
                how = {"sh:": f"write ${x} in the command", "do": f"give it as a bare `{x}` or k={{{x}}}", "eval": f"use inputs.{x}"}.get(head, f"write {{{x}}} where it goes")
                empty = " (nothing comes in without a name, so {input} is empty here)" if not plain and "{input}" in rest else ""
                f(i, "problem", "name-unused", f"`{x}` comes in by name, but {qt(i)} doesn't use it: {how}{empty}")
            else: f(i, "problem", "name-unused", f"`{x}` comes in by name, but {qt(i)} can't use named inputs: wire it in without a name")
        if head in ("text", "notify") and re.search(r"\{(date|time)\}", rest):
            f(i, "note", "date-in-text", f"{{date}} and {{time}} are filled in only in a path: {qt(i)} writes them as they are")
        eff = pipe.effect(s, kb)
        if i in ends and eff in ("pure", "reads"):
            if i != ends[-1]: f(i, "note", "goes-nowhere", f"what {qt(i)} gives goes nowhere: only the last end's output is given back")
            elif b.get("key") or b.get("when") or b.get("on"):
                f(i, "note", "goes-nowhere", f"what {qt(i)} gives goes nowhere when it runs from its key, by itself or as a verb: add Copy, Paste, Notify or Save after it (`vibe run` prints it)")
        if head == "only":
            neg = rest.startswith("not ")
            what, _, arg = (rest[4:] if neg else rest).partition(" ")
            arg = arg.strip()
            def bad(say): f(i, "problem", "only-never", say)
            if what in ("matches",) or (what == "on" and arg.startswith("app:")):
                try: re.compile(arg[4:] if what == "on" else arg)
                except re.error as e: bad(f"`{arg}` isn't a pattern ({e}): it never holds")
            if what == "kind" and arg not in ctx.pkinds: bad(f"`{arg}` isn't a kind of thing (plumb/rules.json: {', '.join(sorted(k for k in ctx.pkinds if k))}): it never holds")
            if what == "on" and not arg.startswith("app:") and "." not in arg and arg not in ctx.kinds and arg != "page":
                f(i, "note", "only-kind", f"nothing known is a `{arg}` (shell/bus/kinds.json has {', '.join(sorted(ctx.kinds))}, and page): unless a mod makes one, it never holds")
            src = into[i]
            if what in ("matches", "kind", "empty") and len(src) == 1 and pipe.head_of(st[src[0]]) == "text" and "{" not in st[src[0]] and not names:
                try: held = pipe.holds((rest[4:] if neg else rest), pipe.stage(st[src[0]], "", None), None) != neg
                except Exception: held = True
                if not held: bad(f"it gets the fixed words of {qt(src[0])}, which never pass it")
        if head in ("do", "eval"):
            try: w = shlex.split(rest)
            except ValueError as e: w, err = [], str(e)
            else: err = ""
            if len(w) < 2: f(i, "problem", "do-args", f"{qt(i)} can't be read as written: {head} ID " + ("ACTION [k=v ...]" if head == "do" else "CODE") + (f" ({err})" if err else ""))
            elif head == "do":
                sf = ctx.surface(w[0])
                if isinstance(sf, dict) and isinstance(sf.get("actions"), list):
                    if w[1] not in sf["actions"]: f(i, "problem", "no-action", f"{w[0]} has no action {w[1]}: it has {', '.join(sf['actions']) or 'none'}")
                else:
                    k = pipe.kind_of(w[0]) or None
                    acts = (ctx.kinds.get(k) or {}).get("actions") or {}
                    if k and acts and w[1] not in acts: f(i, "note", "no-action", f"a {k} has no action {w[1]} (shell/bus/kinds.json: {', '.join(acts)}); it isn't open now to ask")
        if ctx.agent:
            if head in ("sh:", "keys", "click", "drag", "paste"): f(i, "note", "agent-cant", f"vibe can't run {qt(i)} itself: try it with `vibe run --dry {name}`; it runs for real once the owner keeps it")
            if head in ("read", "save", "append") and rest:
                try: pipe.owners_only(pipe.path(NAME.sub(r"\1", rest)))
                except pipe.Stop: f(i, "problem", "owners-file", f"{rest} is the owner's or the desktop's own: a bodge vibe runs can't touch it")
        if blind_front and head in ("keys", "click", "drag", "paste"):
            if not any(pipe.head_of(st[a]) == "focus" or re.match(r"only on ", st[a]) for a in up(i)):
                f(i, "problem", "needs-focus", f"it runs by itself, and {qt(i)} goes to whatever window is in front then: put a Go to step (or an Only if step that checks which app is in front) before it")
        if head in ("save", "append") and rest:
            p = pipe.path(NAME.sub(r"\1", rest))
            home = os.path.realpath(os.path.expanduser("~"))
            scratch = [os.path.realpath(x) for x in ("/tmp", "/var/tmp", pipe.run_dir(), os.environ.get("XDG_RUNTIME_DIR") or "/run/user")]
            rp = os.path.realpath(p) + os.sep
            if rest.startswith("{"): pass          # a path that comes in (a file trigger's): whatever it is
            elif not (rest.startswith("~") or rest.startswith("/")): f(i, "note", "relative-path", f"{rest} is written wherever vibe was started (the trigger daemon's folder, say): start it with ~/")
            elif not any(rp.startswith(x + os.sep) for x in [home] + scratch):
                f(i, "note", "outside-home", f"{rest} is outside your home folder and the scratch folders (/tmp): it may not be writable")
        if when and when[0] == "copy" and head in ("copy", "paste"):
            f(i, "note", "copy-loop", "it runs when something is copied and copies too: the desktop ignores its own copy for 10 s, so it won't loop, but what you copied is replaced")
    on = b.get("on")
    if on and on not in ctx.pkinds | {"any"}:
        f("@", "problem", "on-unknown", f"`{on}` isn't a kind of thing (plumb/rules.json: {', '.join(sorted(k for k in ctx.pkinds if k))}, or any): it is never offered")
    if b.get("key"):
        _, fs = keys.check_key(b["key"], name, ctx.saved, ctx.desk, ctx.live)
        for x in fs: x.pop("refuse", None); x["title"] = "Starts"; out.append(x)
    if when and when[0] in ("copy", "event", "app", "file"):
        for n_, o in sorted(ctx.saved.items()):
            if n_ == name or n_ not in ctx.live or not o.get("when"): continue
            try: same = triggers.parse(o["when"]) == when
            except pipe.Stop: same = False
            if same: f("@", "note", "same-trigger", f"`{n_}`" + (f" ({o['title']})" if o.get("title") and o["title"] != n_ else "") + (" also runs when something is copied" if when[0] == "copy" else f" also runs on `{o['when']}`") + ": both run, in no set order")
    at = {i: n for n, i in enumerate(seq)}
    out.sort(key=lambda x: (x["level"] != "problem", at.get(x["step"], -1)))
    return out

def line(x):
    """One finding for a terminal: `problem        s3 Paste: ...`."""
    return f"{'problem' if x['level'] == 'problem' else 'worth knowing':<14} " + (f"{x['step']} " if x["step"] not in ("", "@") else "") + (f"{x['title']}: " if x.get("title") else "") + x["say"]
