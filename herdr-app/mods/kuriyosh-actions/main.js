import { View, div } from "gpui-kit";
import { closeOverlay, focused, layout, openOverlay, panes, props, run, setShared, shared } from "herdr";

function cyclePane(step) {
  const current = focused();
  if (!current?.pane) return;
  const list = panes().filter(p => p.tab === current.tab);
  const at = list.findIndex(p => p.pane === current.pane);
  if (at < 0 || list.length < 2) return;
  run("pane.focus", { pane: list[(at + step + list.length) % list.length].pane });
}

function find(node, id) {
  if (node.id === id) return node;
  for (const child of node.children ?? []) {
    const found = find(child, id);
    if (found) return found;
  }
}

function toggleChanges() {
  const panel = find(layout(), "panel");
  const body = panel && find(panel, "panel-body");
  if (!body?.children?.some(child => child.id === "changes")) return;
  if (!panel.hidden && body.active === "changes") {
    run("layout.hide", { id: "panel" });
    return;
  }
  const enabled = shared("workspace.panels") ?? ["files", "changes"];
  if (!enabled.includes("changes")) setShared("workspace.panels", [...enabled, "changes"]);
  run("layout.select", { stack: "panel-body", child: "changes" });
  run("layout.show", { id: "panel" });
}

export default class Action extends View {
  init() {
    // 非表示の mod にキーコマンドは届かず、mod.open には名前しか渡せない。
    const overlay = props()?.overlay;
    if (!overlay) return;
    closeOverlay(overlay);
    switch (overlay.replace(/^mod-/, "")) {
      case "kuriyosh-pane-next": return cyclePane(1);
      case "kuriyosh-pane-prev": return cyclePane(-1);
      case "kuriyosh-toggle-changes": return toggleChanges();
      case "kuriyosh-new-worktree": {
        const space = focused()?.space;
        if (space) openOverlay({ mod: "worktree", kind: "dialog", width: 640, props: { space, action: "new" } });
      }
    }
  }

  render() {
    return div();
  }
}
