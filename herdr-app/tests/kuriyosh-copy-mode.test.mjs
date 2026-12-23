import assert from "node:assert/strict";
import { registerHooks } from "node:module";
import test from "node:test";

const stubs = {
  "gpui-kit": `
    export class View {}
    export const div = () => ({
      id() { return this }, size() { return this }, track_focus() { return this },
      on_key_down(handler) { return handler }
    });`,
  herdr: `
    export const host = {};
    export const props = () => ({overlay: "test"});
    export const focused = () => host.focus;
    export const terminals = () => [host.term];
    export const panes = () => [host.pane];
    export const terminalRows = (...args) => host.read(...args);
    export const run = (...args) => host.run(...args);
    export const nextCommand = () => new Promise(resolve => host.deliver = resolve);
    export const closeOverlay = () => host.run("close");`,
};
const hooks = registerHooks({
  resolve(name, context, next) {
    if (!Object.hasOwn(stubs, name)) return next(name, context);
    return { shortCircuit: true, url: `data:text/javascript,${encodeURIComponent(stubs[name])}` };
  },
});
const { host } = await import("herdr");
const { default: CopyMode } = await import("../mods/kuriyosh-copy-mode/main.js");
hooks.deregister();

const point = (row, col) => ({ row, col });
const selection = (at, to = at, mode = "cell") => ["terminal.select", { terminal: "t1", at, to, mode }];
const tick = () => new Promise(resolve => setImmediate(resolve));

function open(lines, cursor, { cols = 40, total = 1300, offset = total - 10, alt = false } = {}) {
  const events = [];
  host.term = { address: "t1", state: "live", cols, rows: 10 };
  host.focus = { pane: "p1", terminal: "t1" };
  const scroll = alt ? null : { offset, len: 10, total, from_bottom: total - 10 - offset };
  host.pane = { ...host.focus, scroll };
  host.read = (terminal, from, count) => {
    assert.equal(terminal, "t1");
    assert.ok(from >= 0 && count <= 128 && from + count <= total);
    const rows = Array.from({ length: count }, (_, index) => {
      const line = lines[from + index] ?? "";
      const cells = Array.from(line.text ?? line, text => ({ text, wide: /[日本語猫]/.test(text) }));
      while (cells.length < cols) cells.push({ text: "", wide: false });
      return { cells, wrapped: !!line.wrapped };
    });
    return { total, rows };
  };
  host.run = (command, args) => {
    if (command.startsWith("kuriyosh-copy-mode.")) {
      queueMicrotask(() => host.deliver(command.split(".")[1]));
      return;
    }
    events.push([command, args]);
    if (command === "terminal.select") {
      const start = args.at === "cursor" ? cursor : args.at;
      queueMicrotask(() => { host.focus.selection = { start, end: args.to ?? start }; });
    }
    if (command === "terminal.copy") host.copied = host.focus.selection;
  };
  const view = new CopyMode();
  const cx = { spawn: task => task(), focus_handle: () => ({ focus() {} }), stop_propagation() {} };
  view.init({}, cx);
  const press = view.render();
  const send = async (...keys) => {
    events.length = 0;
    for (const key of keys) {
      const event = typeof key === "string" ? { key } : key;
      press({ modifiers: {}, ...event }, cx);
    }
    await tick();
    return events;
  };
  return { view, events, send };
}

test("e commits only the final cell, even when repeated in scrollback", async () => {
  const { send, events } = open({ 509: "alpha.beta gamma" }, point(1299, 0), { offset: 500 });
  assert.deepEqual(events[0][1].at, point(509, 0));
  for (const col of [4, 5, 9, 15]) assert.deepEqual(await send("e"), [selection(point(509, col))]);
  assert.deepEqual(await send("e"), []);
  assert.deepEqual(await send("B"), [selection(point(509, 11))]);
  assert.deepEqual(await send("b"), [selection(point(509, 6))]);
  assert.deepEqual(await send("W"), [selection(point(509, 11))]);
});

test("rapid v e Enter copies the committed range before cleanup", async () => {
  const start = point(1295, 0), end = point(1295, 4);
  const { send, view } = open({ 1295: "hello world" }, start);
  const events = await send("v", "e", { key: "enter", key_char: "\r" });
  assert.deepEqual(events.slice(0, 2), [selection(start), selection(start, end)]);
  assert.deepEqual(host.copied, { start, end });
  await view.close();
  assert.deepEqual(events.slice(2).map(([name]) => name), ["terminal.copy", "terminal.clear_selection", "close"]);
});

test("wide cells, soft wraps and live repaints use native column coordinates", async () => {
  const lines = { 2: { text: "日本語ab", wrapped: true }, 3: "猫xyz hi", 4: "word" };
  const { send } = open(lines, point(2, 0), { total: 10, cols: 8, alt: true });
  assert.deepEqual(await send("l"), [selection(point(2, 2))]);
  assert.deepEqual(await send("e"), [selection(point(3, 4))]);
  assert.deepEqual(await send("b"), [selection(point(2, 0))]);
  assert.deepEqual(await send("w"), [selection(point(3, 6))]);
  lines[3] = "猫xyz a";
  assert.deepEqual(await send("e"), [selection(point(4, 3))]);
  assert.deepEqual(await send("q"), [["terminal.clear_selection", { terminal: "t1" }], ["close", undefined]]);
});

test("line mode preserves its anchor across blank rows and backwards jumps", async () => {
  const at = point(1298, 2);
  const { send } = open({ 1296: "one", 1298: "two" }, at);
  await send({ key: "v", modifiers: { shift: true } });
  assert.deepEqual(await send("b"), [selection(at, point(1298, 0), "line")]);
  assert.deepEqual(await send("b"), [selection(at, point(1296, 0), "line")]);
});

test("text objects use inclusive native endpoints", async () => {
  const cases = [
    ["au", "猫 (https://example.org/a(b)).", 0, 4, 27],
    ["aa", "  pi --session abcd1234", 0, 2, 22],
    ["i{", "a{b{cd}e}", 4, 4, 5],
    ["a{", "a{b{cd}e}", 2, 1, 8],
    ["il", "  abc  ", 1, 2, 4],
    ["al", "  abc  ", 1, 0, 39],
  ];
  for (const [key, line, col, start, end] of cases) {
    const { send } = open({ 3: line }, point(3, col), { total: 10 });
    await send("v");
    assert.deepEqual(await send(...key), [selection(point(3, start), point(3, end))], key);
  }
  const { send } = open(["root", "  one", "", "  two", "    nested", "end"], point(2, 0), { total: 10 });
  await send("v");
  assert.deepEqual(await send("i", "i"), [selection(point(1, 0), point(4, 39))]);
});

test("word search crosses read batches and restores the initial scroll offset on exit", async () => {
  const { send } = open({ 710: "next" }, point(1299, 0), { offset: 500 });
  assert.deepEqual(await send("e"), [selection(point(710, 3))]);
  host.pane.scroll = { ...host.pane.scroll, offset: 701, from_bottom: 589 };
  assert.deepEqual(await send("escape"), [
    ["terminal.clear_selection", { terminal: "t1" }],
    ["terminal.scroll", { terminal: "t1", lines: -201 }],
    ["close", undefined],
  ]);
});

test("external dismissal and focus loss leave the current scroll position alone", async () => {
  for (const externalClose of [true, false]) {
    const { view, send, events } = open({}, point(1290, 0));
    await send("v");
    events.length = 0;
    host.pane.scroll = { ...host.pane.scroll, offset: 1200, from_bottom: 90 };
    if (externalClose) await view.close();
    else {
      host.focus.pane = "p2";
      await send("y");
    }
    assert.deepEqual(events.filter(([name]) => name.startsWith("terminal.")), [
      ["terminal.clear_selection", { terminal: "t1" }],
    ]);
  }
});

test("an unreadable view does not change selection; resize cancels instead of copying", async () => {
  const { send } = open({}, point(1290, 2));
  await send("space");
  host.read = () => null;
  assert.deepEqual(await send("e"), []);
  host.term.cols++;
  assert.deepEqual((await send("y")).map(([name]) => name), ["terminal.clear_selection", "close"]);
});
