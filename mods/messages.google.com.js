// Google Messages for web (the phone's SMS/RCS) as a "chat" surface: read the
// open conversation, list and open conversations, draft a reply (never sent).
// Selectors unverified until paired; check with `vibe eval messages.google.com '...'`.
const title = () => document.querySelector("mws-conversation-header .title, mws-conversation-header h2")?.textContent?.trim();
vibeos.chat({
  when: () => location.pathname.startsWith("/web"),
  messages: "mws-message-wrapper",
  author: m => m.getAttribute("is-outgoing") === "true" ? "me" : (m.querySelector(".sender-name")?.textContent.trim() || title() || ""),
  text: m => [...m.querySelectorAll(".text-msg-content, mws-text-message-part")].map(e => e.innerText).join(" "),
  chats: "mws-conversation-list-item",
  name: r => r.querySelector(".name, [data-e2e-conversation-name]")?.textContent.trim() || r.innerText.split("\n")[0],
  unread: r => !!r.querySelector('a[data-e2e-is-unread="true"], .unread'),
  chat: title,
  composer: "mws-message-compose textarea, textarea[data-e2e-message-input-box]",
});
