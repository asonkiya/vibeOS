// VS Code as a bus surface: what's open and how healthy it is, and actions
// that work by pressing VS Code's own buttons (no key bindings needed).
const click = label => {
  const a = [...document.querySelectorAll(".activitybar .action-item a, .activitybar .action-label")]
    .find(a => (a.getAttribute("aria-label") || "").startsWith(label));
  if (!a) throw new Error(`no "${label}" button`);
  a.dispatchEvent(new MouseEvent("mousedown", { bubbles: true }));
  a.click();
};
const text = sel => (document.querySelector(sel)?.getAttribute("aria-label") || "").trim();

vibeos.adapter({
  kind: "editor",
  actions: {
    explorer: () => click("Explorer"),
    search: () => click("Search"),
    git: () => click("Source Control"),
    extensions: () => click("Extensions"),
    palette() {
      // The title bar's command center opens the command palette.
      const c = document.querySelector(".command-center .search-label, .command-center-center");
      if (!c) throw new Error("no command center");
      c.click();
    },
  },
  record: () => ({
    file: document.querySelector(".tabs-container .tab.active")?.getAttribute("aria-label") || null,
    tabs: [...document.querySelectorAll(".tabs-container .tab")].map(t => t.getAttribute("aria-label")),
    problems: text("#status\\.problems"),
    branch: text("#status\\.scm\\.0") || null,
  }),
});
