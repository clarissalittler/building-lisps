function replay(view, frames, render) {
  const scrub = view.querySelector("input");
  const [first, back, next, last] = view.querySelectorAll("button");
  const end = frames.length - 1;
  scrub.max = end;

  function display(i) {
    scrub.value = i;
    first.disabled = back.disabled = i === 0;
    next.disabled = last.disabled = i === end;
    view.querySelector("output").textContent = i + " / " + end;
    render(i, frames);
  }

  first.onclick = () => display(0);
  back.onclick = () => display(scrub.valueAsNumber - 1);
  next.onclick = () => display(scrub.valueAsNumber + 1);
  last.onclick = () => display(end);
  scrub.oninput = () => display(scrub.valueAsNumber);
  display(0);
  view.hidden = false;
  return display;
}

function heapEvent(view, i, frames) {
  const [action, from, to, root, cells] = frames[i];
  const live = cells.filter(x => x !== "free").length;
  const caption = {
    BEGIN: "Predict which addresses survive, then step through the collection.",
    MARK: "Mark @" + from + " and add it to the worklist.",
    SCAN: "Finished following the fields of @" + from + ".",
    COPY: "Copy @" + from + " to @" + to + ". The incoming link changes next.",
    FREE: "Reclaim unmarked object @" + from + ".",
    END: live + " live, " + (6-live) + " reclaimed. Try changing the root."
  };
  view.querySelector(".gc-caption").textContent = "Root " + root + " · " + caption[action];
  const spaces = view.querySelector(".spaces");
  spaces.replaceChildren();
  const status = {};
  for (const [event, src, dst] of frames.slice(0,i+1)) {
    if (event === "COPY") {status[src] = "→ @" + dst; status[dst] = "queued";}
    if (event === "MARK") status[src] = "marked";
    if (event === "SCAN") status[src] = "scanned";
  }
  for (let base = 0; base < cells.length; base += 6) {
    const group = document.createElement("div");
    const heading = document.createElement("h4");
    heading.textContent = cells.length === 6 ? "Heap" : (base === 0 ? "Old space" : "New space");
    group.append(heading);
    for (let j = base; j < base + 6; j++) {
      const row = document.createElement("div");
      row.className = "heap-row";
      if (j === Number(from) || j === Number(to) || (i > 0 && frames[i-1][4][j] !== cells[j]))
        row.classList.add("changed");
      const addr = document.createElement("strong");
      addr.textContent = "@" + j;
      const data = document.createElement("span");
      data.textContent = cells[j];
      const state = document.createElement("em");
      state.textContent = cells[j] === "free" ? "" : (status[j] || "");
      row.append(addr, data, state);
      group.append(row);
    }
    spaces.append(group);
  }
}

function descent(view, i, frames) {
  const [ordinary, optimized] = frames[i];
  view.querySelector(".position").textContent = "n = " + ordinary[0] +
    (i === frames.length - 1 ? " · Base case reached" : " · Entering the body");
  const chart = view.querySelector(".races");
  chart.replaceChildren();
  for (const [name, snapshot] of [["Ordinary calls", ordinary], ["Tail pass enabled", optimized]]) {
    const group = document.createElement("div");
    const heading = document.createElement("h4");
    heading.textContent = name;
    group.append(heading);
    ["Return records", "Block records", "Live objects", "Allocated so far"].forEach((label, j) => {
      const row = document.createElement("div");
      const meter = document.createElement("span");
      const number = document.createElement("strong");
      number.textContent = snapshot[j+1];
      meter.setAttribute("aria-hidden", "true");
      for (let k = 0; k < snapshot[j+1]; k++) meter.append(document.createElement("i"));
      row.append(label, meter, number);
      group.append(row);
    });
    chart.append(group);
  }
}
function taskTurn(view, i, frames) {
  const [who, action, value, ready, blocked, states] = frames[i];
  const [channel, peer] = value.replace(/[()]/g,"").split(" ");
  const text = {
    START: "All three tasks are ready.",
    SEND: who + " waits to send on " + value + ".",
    RECEIVE: who + " waits to receive on " + value + ".",
    MATCH: who + " meets " + peer + " on " + channel + ". " + peer + " rejoins the queue ahead of " + who + ".",
    DONE: who + " returns " + value + "."
  };
  const end = ready.length ? "" : (blocked === "0" ? " Finished." : " Blocked.");
  view.querySelector(".decision").textContent = text[action] + end;
  const cards = view.querySelector(".workers");
  cards.replaceChildren();
  for (const [task, [state, info]] of Object.entries(states)) {
    const box = document.createElement("div");
    const label = document.createElement("strong");
    const line = document.createElement("span");
    label.textContent = task;
    line.textContent = {READY:"Ready · " + info, SEND:"Send " + info,
                        RECEIVE:"Receive " + info, DONE:"Returned " + info}[state];
    box.className = state.toLowerCase();
    if (task === who) box.classList.add("acted");
    box.append(label, line);
    cards.append(box);
  }
  const cells = view.querySelectorAll("dd");
  cells[0].textContent = ready.join(" → ") || "Empty";
  cells[1].textContent = blocked;
}

for (const view of document.querySelectorAll(".machine")) {
  const data = JSON.parse(view.querySelector("script").textContent);
  if (view.classList.contains("image-lab")) {
    let state = 0, id = 0;
    const [home, call] = view.querySelectorAll(".transport button");
    const nav = view.querySelector(".milestones");
    const fields = view.querySelector("dl");
    const names = {pair: ["car", "cdr"], frame: ["parent"], closure: ["code", "environment"]};
    function draw() {
      const rows = data[state];
      const [name, kind, ...values] = rows[id];
      view.querySelector("output").textContent = name + " · " + kind;
      nav.replaceChildren();
      fields.replaceChildren();
      function button(box, target, label, current) {
        const b = document.createElement("button");
        b.textContent = label;
        b.onclick = () => { id = target; draw(); };
        if (current !== undefined) b.setAttribute("aria-pressed", String(current));
        box.append(b);
      }
      rows.forEach(([ref, type], i) => button(nav, i, ref + " " + type, i === id));
      values.forEach((value, i) => {
        const dt = document.createElement("dt"), dd = document.createElement("dd");
        dt.textContent = names[kind][i] || "slot " + (i-1);
        if (value.startsWith("@")) button(dd, Number(value.slice(1)), "Follow " + value);
        else dd.textContent = value;
        dd.classList.toggle("changed", value !== data[0][id][i+2]);
        fields.append(dt, dd);
      });
      call.textContent = state ? "Rewind" : "Call writer (+2)";
    }
    home.onclick = () => { id = 0; draw(); };
    call.onclick = () => { state = 1-state; draw(); };
    draw();
    view.hidden = false;
  } else if (view.classList.contains("macro-lab")) {
    const [tmp, bonus] = view.querySelectorAll("select");
    const labels = {"raw":"Raw template", "fresh":"Fresh temporary",
      "global-credit":"Global function", "sealed":"Syntactic closure", "hygiene":"syntax-rules"};
    const policies = view.querySelector(".policies");
    let selected = "raw";
    function update() {
      const run = data[tmp.value + "/" + bonus.value];
      for (const button of policies.children) {
        button.setAttribute("aria-pressed", String(button.value === selected));
        button.querySelector("strong").textContent = run[button.value][0];
      }
      const [answer, form] = run[selected];
      const local = selected === "raw" || selected === "fresh";
      const input = selected === "raw" ? 39 : Number(tmp.value);
      const add = local ? Number(bonus.value) : 1;
      view.querySelector("output").textContent = "Result " + answer;
      view.querySelector("pre").textContent = form;
      const cells = view.querySelectorAll("dd");
      cells[0].textContent = selected === "raw" ? "Introduced TMP" : "Caller’s TMP";
      cells[1].textContent = local ? "Caller’s CREDIT" :
        selected === "global-credit" ? "Global CREDIT" : "Definition’s CREDIT";
      cells[2].textContent = "39 + " + input + (add < 0 ? " − 1" : " + " + add) + " = " + answer;
    }
    for (const [key, label] of Object.entries(labels)) {
      const button = document.createElement("button");
      button.value = key;
      button.textContent = label;
      button.append(document.createElement("strong"));
      button.onclick = () => {selected = key; update();};
      policies.append(button);
    }
    tmp.onchange = bonus.onchange = update;
    update();
    view.hidden = false;
  } else if (view.classList.contains("dispatch-lab")) {
    const terms = {
      START: ["Start", "The tree and the saved function are ready."],
      FIRST: ["First walk", "Seven calls fill four entries. The two products share one."],
      AGAIN: ["Repeat", "All seven calls use cached methods."],
      INSTALL: ["Install", "Add the folding method. All entries for this generic are cleared."],
      CHANGED: ["Walk again", "Folding calls the tidy method, then multiplies 2 by 3."],
      REMOVE: ["Remove", "Remove the folding method. The cache is empty again."],
      RESTORED: ["Final walk", "The original method order and answer are back."]
    };
    const jumps = view.querySelector(".milestones");
    const chain = view.querySelector("ol");
    const show = replay(view, data, i => {
      const [name, hits, misses, size, methods, answer] = data[i];
      view.querySelector(".reason").textContent = terms[name][1];
      view.querySelectorAll(".counts strong").forEach((cell, j) => {
        cell.textContent = [hits, misses, size][j];
      });
      chain.replaceChildren();
      for (const method of methods) {
        const row = document.createElement("li");
        row.textContent = "(" + method + ")";
        if (i && !data[i-1][4].includes(method)) row.className = "added";
        chain.append(row);
      }
      view.querySelector("dd").textContent = answer === "NIL" ? "No walk this step" : answer;
      for (const button of jumps.children)
        button.setAttribute("aria-pressed", String(Number(button.value) === i));
    });
    data.forEach(([name], i) => {
      if (!i) return;
      const button = document.createElement("button");
      button.value = i;
      button.textContent = terms[name][0];
      button.onclick = () => show(i);
      jumps.append(button);
    });
    show(0);
  } else if (view.classList.contains("debugger-lab")) {
    const commands = view.querySelectorAll(".milestones button");
    const repeat = view.querySelector(".repeat");
    function show(index) {
      const resumed = index >= 4;
      view.querySelector("output").textContent = resumed ? "Returned" : "Paused";
      view.querySelector(".stop").textContent = data[0];
      view.querySelector("pre").textContent = "debug> " + commands[index-1].textContent +
        "\n" + data[index] + (resumed ? "\ncl> " : "");
      commands.forEach((btn, i) => {
        btn.disabled = resumed;
        btn.setAttribute("aria-pressed", String(index === i+1));
      });
      repeat.disabled = !resumed;
    }
    commands.forEach((btn, i) => btn.onclick = () => show(i+1));
    repeat.onclick = () => show(3);
    show(3);
    view.hidden = false;
  } else if (view.classList.contains("task-lab")) {
    const input = view.querySelector("select");
    const reset = () => replay(view, data[input.value], (i, frames) => taskTurn(view, i, frames));
    input.onchange = reset;
    reset();
  } else if (view.classList.contains("control-lab")) {
    const cells = view.querySelectorAll("dd");
    const markers = view.querySelector(".milestones");
    const display = replay(view, data, i => {
      const row = data[i];
      view.querySelector(".instruction").textContent =
        row[1] + (row[7] === "-" ? "" : " · " + row[7]);
      cells.forEach((cell, j) => {
        cell.textContent = row[j+2] || "—";
        cell.classList.toggle("changed", i > 0 && row[j+2] !== data[i-1][j+2]);
      });
      for (const button of markers.children)
        button.setAttribute("aria-pressed", String(Number(button.value) === i));
    });
    data.forEach((row, i) => {
      if (row[7] === "-" || row[7] === "Done") return;
      const button = document.createElement("button");
      button.textContent = row[7] + " · " + i;
      button.value = i;
      button.setAttribute("aria-pressed", "false");
      button.onclick = () => display(i);
      markers.append(button);
    });
  } else if (view.classList.contains("tail-lab")) {
    const kind = view.querySelector("select");
    const reset = () => replay(view, data[kind.value], (i, frames) => descent(view, i, frames));
    kind.onchange = reset;
    reset();
  } else if (view.classList.contains("heap-lab")) {
    const [policy, root] = view.querySelectorAll("select");
    const reset = () => replay(view, data[policy.value + root.value],
                               (i, frames) => heapEvent(view, i, frames));
    policy.onchange = root.onchange = reset;
    reset();
  } else {
    const cells = view.querySelectorAll("dd");
    replay(view, data, (i, frames) => {
      view.querySelector(".instruction").textContent = frames[i][0] + "   " + frames[i][1];
      cells.forEach((cell, k) => {
        cell.textContent = frames[i][k + 2];
        cell.classList.toggle("changed", i > 0 && frames[i][k + 2] !== frames[i-1][k + 2]);
      });
    });
  }
}
