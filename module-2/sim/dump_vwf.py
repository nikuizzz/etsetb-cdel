"""Print a cycle table (sampled just before each rising edge + 400 ns, i.e. after it) from a simulated .vwf."""
import re, sys
txt = open(sys.argv[1]).read()
sigs = {}
for m in re.finditer(r'TRANSITION_LIST\("([^"]+)"\)\s*\{(.*?)\n\}', txt, re.S):
    name, body = m.group(1), m.group(2)
    segs = []
    def walk(lines, i):
        out = []; rep = 1
        while i < len(lines):
            l = lines[i].strip()
            if l.startswith("REPEAT"): rep = int(l.split("=")[1].strip(" ;"))
            elif l == "NODE": sub, i = walk(lines, i + 2); out += sub
            elif l.startswith("LEVEL"):
                p = l.split(); out.append((p[1], float(p[3].rstrip(";"))))
            elif l == "}": return out * rep, i
            i += 1
        return out * rep, i
    segs, _ = walk(body.split("\n"), 0)
    sigs[name] = segs
def val(name, t):
    acc = 0
    for lv, d in sigs[name]:
        acc += d
        if t < acc: return lv
    return "?"
buses = {}
for n in sigs:
    b = re.match(r"(.*)\[(\d+)\]$", n)
    if b: buses.setdefault(b.group(1), []).append(int(b.group(2)))
cols = [c for c in sys.argv[2].split(",")]
def cv(c, t):
    if c in buses:
        bits = [val(f"{c}[{i}]", t) for i in sorted(buses[c], reverse=True)]
        if any(x not in "01" for x in bits): return "".join(bits)
        v = int("".join(bits), 2); return f"{v:X}" if len(bits) > 4 else str(v)
    return val(c, t)
OFF = 200 if "--pre" in sys.argv else 900
dur = sum(d for _, d in sigs["clk"])
print("t(us) " + " ".join(f"{c:>6}" for c in cols))
prev = None
for k in range(int(dur // 1000)):
    t = k * 1000 + OFF
    row = [cv(c, t) for c in cols]
    if row != prev or "--all" in sys.argv:
        print(f"{k:5d} " + " ".join(f"{x:>6}" for x in row))
    prev = row
