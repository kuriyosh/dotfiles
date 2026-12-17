import { h_flex, ScrollHandle, v_flex } from "gpui-base";
import { div } from "gpui-kit";
import { checking, focused, nextCommand, panes, run } from "herdr";
import SheetSide from "sheet-side/main.js";
import { SpaceList } from "sheet-side/spaces.js";

const statusLabels = { blocked: "Needs you", done: "Done", working: "Working", idle: "Idle" };
const statusColor = (t, status) => t[status] ?? t.border;

function tabLeads() {
  // 標準のタブバーと同じく、分割時は先頭のエージェントを代表にする。
  const leads = new Map();
  for (const pane of panes()) {
    const first = leads.get(pane.tab);
    if (!first || (!first.program?.agent && pane.program?.agent)) leads.set(pane.tab, pane);
  }
  return leads;
}

function tabLabel(tab, lead) {
  const program = lead?.program;
  if (tab.named && tab.name !== program?.name) return tab.name;
  if (program?.agent) {
    const title = (lead.title ?? "").replace(/^[^\p{L}\p{N}\p{Ps}\p{Pi}~/]+/u, "").replace(/^\[ [!.] \] /, "").trim();
    if (title && title !== lead.terminal && title.toLowerCase() !== program.key
      && !/^[~/]|^[A-Za-z]:\\|@/.test(title)) return title;
  }
  return program?.name ?? lead?.title ?? "Terminal";
}

function tabRow(t, tab, lead) {
  const label = tabLabel(tab, lead);
  return h_flex().h(22).flex_none().items_center().gap(8).pr(10).text_size(12)
    .child(div().w(22).flex_none().text_right().text_color(t.dim).child(String(tab.index)))
    .child(div().flex_1().min_w(0).truncate().text_color(tab.active ? t.foreground : t.muted)
      .tooltip(label).child(label))
    .when(Boolean(tab.status), el => el.child(div().size(6).flex_none().rounded_full().bg(statusColor(t, tab.status))));
}

class FocusableSpaces extends SpaceList {
  row(item, t, _fill, ...args) {
    const { status } = item.w;
    const color = statusColor(t, status);
    const row = super.row(item, t, color, ...args)
      .tooltip(statusLabels[status] ?? "No agent");
    // worktree 行は四角の代わりにブランチアイコンが出るため、インデントに状態を置く。
    if (item.tree) row.child(div().absolute().left(11).top(9.5).size(9).rounded(3).bg(color));
    // スクロールとキーボード移動の単位を Space に揃えるため、タブは行の内側にまとめる。
    const group = v_flex().flex_none().rounded(7).child(row)
      .child(v_flex().ml(item.tree ? 37 : 15).my(3).border_l(1).border_color(t.border)
        .children(item.w.tabs.map(tab => tabRow(t, tab, this.leads.get(tab.id)))));
    this.items.set(item.w.id, group);
    return group;
  }

  compact(item, t) {
    const row = super.compact(item, t, statusColor(t, item.w.status));
    this.items.set(item.w.id, row);
    return row;
  }

  rows(t, collapsed, ...args) {
    // spaces() には折りたたんだマシンも含まれ、worktree の表示順とも一致しない。
    this.items = new Map();
    this.leads = collapsed ? null : tabLeads();
    const rows = super.rows(t, collapsed, ...args);
    this.leads = null;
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
