"""Snippets and quicklinks: Spotlight's small everyday stores.

A snippet is text pasted into the window in front (`vibe snippet paste NAME`, or its row in
Spotlight): ~/.config/vibeos/snippets.json, the owner's, no defaults.
    {"sig": {"title": "Signature", "keyword": ";s", "text": ["Best,", "Aryaman"]},
     "reply": {"keyword": "re", "text": "Hi {query}, thanks for the note."}}
`text` is a string or a list of lines. Filled in, in one pass (a filled value is never read
again): {date} 2026-12-26, {time} 14:05, {clipboard}, {selection} (what is selected now),
{query} (what follows the keyword in Spotlight, made one line). Other braces stay as written,
so code survives (and a literal {date} can't be written). Then control characters are
dropped (all but line break and tab: no escape sequences, no Ctrl+C), \r\n and \r become
\n, and trailing whitespace goes, so it never ends in a line break. Line breaks inside it
stay: a terminal without bracketed paste runs each line before the last. It is pasted,
never typed, through the bodges' `paste` stage, which marks the copy so no `copy` bodge
starts from it; the clipboard keeps the snippet afterwards. Refused to the vibe agent
(pasting into the owner's window is theirs to do), and when the text uses {clipboard} and the
clipboard holds a password manager's copy.

A quicklink is a keyword and what to look for: plumb/quicklinks.json, with the owner's
~/.config/vibeos/quicklinks.json in front (same name replaces, null hides one of ours).
    {"gh": {"title": "Search GitHub", "url": "https://github.com/search?q={query:q}", "home": "https://github.com"}}
`url` opens through plumbing's url `open` verb; `run` is an argv (no shell) with {query} as one
argument, written by hand only and refused to the agent. {query:q} is URL-quoted (rules.json's
language); a bare {query} is put in as typed, so in a url's host it picks the host: use {query:q}
after the ? . The query is made one line and its control characters dropped. The keyword is
the name unless `keyword` says otherwise.
"""
import json, os, re, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import plumb, pipe

HERE = os.path.dirname(os.path.abspath(__file__))
CAP = 20000
WORDS = {"add", "rm", "paste"}          # the CLI's own words: not names

def conf(name): return os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "vibeos", name)
def own_path(): return conf("snippets.json")
def links_path(): return conf("quicklinks.json")

def _raw(p):
    """The file as written, or (None, why) when it can't be read as an object."""
    try: d = json.load(open(p, encoding="utf-8"))
    except FileNotFoundError: return {}, ""
    except (OSError, ValueError) as e: return None, f"can't be read ({e})"
    return (d, "") if isinstance(d, dict) else (None, "not an object")

def _write(p, d):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    with open(p + ".tmp", "w", encoding="utf-8") as f: json.dump(d, f, indent=2, ensure_ascii=False); f.write("\n")
    os.replace(p + ".tmp", p)

def good_keyword(k): return isinstance(k, str) and bool(re.fullmatch(r"\S{1,16}", k))

def _snippet(n, v):
    if not pipe.good_name(n) or n in WORDS: return "not a name (letters, digits, . _ -)"
    if not isinstance(v, dict): return "not an object"
    t = v.get("text")
    if isinstance(t, list) and all(isinstance(x, str) for x in t): t = "\n".join(t)
    if not isinstance(t, str) or not t.strip(): return "no text (a string, or a list of lines)"
    if v.get("keyword") not in (None, "") and not good_keyword(v["keyword"]): return "a keyword is 1-16 characters, no spaces"
    if not isinstance(v.get("title") or "", str): return "its title isn't words"
    return {"title": v.get("title") or n, "keyword": v.get("keyword") or None, "text": t}

def load():
    """name -> {title, keyword, text}, and what is wrong in the file (skipped, never raised)."""
    raw, why = _raw(own_path())
    if raw is None: return {}, [f"snippets.json: {why}: no snippets"]
    out, probs = {}, []
    for n, v in raw.items():
        if n.startswith("_"): continue
        s = _snippet(n, v)
        if isinstance(s, str): probs.append(f"snippets.json: {n}: {s}")
        else: out[n] = s
    return out, probs

def _link(n, v):
    if not pipe.good_name(n) or n in WORDS: return "not a name (letters, digits, . _ -)"
    if not isinstance(v, dict): return "not an object"
    url, run = v.get("url"), v.get("run")
    if url is not None and not (isinstance(url, str) and re.match(r"https?://", url)): return "its url doesn't start with http:// or https://"
    if run is not None and not (isinstance(run, list) and run and all(isinstance(x, str) for x in run)): return "its run isn't a list of words"
    if (url is None) == (run is None): return "it needs a url or a run, one of them"
    k = v.get("keyword") or n
    if not good_keyword(k): return "a keyword is 1-16 characters, no spaces"
    home = v.get("home")
    if home is not None and not (isinstance(home, str) and re.match(r"https?://", home)): return "its home doesn't start with http:// or https://"
    if not isinstance(v.get("title") or "", str): return "its title isn't words"
    return {"title": v.get("title") or n, "keyword": k, "url": url, "run": run, "home": home}

def links():
    """name -> {title, keyword, url, run, home, from}: ours, with the owner's in front."""
    out, probs = {}, []
    for p, frm in ((os.path.join(HERE, "quicklinks.json"), "vibeOS"), (links_path(), "yours")):
        raw, why = _raw(p)
        label = "quicklinks.json" + (" (ours)" if frm == "vibeOS" else "")
        if raw is None: probs.append(f"{label}: {why}: skipped"); continue
        for n, v in raw.items():
            if n.startswith("_"): continue
            if v is None and frm == "yours": out.pop(n, None); continue
            l = _link(n, v)
            if isinstance(l, str): probs.append(f"{label}: {n}: {l}")
            else: out[n] = dict(l, **{"from": frm})
    return out, probs

def taken(skip_snippet=None, skip_link=None):
    """Words Spotlight already answers to: a snippet's name and keyword, a quicklink's keyword."""
    w = {}
    for n, s in load()[0].items():
        if n != skip_snippet:
            for k in filter(None, (n, s["keyword"])): w.setdefault(k.lower(), f"the snippet {n}")
    for n, l in links()[0].items():
        if n != skip_link: w.setdefault(l["keyword"].lower(), f"the quicklink {n}")
    return w

def add(name, text, title=None, keyword=None):
    s = _snippet(name, {"text": text, "title": title, "keyword": keyword})
    if isinstance(s, str): raise pipe.Stop(s)
    tk = taken(skip_snippet=name)
    for k in filter(None, (name, keyword)):
        if k.lower() in tk: raise pipe.Stop(f"{k!r} is {tk[k.lower()]}'s already: pick another")
    raw, why = _raw(own_path())
    if raw is None: raise pipe.Stop(f"snippets.json {why}: mend it by hand first")
    old = raw.get(name) if isinstance(raw.get(name), dict) else {}
    new = {k: v for k, v in old.items() if k not in ("title", "keyword", "text")}
    if title: new["title"] = title
    if keyword: new["keyword"] = keyword
    new["text"] = text.split("\n") if "\n" in text else text
    raw[name] = new
    _write(own_path(), raw)

def remove(name):
    raw, _ = _raw(own_path())
    if not raw or name not in raw or name.startswith("_"): return False
    del raw[name]; _write(own_path(), raw)
    return True

PH = re.compile(r"\{(date|time|clipboard|selection|query)\}")
CONTROL = re.compile(r"[\x00-\x08\x0b-\x1f\x7f-\x9f]")      # C0 but tab and line break, DEL, C1

def _clipboard():
    try: return subprocess.run(["wl-paste", "--no-newline"], capture_output=True, text=True, timeout=2).stdout
    except (OSError, subprocess.SubprocessError): return ""

def expand(text, query="", get=None):
    """The text as it will be pasted. `get`: readers for clipboard and selection (tests); each is
    asked only when its placeholder is there."""
    get, vals = dict({"clipboard": _clipboard, "selection": plumb.selection}, **(get or {})), {}
    def one(m):
        k = m[1]
        if k not in vals:
            if k == "date": vals[k] = time.strftime("%Y-%m-%d")
            elif k == "time": vals[k] = time.strftime("%H:%M")
            elif k == "query": vals[k] = " ".join(query.split())
            else:
                if k == "clipboard" and pipe.secret_types(pipe.clip_types()):
                    raise pipe.Stop("the clipboard holds a password manager's copy: not pasted")
                vals[k] = get[k]() or ""
        return vals[k]
    out = CONTROL.sub("", PH.sub(one, text).replace("\r\n", "\n").replace("\r", "\n")).rstrip()
    if not out.strip(): raise pipe.Stop("it comes out empty: nothing pasted")
    if len(out) > CAP: raise pipe.Stop(f"it comes out longer than {CAP} characters: not pasted")
    return out

def paste(name, query=""):
    if os.environ.get("VIBEOS_AGENT"): raise pipe.Stop("pasting into the owner's window is theirs to do")
    s = load()[0].get(name)
    if not s: raise pipe.Refused(f"no snippet named {name}", 3)
    pipe.stage("paste", expand(s["text"], query), None)

def preview(t):
    line = next((l for l in t.split("\n") if l.strip()), "")
    line = " ".join(line.split())
    return line if len(line) <= 60 else line[:59] + "…"

def listing():
    """What Spotlight reads (`vibe snippet --json`)."""
    ss, p1 = load()
    ls, p2 = links()
    probs, seen = p1 + p2, {}
    for who, k in [(f"the snippet {n}", k) for n, s in ss.items() for k in dict.fromkeys(filter(None, (n, s["keyword"])))] + [(f"the quicklink {n}", l["keyword"]) for n, l in ls.items()]:
        if k.lower() in seen and seen[k.lower()] != who: probs.append(f"{k!r} is both {seen[k.lower()]}'s and {who}'s: {seen[k.lower()]} wins")
        else: seen.setdefault(k.lower(), who)
    return {"snippets": [{"name": n, "title": s["title"], "keyword": s["keyword"], "preview": preview(s["text"]),
                          "query": "{query}" in s["text"], "chars": len(s["text"])} for n, s in sorted(ss.items())],
            "links": [dict({"name": n}, **{k: l[k] for k in ("title", "keyword", "url", "run", "home", "from")}) for n, l in sorted(ls.items())],
            "problems": probs}

def link_target(name, query):
    """{"url": ...} or {"run": [...]}: what NAME does with QUERY, nothing done yet."""
    l = links()[0].get(name)
    if not l: raise pipe.Refused(f"no quicklink named {name}", 3)
    q = " ".join(CONTROL.sub("", query).split())
    if not q:
        if l["home"]: return {"url": l["home"]}
        raise pipe.Stop(f"type what to look for after {l['keyword']}")
    if l["url"]:
        u = plumb.fill(l["url"], {"query": q})
        if not re.match(r"https?://", u): raise pipe.Stop(f"{name} doesn't make a link")
        return {"url": u}
    if q.startswith("-"): raise pipe.Stop("what to look for can't start with - (it would be read as an option)")
    return {"run": [plumb.fill(a, {"query": q}) for a in l["run"]]}

def open_link(name, query):
    t = link_target(name, query)
    if "run" in t:
        if os.environ.get("VIBEOS_AGENT"): raise pipe.Stop("a command quicklink is the owner's to run")
        try: subprocess.Popen(t["run"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except (OSError, ValueError) as e: raise pipe.Stop(str(e))
        return t
    thing = plumb.classify(t["url"])
    if not thing or thing["kind"] != "url": raise pipe.Stop(f"{name} doesn't make a link")
    err = plumb.do(thing, "open")
    if err: raise pipe.Stop(err)
    return t

def add_link(name, url, title=None, home=None, keyword=None):
    """A url quicklink of the owner's (a `run` one is written by hand)."""
    l = _link(name, {k: v for k, v in (("url", url), ("title", title), ("home", home), ("keyword", keyword)) if v})
    if isinstance(l, str): raise pipe.Stop(l)
    tk = taken(skip_link=name)
    if l["keyword"].lower() in tk: raise pipe.Stop(f"{l['keyword']!r} is {tk[l['keyword'].lower()]}'s already: pick another")
    raw, why = _raw(links_path())
    if raw is None: raise pipe.Stop(f"quicklinks.json {why}: mend it by hand first")
    raw[name] = {k: v for k, v in (("title", title), ("keyword", keyword), ("url", url), ("home", home)) if v}
    _write(links_path(), raw)

def remove_link(name):
    """The owner's is deleted; one of ours is hidden (null)."""
    raw, _ = _raw(links_path())
    raw = raw if isinstance(raw, dict) else None
    ours, _ = _raw(os.path.join(HERE, "quicklinks.json"))
    if raw is None or (name not in (ours or {}) and name not in raw) or name.startswith("_"): return False
    if name in (ours or {}) and name in raw and raw[name] is None: return False      # hidden already
    if name in (ours or {}): raw[name] = None
    else: del raw[name]
    _write(links_path(), raw)
    return True
