import { ScrollHandle } from "gpui-base";
import { div } from "gpui-kit";
import { checking, focused, nextCommand, run } from "herdr";
import SheetSide from "sheet-side/main.js";
import { SpaceList } from "sheet-side/spaces.js";

const statusLabels = { blocked: "Needs you", done: "Done", working: "Working", idle: "Idle" };
const statusColor = (t, status) => t[status] ?? t.border;

class FocusableSpaces extends SpaceList {
  row(item, t, _fill, ...args) {
    const { status } = item.w;
    const color = statusColor(t, status);
    const row = super.row(item, t, color, ...args)
      .tooltip(statusLabels[status] ?? "No agent");
    // worktree 行は四角の代わりにブランチアイコンが出るため、インデントに状態を置く。
    if (item.tree) row.child(div().absolute().left(11).top(9.5).size(9).rounded(3).bg(color));
    this.items.set(item.w.id, row);
    return row;
  }

  compact(item, t) {
    const row = super.compact(item, t, statusColor(t, item.w.status));
    this.items.set(item.w.id, row);
    return row;
  }

  rows(t, ...args) {
    // spaces() には折りたたんだマシンも含まれ、worktree の表示順とも一致しない。
    this.items = new Map();
    const rows = super.rows(t, ...args);
    this.visible = [...this.items.keys()];
    if (this.navigating && this.visible.length) {
      if (!this.items.has(this.cursor)) this.cursor = this.visible[0];
      // スクロール位置はマシン見出しなども含めた行番号で指定する。
      const index = rows.indexOf(this.items.get(this.cursor));
      if (index >= 0) {
        this.activeAt = index;
        rows[index] = rows[index].border_1().border_color(t.accent);
      }
    }
    this.items.clear();
    return rows;
  }
}

export default class KuriyoshSpaces extends SheetSide {
  init(_props, cx) {
    this.part = "spaces";
    this.spaces = new FocusableSpaces(cx, !checking());
    this.scroll = ScrollHandle.new();
    this.handle = cx.focus_handle();
    if (checking()) return;
    cx.spawn(async cx => {
      for (;;) {
        if (await nextCommand() !== "focus") continue;
        this.spaces.cursor = focused()?.space;
        this.revealedAt = -1;
        this.handle.focus();
        cx.notify();
      }
    });
  }

  navigate({ key, modifiers }, cx) {
    if (modifiers.platform || modifiers.alt || modifiers.shift) return;
    const action = modifiers.control ? `ctrl-${key}` : key;
    const { cursor, visible } = this.spaces;
    if (action === "enter" || action === "escape") {
      const current = focused();
      if (action === "enter" && visible.includes(cursor) && cursor !== current?.space) {
        run("space.select", { id: cursor });
      } else if (current?.pane) {
        // 同じ Space を選び直してもキーボードフォーカスはペインに戻らない。
        run("pane.focus", { pane: current.pane });
      } else {
        run("pane.go", { direction: "right" });
      }
    } else {
      const step = { j: 1, down: 1, "ctrl-n": 1, k: -1, up: -1, "ctrl-p": -1 }[action];
      if (!step || !visible.length) return;
      const at = visible.indexOf(cursor);
      this.spaces.cursor = visible[(at + step + visible.length) % visible.length];
    }
    cx.stop_propagation();
    cx.notify();
  }

  render() {
    this.spaces.navigating = this.handle.is_focused();
    return super.render().track_focus(this.handle)
      .on_key_down((event, cx) => this.navigate(event, cx));
  }
}
