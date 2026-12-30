#!/usr/bin/env python3
"""Build iosNative/AllergieCheck/Resources/FoodNames.json.

Sources: the Open Food Facts ingredient and additive taxonomies (ODbL 1.0),
corrected by overrides.json. Usage:

    python3 build_food_names.py ingredients.txt additives.txt [-v]

Each entry of the output has:
  a: names a user may type (normalized)     t: terms to look for on a label
  x: other foods to ignore ("pomme cannelle" for "pomme")
A term is left out when a shorter one already finds it ("compote de pommes" -> "pomme").
"""
import json, re, sys, unicodedata
from collections import defaultdict
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUT = HERE.parents[1] / "iosNative/AllergieCheck/Resources/FoodNames.json"
LANGS = ("fr", "en", "xx")
MAX_DERIVED = 60


def norm(value):
    """Must stay identical to AllergenCatalog.normalize in the app."""
    value = value.lower().replace("œ", "oe").replace("’", "'")
    value = "".join(c for c in unicodedata.normalize("NFD", value) if not unicodedata.combining(c))
    return " ".join(w[:-1] if len(w) > 3 and w.endswith("s") else w
                    for w in re.split(r"[\s-]+", value) if w)


def plurals(key):
    """Plurals that norm() does not handle: poireaux, choux, cherries, potatoes."""
    out = {key}
    if key.endswith(("eau", "ou")): out.add(key + "x")
    if key.endswith("eaux") or key == "choux": out.add(key[:-1])
    if re.search(r"[^aeiou]y$", key): out.add(key[:-1] + "ie")
    if key.endswith("o"): out.add(key + "e")
    return out


def is_label_name(name):
    """Chemical registry numbers, formulas and very long names never help on a food label."""
    return (len(name) <= 40 and not re.search(r"\d{2,}-\d\d-\d", name)
            and not re.search(r"\b(alpha|beta)\b|[α-ω]|\bC\.?I\.? |\bCAS\b", name)
            and not re.fullmatch(r"C\d+H\d+\w*", name))


def names_of(line):
    parts = line.replace("\\,", "\0").split(",")
    names = [p.replace("\0", ",").strip() for p in parts]
    return [n for n in names if n and is_label_name(n)]


def load(path):
    nodes = []
    for block in re.split(r"\n\s*\n", Path(path).read_text(encoding="utf8")):
        names, parents = defaultdict(list), []
        for line in block.split("\n"):
            if m := re.match(r"<\s*(\w+)\s*:\s*(.+)", line):
                parents.append((m[1], norm(m[2].replace("\\,", ","))))
            elif m := re.match(r"(fr|en|xx)\s*:\s*(.*)$", line):
                names[m[1]] += names_of(m[2])
        if names:
            nodes.append((names, parents))
    index = {}
    for i, (names, _) in enumerate(nodes):
        for lang, values in names.items():
            for v in values: index.setdefault((lang, norm(v)), i)
    children = defaultdict(set)
    for i, (_, parents) in enumerate(nodes):
        for p in parents:
            if p in index and index[p] != i: children[index[p]].add(i)
    return nodes, children


def descendants(i, children):
    seen, stack = {i}, [i]
    while stack:
        for c in children[stack.pop()] - seen:
            seen.add(c); stack.append(c)
    return seen


def word_pattern(word):
    """Same rule as containsTerm in the app."""
    if re.search(r"[^aeiou]y$", word): return re.escape(word[:-1]) + "(?:y|ies?)"
    if word.endswith(("eau", "eu", "ou")): return re.escape(word) + "[xs]?"
    # "e" alone: normalized names have lost their final "s" ("tomatoe")
    if word.endswith(("o", "s", "x", "z", "ch", "sh")): return re.escape(word) + "(?:s|es?)?"
    return re.escape(word) + "s?"


def contains(term, text):
    pattern = r"[\s-]+".join(word_pattern(w) for w in term.split())
    return re.search(r"(?<![a-z0-9])" + pattern + r"(?![a-z0-9])", text) is not None


def minimal(terms):
    """Keep the shortest terms; drop those that contain a kept one."""
    unique = {}
    for t in terms:
        t = t.strip() if re.search(r"[A-Z]{2}|\d", t) else t.strip().lower()
        old = unique.get(norm(t))
        # "lécithine" reads better than "Lécithines" or "lecithine"
        if old is None or (t.endswith("s"), t.isascii()) < (old.endswith("s"), old.isascii()): unique[norm(t)] = t
    kept = []
    for key, value in sorted(unique.items(), key=lambda kv: (len(kv[0].split()), len(kv[0]))):
        if len(key) > 1 and not any(contains(k, key) for k, _ in kept): kept.append((key, value))
    return [v for _, v in kept]


def main(paths):
    ov = json.loads((HERE / "overrides.json").read_text(encoding="utf8"))
    banned = {norm(x) for x in ov["drop_everywhere"]}
    skipped = {norm(x) for x in ov["drop_entries"]}
    entries, by_alias = [], {}

    for path in paths:
        nodes, children = load(path)
        for lang in LANGS:                      # French names win over English ones
            for i, (names, _) in enumerate(nodes):
                for v in names.get(lang, []):
                    by_alias.setdefault(norm(v), (path, i))
        for i, (names, _) in enumerate(nodes):
            own = [n for l in LANGS for n in names.get(l, [])]
            if not own or any(norm(n) in skipped for n in own): own = []
            family = descendants(i, children) if own else set()
            derived = [n for d in sorted(family - {i}) for l in LANGS for n in nodes[d][0].get(l, [])]
            entries.append({"id": (path, i), "a": {norm(n) for n in own},
                            "own": [n for n in own if norm(n) not in banned],
                            "der": [n for n in derived if norm(n) not in banned], "x": []})
    lookup = {e["id"]: e for e in entries}

    # An additive that is also an ingredient ("lécithine") brings its E number to that entry
    for e in entries:
        if e["id"][0] == paths[0]: continue
        for ref in {by_alias[a] for a in e["a"] if by_alias[a][0] == paths[0]}:
            twin = lookup[ref]
            if twin["own"]: twin["own"] = twin["own"] + e["own"]

    def find(name):
        ref = by_alias.get(norm(name))
        return lookup.get(ref) if ref else None

    for e in entries:
        terms = minimal(e["own"] + e["der"])
        # Very broad groups ("céréale") would give unreliable lists: keep their own names only
        e["all"], e["n_own"] = terms, len(minimal(e["own"]))
        e["t"] = terms if len(terms) <= MAX_DERIVED else minimal(e["own"])

    curated = {}
    for name, o in ov["entries"].items():
        e = find(name)
        if e is None or not e["own"] or e["id"] in {c["id"] for c in curated.values()}:
            e = {"id": ("override", name), "a": set(), "t": [name], "own": [name], "x": []}
            entries.append(e); lookup[e["id"]] = e
        dropped = {norm(x) for x in o.get("drop", [])}
        base = o["only"] if "only" in o else e.get("all", e["t"]) + o.get("add", [])
        e["base"] = [t for t in base if norm(t) not in dropped]
        e["x"] = list(o.get("mask", []))
        for a in [name] + o.get("aliases", []):
            e["a"].add(norm(a)); by_alias[norm(a)] = e["id"]
        curated[norm(name)] = e

    def expand(name, seen=()):
        e, o = curated[norm(name)], next(v for k, v in ov["entries"].items() if norm(k) == norm(name))
        terms, masks = list(e["base"]), list(e["x"])
        for other in o.get("include", []):
            if other in seen: continue
            if norm(other) in curated:
                t, x = expand(other, seen + (name,))
            else:
                t, x = find(other)["t"], []
            terms += t; masks += x
        gone = {norm(x) for x in o.get("drop_mask", [])}
        return terms, [m for m in masks if norm(m) not in gone]

    results = {n: expand(n) for n in ov["entries"]}
    for n, (t, x) in results.items():
        curated[norm(n)]["t"], curated[norm(n)]["x"] = minimal(t), sorted(set(x))
        curated[norm(n)]["t"] += ov["entries"][n].get("extra", [])

    owner = {}
    for alias, ref in by_alias.items():
        for p in plurals(alias): owner.setdefault(p, ref)
    owner.update(by_alias)
    aliases = defaultdict(set)
    for alias, ref in owner.items():
        if len(alias) > 1: aliases[ref].add(alias)
    out = []
    for e in entries:
        a = sorted(aliases.get(e["id"], ()))
        if a and e["t"]:
            item = {"a": a, "t": e["t"]}
            if e["x"]: item["x"] = e["x"]
            out.append(item)
    if "-v" in sys.argv:
        for item in out:
            missed = [a for a in item["a"] if not any(contains(norm(t), a) for t in item["t"])]
            if missed: print("typed name not in its own label terms:", missed, item["t"][:6])
    OUT.parent.mkdir(parents=True, exist_ok=True)
    body = ",\n".join(json.dumps(x, ensure_ascii=False, separators=(",", ":")) for x in out)
    source = "Open Food Facts taxonomies, modified. Open Database License (ODbL) 1.0."
    OUT.write_text('{"source":%s,"entries":[\n%s\n]}\n' % (json.dumps(source), body), encoding="utf8")
    print(len(out), "entries,", sum(len(x["a"]) for x in out), "aliases,", OUT.stat().st_size // 1024, "KB")


if __name__ == "__main__":
    main([a for a in sys.argv[1:] if a != "-v"])
