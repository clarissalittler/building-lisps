"""Build a single offline reading copy, with local links into the source appendix."""
from html import escape
import json
import re
import subprocess
import tempfile
from pathlib import Path
from markdown_it import MarkdownIt

root = Path(__file__).resolve().parents[1]
chapters = [root / "README.md", *sorted((root / "book").glob("*.md")), root / "ROADMAP.md", root / "PLAN.md"]
sources = [p for folder in ["bootstrap", "src", "lib", "examples", "target", ".", "tests", "tools"]
           for p in sorted((root / folder).glob("*.lisp"))]
anchors = {p: "part-" + p.stem for p in chapters + sources}
# Source files may share a basename, e.g. the image driver and its implementation.
for path in sources:
    if sum(p.stem == path.stem for p in sources + chapters) > 1:
        anchors[path] = "source-" + path.parent.name + "-" + path.stem
assert len(set(anchors.values())) == len(anchors)
md = MarkdownIt("commonmark", {"html": False}).enable("table")
default_fence = md.renderer.rules["fence"]


def heap_lab():
    output = subprocess.check_output(["sbcl", "--script", "tools/heap-trace.lisp"],
                                     cwd=root, text=True, timeout=15)
    runs = {}
    for row in output.splitlines():
        event, root_word, *cells = row.split("\t")
        policy, choice, action, address, target = event.split()
        runs.setdefault(policy + choice, []).append([action, address, target, root_word, cells])
    assert len(runs) == 6 and all(frames[-1][0] == "END" for frames in runs.values())
    data = json.dumps(runs).replace("<", r"\u003c")
    return f"""<div class="machine heap-lab" hidden>
<header>Counter heap <output aria-live="polite"></output></header>
<div class="selectors">
<label>Collector <select><option value="SWEEP">Mark and sweep</option>
<option value="COPY">Copying</option></select></label>
<label>Keep <select><option value="BOTH">Returned list</option>
<option value="ONE">Just up</option><option value="NONE">Nothing</option></select></label>
</div>
<div class="transport"><button>Start</button><button>Back</button><button>Step</button><button>End</button></div>
<input type="range" aria-label="Collection event" min="0" value="0">
<p class="gc-caption" aria-live="polite"></p>
<div class="spaces"></div>
<small>@ marks an address. Each row holds one object. Highlighted rows changed at this event.</small>
<script type="application/json">{data}</script></div>"""


def tail_lab():
    rows = subprocess.check_output(["sbcl", "--script", "tools/tail-trace.lisp"],
                                   cwd=root, text=True, timeout=15)
    data = {}
    for row in rows.splitlines():
        file, mode, *values = row.split()
        data.setdefault(file, {}).setdefault(mode, []).append(list(map(int, values)))
    pairs = {}
    for file, modes in data.items():
        assert len(modes["DIRECT"]) == len(modes["TAIL"]) == 9
        pairs[file] = list(zip(modes["DIRECT"], modes["TAIL"]))
        assert all(a[0] == b[0] == 8-i for i, (a, b) in enumerate(pairs[file]))
    control = """<div class="transport"><button>Start</button><button>Back</button><button>Step</button><button>End</button></div>"""
    return f"""<div class="machine tail-lab" hidden>
<header>Entering walk <output aria-live="polite"></output></header>
<div class="selectors"><label>Recursive branch <select>
<option value="tail-lab">(walk (- n 1))</option>
<option value="pending">(+ 1 (walk (- n 1)))</option>
</select></label></div>
{control}
<input type="range" aria-label="Recursive descent" min="0" value="0">
<p class="position" aria-live="polite"></p><div class="races"></div>
<small>Measured after binding n, before installing this call’s block. Each square represents one record or object.</small>
<script type="application/json">{json.dumps(pairs)}</script></div>"""


def control_lab(source):
    name = source.splitlines()[0].split()[-1]
    watch = {"rewind": ["n", "again", "log"], "wind": ["count", "again", "log"],
             "split": ["--effects", "k"]}[name]
    program, answer = source.split("\n", 1)[1].rsplit(" => ", 1)
    assert program.rsplit("\n;", 1)[0].strip() == (root / f"examples/{name}.lisp").read_text().strip()
    output = subprocess.check_output(["sbcl", "--script", "tools/cek-trace.lisp", *watch],
                                     input=source, cwd=root, text=True, timeout=15)
    steps = [line.split("\t") for line in output.splitlines()]
    assert all(len(row) == 8 and int(row[0]) == i for i, row in enumerate(steps))
    assert steps[-1][1:3] == ["DONE", answer.strip()]
    data = json.dumps(steps).replace("<", r"\u003c")
    return f"""<div class="machine control-lab" hidden>
<header>Continuation machine <output aria-live="polite"></output></header>
<div class="transport"><button>Start</button><button>Back</button><button>Step</button><button>End</button></div>
<input type="range" aria-label="Machine step" min="0" value="0">
<div class="milestones" role="group" aria-label="Jump to an event"></div>
<p class="instruction" aria-live="polite"></p>
<dl><dt>Control</dt><dd></dd><dt>Continuation</dt><dd></dd><dt>Next frames</dt><dd></dd>
<dt>Watched cells</dt><dd></dd><dt>Wind depth</dt><dd></dd></dl>
<small>State before the indicated action. Step once to see its effect.
The next frame is on the left. K numbers identify shared frame lists.</small>
<script type="application/json">{data}</script></div>"""


def task_lab(source):
    runs = {}
    for name, expected in [("pipeline", "FINISHED"), ("stalled", "BLOCKED")]:
        text = (root / f"examples/{name}.lisp").read_text()
        if name == "pipeline":
            assert source.split("\n", 1)[1].strip() == text.strip()
        output = subprocess.check_output(["sbcl", "--script", "tools/task-trace.lisp"],
                                         input=text, text=True, cwd=root, timeout=15)
        rows = [line.split("\t") for line in output.splitlines()]
        status, count = rows.pop()
        assert status == expected and rows[-1][-1] == count
        states = {}
        frames = []
        for who, action, value, queue, blocked in rows:
            ready = queue.strip("()").split() if queue != "NIL" else []
            if action in ("SEND", "RECEIVE", "DONE"):
                states[who] = [action, value]
            for i, task in enumerate(ready):
                states[task] = ["READY", i+1]
            assert sum(v[0] in ("SEND", "RECEIVE") for v in states.values()) == int(blocked)
            frames.append([who, action, value, ready, blocked, states.copy()])
        runs[name] = frames
    data = json.dumps(runs).replace("<", r"\u003c")
    return f"""<div class="machine task-lab" hidden>
<header>Cooperative scheduler <output aria-live="polite"></output></header>
<div class="selectors"><label>Source sends <select>
<option value="pipeline">6 and 7</option><option value="stalled">6 only</option></select></label></div>
<div class="transport"><button>Start</button><button>Back</button><button>Step</button><button>End</button></div>
<input type="range" aria-label="Scheduler turn" min="0" value="0">
<p class="decision" aria-live="polite"></p>
<div class="workers"></div>
<dl><dt>Ready</dt><dd></dd><dt>Waiting</dt><dd></dd></dl>
<small>Each step runs one task until it requests a transfer or returns.
The next task is at the left of the ready queue.</small>
<script type="application/json">{data}</script></div>"""


def macro_lab(source):
    assert source.split("\n", 1)[1].split("; macros =>")[0].strip() == (root / "examples/capture.lisp").read_text().strip()
    output = subprocess.check_output(["sbcl", "--script", "tools/macro-trace.lisp"],
                                     text=True, cwd=root, timeout=15)
    runs = {}
    for line in output.splitlines():
        header, body = line.split("\t")
        x, bonus, name, result = header.split()
        runs.setdefault(x + "/" + bonus, {})[name] = [int(result), body]
    assert len(runs) == 9
    for key, row in runs.items():
        x, bonus = map(int, key.split("/"))
        assert [entry[0] for entry in row.values()] == [78 + bonus, 39 + x + bonus] + [40 + x] * 3
        assert row["sealed"] == row["hygiene"]
    data = json.dumps(runs).replace("<", "\\u003c")
    return f"""<div class="machine macro-lab" hidden>
<header>Whose binding? <output aria-live="polite"></output></header>
<div class="selectors">
<label>Caller’s TMP <select><option>2</option><option>10</option><option>39</option></select></label>
<label>Local CREDIT adds <select><option>100</option><option>1</option><option>-1</option></select></label>
</div>
<div class="policies" role="group" aria-label="Select an expansion"></div>
<pre aria-live="polite"></pre>
<dl><dt>Input reads</dt><dd></dd><dt>Helper</dt><dd></dd><dt>Calculation</dt><dd></dd></dl>
<small>Choose a row to inspect the generated body. Each result comes from a guest run.
The definition of CREDIT adds 1.</small>
<script type="application/json">{data}</script></div>"""


def dispatch_lab(source):
    assert source.split("; clos =>")[0].strip().endswith("(funcall *simplifier* *tree* *policy*)")
    output = subprocess.check_output(["sbcl", "--script", "tools/dispatch-trace.lisp"],
                                     text=True, cwd=root, timeout=15)
    frames = []
    for line in output.splitlines():
        action, counts, methods, answer = line.split("\t")
        hits, misses, entries = map(int, counts.strip("()").split())
        chain = methods[1:-1].split(") (")
        frames.append([action, hits, misses, entries, [x.strip("()") for x in chain], answer])
    assert [f[0] for f in frames] == ["START", "FIRST", "AGAIN", "INSTALL", "CHANGED", "REMOVE", "RESTORED"]
    assert frames[2][1:4] == [10, 4, 4] and frames[3][3] == frames[5][3] == 0
    assert frames[4][-1] == "(+ X 6)" and frames[1][-1] == frames[6][-1] == "(+ X (* 2 3))"
    data = json.dumps(frames).replace("<", "\\u003c")
    return f"""<div class="machine dispatch-lab" hidden>
<header>Live method changes <output aria-live="polite"></output></header>
<div class="transport"><button>Start</button><button>Back</button><button>Step</button><button>End</button></div>
<input type="range" aria-label="Dispatch experiment step" min="0" value="0">
<div class="milestones" role="group" aria-label="Jump to a change or walk"></div>
<p class="reason" aria-live="polite"></p>
<div class="counts"><div>Hits<strong></strong></div><div>Misses<strong></strong></div>
<div>Entries<strong></strong></div></div>
<h4>Applicable methods for (* 2 3)</h4>
<ol></ol>
<dl><dt>Tree result</dt><dd></dd></dl>
<small>One recorded session. Counts belong to REWRITE-WITH. The first row
is the most specific method. Highlighted rows are new since the previous step.</small>
<script type="application/json">{data}</script></div>"""


def debugger_lab(source):
    form = source.split("\n", 1)[1].strip()
    commands = ["where", "bindings", "restarts"]
    choices = ["(add-budget 1)", "(return-partial)", "(abandon)"]
    responses = []
    for choice, answer in zip(choices, ["((+ X 6) 2)", "((+ X (* 2 3)) 1)", "(NIL ABANDONED)"]):
        lines = "\n".join([form, *commands, choice, ""])
        transcript = subprocess.check_output(
            ["sbcl", "--script", "run.lisp", "debug", "target/recover.lisp"],
            cwd=root, input=lines, text=True, timeout=15)
        start, calls, bindings, offers, result = transcript.split("debug> ")
        assert start.startswith("cl> ") and result.endswith("cl> ")
        stop = start.splitlines()[1]
        assert "BUDGET-EMPTY" in stop and answer in result
        state = [stop, calls.strip("\n"), bindings.strip("\n"), offers.strip()]
        if not responses:
            responses.extend(state)
        assert responses[:4] == state
        responses.append(result[:-4].strip())
    data = json.dumps(responses).replace("<", "\\u003c")
    inspect = "".join(f'<button>{label}</button>' for label in commands)
    invoke = "".join(f'<button>{label}</button>' for label in choices)
    return f"""<div class="machine debugger-lab" hidden>
<header>Guest debugger <output></output></header>
<p class="stop"></p>
<div class="milestones inspect" role="group" aria-label="Inspect the suspended call">{inspect}</div>
<pre aria-live="polite"></pre>
<div class="milestones choose" role="group" aria-label="Choose a restart">{invoke}</div>
<button class="repeat">Run trial again</button>
<script type="application/json">{data}</script></div>"""


def image_lab():
    with tempfile.TemporaryDirectory() as d:
        def run(action):
            return subprocess.check_output(["sbcl", "--script", "tools/image.lisp", action,
                                            str(Path(d) / "ring")], cwd=root, text=True)
        run("save")
        states = [[line.split() for line in group.strip().splitlines()]
                  for group in run("restore").split("*RING* = @0\n")[1:]]
    assert len(states) == 2
    for rows, n in zip(states, ("40", "42")):
        assert rows[0][-1] == "@0" and rows[2][-1] == rows[5][-1] == "@4"
        assert rows[4][-1] == n
    return f"""<div class="machine image-lab" hidden>
<header>Follow a reference <output aria-live="polite"></output></header>
<div class="milestones"></div><dl></dl>
<div class="transport"><button>Return to root</button><button>Call writer (+2)</button></div>
<script type="application/json">{json.dumps(states)}</script></div>"""


def render_fence(tokens, idx, options, env):
    html = default_fence(tokens, idx, options, env)
    source = tokens[idx].content
    if source.startswith("; image lab"):
        return html + image_lab()
    if source.startswith("; macro lab\n"):
        return html + macro_lab(source)
    if source.startswith("; dispatch lab\n"):
        return html + dispatch_lab(source)
    if source.startswith("; debugger lab\n"):
        return html + debugger_lab(source)
    if source.startswith("; task lab\n"):
        return html + task_lab(source)
    if source.startswith("; control lab "):
        return html + control_lab(source)
    if source.startswith("; tail lab\n"):
        assert source.split("\n", 1)[1].split("; opt =>")[0].strip() == (root / "examples/tail-lab.lisp").read_text().strip()
        return html + tail_lab()
    if source.startswith("; heap lab\n"):
        assert source.split("\n", 1)[1].strip() == (root / "examples/heap-counter.lisp").read_text().strip()
        return html + heap_lab()
    if not source.startswith("; step\n"):
        return html
    run = subprocess.run(["sbcl", "--script", "tools/trace.lisp"], input=source,
                         text=True, cwd=root, capture_output=True, timeout=15)
    if run.returncode:
        raise RuntimeError(run.stderr)
    frames = [row.split("\t") for row in run.stdout.splitlines()]
    assert all(len(row) == 8 for row in frames) and frames[-1][1] == "HALTED"
    data = json.dumps(frames).replace("<", r"\u003c")
    names = ["Results", "Operand stack", "Arguments", "Lexical frames", "Dynamic cells", "Control stack"]
    cells = "".join(f"<dt>{name}</dt><dd></dd>" for name in names)
    return html + f"""<div class="machine" hidden>
<header>Next instruction <output aria-live="polite"></output></header>
<div class="instruction"></div>
<div class="transport"><button>Start</button><button>Back</button><button>Step</button><button>End</button></div>
<input type="range" aria-label="Instructions executed" min="0" max="{len(frames)-1}" value="0">
<dl>{cells}</dl>
<small>Recorded VM run · Changed fields are highlighted. Stack tops are on the left.</small>
<script type="application/json">{data}</script></div>"""


md.renderer.rules["fence"] = render_fence
# The contents page supplies the part names and the chapter order.
groups = {}
listed = []
for line in chapters[0].read_text().splitlines():
    if line.startswith("## Part "):
        group = line[3:]
    match = re.match(r"^\| \[(\d+\. .*?)\]\((book/.*?\.md)\)", line)
    if match:
        path = root / match[2]
        assert path.read_text().splitlines()[0] == "# " + match[1], path
        assert match[1].startswith(f"{len(listed)+1}. "), path
        if group not in groups.values():
            groups[path] = group
        listed.append(path)
assert listed == chapters[1:-2] and len(groups) == 13
for path, following in zip(listed, listed[1:]):
    assert f"]({following.name})" in path.read_text().splitlines()[-1], path

nav = []
sections = []


def add(path, title, content):
    tag = anchors[path]
    if path in groups:
        nav.append(f"<strong>{escape(groups[path])}</strong>")
    if path == chapters[-2]:
        nav.append("<strong>Reference</strong>")
    nav.append(f'<a href="#{tag}">{escape(title)}</a>')
    sections.append(f'<section id="{tag}">{content}<a class="back" href="#top">↑ Contents</a></section>')


for path in chapters:
    source = path.read_text(encoding="utf-8")
    tokens = md.parse(source)
    for token in tokens:
        for child in token.children or []:
            if child.type == "link_open":
                href = child.attrGet("href")
                if not href.startswith("https://"):
                    target = (path.parent / href).resolve()
                    child.attrSet("href", "#" + anchors[target])
    body = md.renderer.render(tokens, md.options, {})
    body = body.replace("<table>", '<div class="wide"><table>').replace("</table>", "</table></div>")
    if path in groups:
        body = f'<div class="part-title">{escape(groups[path])}</div>' + body
    add(path, source.splitlines()[0][2:], body)

nav.append("<strong>Worked sources</strong>")
for path in sources:
    title = path.relative_to(root).as_posix()
    add(path, title, f'<h1>{title}</h1><pre><code>{escape(path.read_text())}</code></pre>')

css = (root / "tools/book.css").read_text()
js = (root / "tools/book.js").read_text()
page = f"""<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Building Lisps</title><style>{css}</style></head>
<body id="top"><nav aria-label="Contents"><a class="skip" href="#part-README">Start reading ↓</a>{''.join(nav)}</nav>
<main>{''.join(sections)}</main><script>{js}</script></body></html>"""
dest = root / "build/building-lisps.html"
dest.parent.mkdir(exist_ok=True)
dest.write_text(page, encoding="utf-8")
print(f"{dest} · {len(chapters)} sections and {len(sources)} source files")
