// WhatsApp Web as a "chat" surface: read the open chat, list and open chats,
// draft a reply (never sent). Each message carries "[time, date] Name: " in
// data-pre-plain-text. Selectors unverified until signed in; check with
// `vibe eval web.whatsapp.com '...'`.
const pre = m => m.querySelector("[data-pre-plain-text]")?.getAttribute("data-pre-plain-text") || "";
vibeos.chat({
  // One row per message. Nothing marks the owner's own messages (they carry
  // their name like anyone's), but they sit on the right: "me".
  messages: '#main [role="row"]',
  author: m => {
    const b = m.querySelector(".copyable-text")?.getBoundingClientRect(), r = m.getBoundingClientRect();
    if (b && b.width && b.left - r.left > r.right - b.right) return "me";
    return pre(m).replace(/^\[[^\]]*\]\s*/, "").replace(/:\s*$/, "");
  },
  text: m => [...m.querySelectorAll("span.selectable-text")].map(s => s.innerText).join(" "),
  time: m => pre(m).match(/^\[([^,\]]+)/)?.[1] || "",
  chats: '#pane-side [role="listitem"], #pane-side [role="row"]',
  name: r => r.querySelector("span[title]")?.getAttribute("title") || r.innerText.split("\n")[0],
  unread: r => !!r.querySelector('[aria-label*="unread" i]'),
  chat: () => document.querySelector('#main header span[dir="auto"]')?.textContent,
  composer: '#main footer [contenteditable="true"]',
});
