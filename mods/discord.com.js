// Discord (web and the Omarchy web app) as a "chat" surface: read the open
// channel or DM, list and open conversations, draft a reply (never sent:
// Discord bans automated sending from user accounts). Selectors unverified
// until signed in; check with `vibe eval discord.com '...'`.
vibeos.chat({
  when: () => location.pathname.startsWith("/channels/"),
  messages: 'li[id^="chat-messages-"]',
  author: '[id^="message-username-"]',
  text: '[id^="message-content-"]',
  // The channel list of the open server, or the DM list.
  chats: 'a[data-list-item-id^="channels___"], a[data-list-item-id^="private-channels-"]',
  name: r => (r.getAttribute("aria-label") || r.innerText).replace(/\s*\(.*$/, "").replace(/,.*$/, "").trim(),
  unread: r => /unread|mention/i.test(r.getAttribute("aria-label") || ""),
  chat: () => (document.querySelector('section[aria-label*="hannel header"] h1, [class*="titleWrapper"] h1') || {}).textContent
          || document.title.replace(/^Discord \| /, ""),
  composer: '[role="textbox"][data-slate-editor="true"]',
});
