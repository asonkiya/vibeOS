// Slack as a "chat" surface: read the open channel, list and open
// conversations, draft a reply (never sent). Selectors unverified until
// signed in; check with `vibe eval app.slack.com '...'`.
vibeos.chat({
  when: () => location.pathname.startsWith("/client"),
  messages: '[data-qa="message_container"]',
  author: '[data-qa="message_sender_name"]',
  text: '[data-qa="message-text"]',
  time: m => m.querySelector("a.c-timestamp")?.getAttribute("aria-label")?.match(/\d{1,2}:\d{2}(\s*[AP]M)?/i)?.[0] || "",
  chats: '.p-channel_sidebar__channel',
  name: '.p-channel_sidebar__name',
  unread: r => r.matches('[class*="--unread"]') || !!r.querySelector('.p-channel_sidebar__badge'),
  chat: '[data-qa="channel_name"], .p-view_header__channel_title',
  composer: '[data-qa="message_input"] [contenteditable="true"]',
});
