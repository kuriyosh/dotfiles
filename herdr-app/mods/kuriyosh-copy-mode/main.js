import { div, View } from "gpui-kit";
import { closeOverlay, focused, nextCommand, panes, props, run, terminalRows, terminals } from "herdr";

const reach = 1000;
const clamp = (n, low, high) => Math.max(low, Math.min(high, n));
const compare = (a, b) => a.row - b.row || a.col - b.col;
const blank = cell => !cell.text.trim();
const url = /\b(?:https?:\/\/|www\.(?=[\w-]+\.))[\w-]+(?:\.[\w-]+)*(?::\d+)?(?:[/?#][^\s<>"'`\[\]{}]*)?/gi;
const resume = /\b(?:(?:claude|omp)\s+--resume\s+|pi\s+--session\s+|agy\s+--conversation=|opencode\s+-s\s+|codex\s+resume\s+)(?!-)(?:[\w./~-]{8,}|"[\w./~-]{8,}"|'[\w./~-]{8,}'|<[\w./~-]{8,}>)(?=\s|$)/g;

function wordClass(cell, big) {
  if (!cell || blank(cell)) return 0;
  const punctuation = /^[\x21-\x7e]$/.test(cell.text) && !/\w/.test(cell.text);
  return !big && punctuation ? 2 : 1;
}

// 同じ座標でも再描画で内容が変わるため、読み取り結果の寿命はキー入力 1 回分に限る。
class Screen {
  constructor(grid, cursor) {
    this.grid = grid;
    this.cursor = cursor;
    this.min = Math.max(0, cursor.row - reach);
    this.max = Math.min(grid.total - 1, cursor.row + reach);
  }

  row(index) {
    if (index < this.min || index > this.max || this.failed) return;
    const base = index - index % 16;
    if (base !== this.base) {
      const page = terminalRows(this.grid.terminal, base, Math.min(16, this.grid.total - base));
      if (page?.total !== this.grid.total) {
        this.failed = true;
        return;
      }
      this.base = base;
      this.page = page.rows;
    }
    const row = this.page[index - base];
    if (!row) this.failed = true;
    return row;
  }

  cells(row) {
    const raw = this.row(row)?.cells ?? [];
    const last = raw.findLastIndex(cell => cell.text !== "");
    const cells = [];
    let col = 0;
    for (let i = 0; i <= last; i++) {
      const { text, wide } = raw[i];
      cells.push({ at: { row, col }, text: text || " ", wide });
      col += wide ? 2 : 1;
    }
    return cells;
  }

  *lines(step = 1) {
    let row = this.cursor.row;
    while (this.row(row)) {
      let top = row, bottom = row;
      while (this.row(top - 1)?.wrapped) top--;
      while (bottom < this.max && this.row(bottom)?.wrapped) bottom++;
      const cells = [];
      for (let i = top; i <= bottom; i++) cells.push(...this.cells(i));
      yield { top, bottom, cells };
      row = step > 0 ? bottom + 1 : top - 1;
    }
  }

  word(key) {
    const action = key.toLowerCase();
    const big = key !== action;
    const backwards = action === "b";
    const step = backwards ? -1 : 1;
    for (const { cells } of this.lines(step)) {
      for (let i = backwards ? cells.length - 1 : 0; cells[i]; i += step) {
        const cell = cells[i];
        if (compare(cell.at, this.cursor) * step <= 0) continue;
        if (cell.wide && cell.at.row === this.cursor.row && cell.at.col + 1 === this.cursor.col) continue;
        const kind = wordClass(cell, big);
        const neighbor = cells[i + (action === "e" ? 1 : -1)];
        if (kind && kind !== wordClass(neighbor, big)) return cell.at;
      }
    }
  }

  move(key) {
    const { row, col } = this.cursor;
    const { cols, total, height } = this.grid;
    const vertical = amount => ({ row: clamp(row + amount, 0, total - 1), col });
    switch (key) {
      case "j": return vertical(1);
      case "k": return vertical(-1);
      case "g": return vertical(-row);
      case "G": return vertical(total);
      case "ctrl-u": case "ctrl-d": return vertical((key === "ctrl-u" ? -1 : 1) * Math.max(1, Math.floor(height / 2)));
      case "ctrl-b": case "ctrl-f": return vertical((key === "ctrl-b" ? -1 : 1) * Math.max(1, height - 2));
      case "h": case "l": {
        let next = col + (key === "h" ? -1 : 1);
        // 幅 2 の文字の後半には独立したセルがない。
        if (this.cells(row).some(c => c.wide && c.at.col + 1 === next)) next += key === "h" ? -1 : 1;
        return { row, col: next >= cols ? col : Math.max(0, next) };
      }
      case "0": return { row, col: 0 };
      case "^": return this.cells(row).find(c => !blank(c))?.at ?? { row, col: 0 };
      case "$": return this.cells(row).at(-1)?.at ?? { row, col: 0 };
      case "{": case "}": {
        const step = key === "{" ? -1 : 1;
        for (let i = row + step; this.row(i); i += step) {
          if (this.cells(i).every(blank)) return { row: i, col: 0 };
        }
        break;
      }
      case "w": case "W": case "b": case "B": case "e": case "E": return this.word(key);
    }
  }

  whole(top, bottom) {
    return [{ row: top, col: 0 }, { row: bottom, col: this.grid.cols - 1 }];
  }

  indentation() {
    let level, first, last;
    for (const { cells, bottom } of this.lines()) {
      const depth = cells.findIndex(c => !blank(c));
      if (depth >= 0) {
        level ??= depth;
        if (depth < level) break;
      }
      last = bottom;
    }
    if (level == null) return;
    for (const { cells, top } of this.lines(-1)) {
      const depth = cells.findIndex(c => !blank(c));
      if (depth >= 0 && depth < level) break;
      first = top;
    }
    return first == null ? null : this.whole(first, last);
  }

  braces(inner) {
    const stack = [];
    let previous, next;
    for (let row = this.min; this.row(row); row++) {
      for (const cell of this.cells(row)) {
        const open = stack.at(-1);
        if (open && !open.inside) open.inside = cell.at;
        if (cell.text === "{") stack.push({ at: cell.at });
        if (cell.text === "}" && open) {
          stack.pop();
          const pair = inner ? [open.inside, previous] : [open.at, cell.at];
          if (compare(cell.at, this.cursor) >= 0) {
            if (compare(open.at, this.cursor) <= 0) return pair;
            if (!next || compare(open.at, next.start) < 0) next = { start: open.at, pair };
          }
        }
        previous = cell.at;
      }
    }
    return next?.pair;
  }

  object(key) {
    if (key === "ii") return this.indentation();
    if (key === "i{" || key === "a{") return this.braces(key === "i{");
    for (const { top, bottom, cells } of this.lines()) {
      if (key === "al") return this.whole(top, bottom);
      if (key === "il") {
        const content = cells.filter(c => !blank(c));
        if (content.length) return [content[0].at, content.at(-1).at];
        return;
      }
      const line = cells.map(c => c.text).join("");
      for (const match of line.matchAll(key === "aa" ? resume : url)) {
        let value = match[0];
        if (key === "au") {
          value = value.replace(/[.,;:!?]+$/, "");
          while (value.endsWith(")") && value.split(")").length > value.split("(").length) value = value.slice(0, -1);
        }
        // 正規表現の位置は UTF-16 単位で、端末の列番号とは一致しない。
        let offset = 0, start;
        for (const { at, text } of cells) {
          if (offset === match.index) start = at;
          offset += text.length;
          if (offset >= match.index + value.length) {
            if (start && compare(at, this.cursor) >= 0) return [start, at];
            break;
          }
        }
      }
    }
  }
}

const aliases = { left: "h", right: "l", up: "k", down: "j", home: "0", end: "$", pageup: "ctrl-b", pagedown: "ctrl-f" };
const shifted = { "4": "$", "6": "^", "[": "{", "]": "}" };
let serial = 0;

function binding({ key, key_char, modifiers }) {
  if (modifiers.alt || modifiers.platform) return;
  if (modifiers.control) return `ctrl-${key}`;
  // macOS の Enter は key_char が改行になる。
  if (key === "enter" || key === "escape" || key === "space") return key;
  if (Object.hasOwn(aliases, key)) return aliases[key];
  const char = key_char || key;
  return modifiers.shift ? shifted[char] ?? char.toUpperCase() : char;
}

function activeGrid() {
  const focus = focused();
  if (!focus?.pane || !focus.terminal || focus.shown) return;
  const term = terminals().find(t => t.address === focus.terminal && t.state === "live");
  const pane = panes().find(p => p.pane === focus.pane && p.terminal === focus.terminal);
  if (!pane || !term?.cols || !(pane.scroll?.len ?? term.rows)) return;
  const { scroll } = pane;
  return {
    terminal: focus.terminal, pane: focus.pane, selection: focus.selection, cols: term.cols,
    height: scroll?.len ?? term.rows, total: scroll?.total ?? term.rows, scroll,
  };
}

export default class CopyMode extends View {
  init(_, cx) {
    this.overlay = props()?.overlay;
    if (!this.overlay) return;
    const grid = activeGrid();
    if (!grid) return closeOverlay(this.overlay);
    this.entry = grid;
    this.handle = cx.focus_handle();
    this.handle.focus();
    this.keys = [];
    this.signal = `ready-${++serial}`;
    cx.spawn(async () => {
      while (!this.closed) {
        if (await nextCommand() !== this.signal || this.closed) continue;
        this.waiting = false;
        this.drain();
      }
    });
    const at = grid.scroll?.from_bottom ? { row: grid.scroll.offset + grid.height - 1, col: 0 } : "cursor";
    this.select({ at });
  }

  select(range) {
    this.waiting = true;
    run("terminal.select", { terminal: this.entry.terminal, ...range });
    // run は非同期。直後に届いた y が一つ前の選択をコピーしないよう同じキューで待つ。
    run(`kuriyosh-copy-mode.${this.signal}`);
  }

  drain() {
    while (!this.waiting && !this.closed && this.keys.length) {
      const grid = activeGrid();
      const entry = this.entry;
      if (!grid?.selection || grid.terminal !== entry.terminal || grid.pane !== entry.pane ||
          grid.cols !== entry.cols || grid.height !== entry.height || !!grid.scroll !== !!entry.scroll) {
        return this.exit();
      }
      this.cursor ??= grid.selection.end;
      this.apply(this.keys.shift(), grid);
    }
  }

  apply(key, grid) {
    if (["escape", "q", "y", "enter", "/"].includes(key)) return this.exit(key, grid.scroll);
    const screen = new Screen(grid, this.cursor);
    const prefix = this.prefix;
    this.prefix = null;
    if (this.anchor && (key === "i" || key === "a") && !prefix) {
      this.prefix = key;
      return;
    }
    if (prefix && ["al", "il", "aa", "au", "ii", "i{", "a{"].includes(prefix + key)) {
      const pair = screen.object(prefix + key);
      if (!pair || screen.failed || compare(pair[0], pair[1]) > 0) return;
      [this.anchor, this.cursor] = pair;
      this.line = false;
    } else if (key === "v" || key === "V" || key === "space" || key === " ") {
      this.anchor = this.cursor;
      this.line = key === "V";
    } else {
      const next = screen.move(key);
      if (!next || screen.failed || !compare(next, this.cursor)) return;
      if (grid.scroll && ["ctrl-u", "ctrl-d", "ctrl-b", "ctrl-f"].includes(key)) {
        run("terminal.scroll", { terminal: grid.terminal, lines: next.row - this.cursor.row });
      }
      this.cursor = next;
    }
    this.select({ at: this.anchor ?? this.cursor, to: this.cursor, mode: this.line ? "line" : "cell" });
  }

  exit(key, scroll) {
    if (this.anchor && (key === "y" || key === "enter")) run("terminal.copy");
    this.cleanup(scroll);
    closeOverlay(this.overlay);
    if (key === "/") run("terminal.search");
  }

  cleanup(current) {
    if (this.closed || !this.entry) return;
    this.closed = true;
    const { terminal, scroll } = this.entry;
    run("terminal.clear_selection", { terminal });
    // 別ペインのスクロールでもポップアップが閉じるため、明示的な終了時だけ位置を戻す。
    if (current && scroll && current.from_bottom !== scroll.from_bottom) {
      run("terminal.scroll", { terminal, lines: current.from_bottom - scroll.from_bottom });
    }
  }

  async close() {
    this.cleanup();
  }

  render() {
    const root = div().id("kuriyosh-copy-mode").size(0);
    if (!this.handle) return root;
    return root.track_focus(this.handle).on_key_down((event, cx) => {
      cx.stop_propagation();
      const key = binding(event);
      if (key && !this.closed) {
        this.keys.push(key);
        this.drain();
      }
    });
  }
}
