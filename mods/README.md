Mods: change any website or Electron app, live (no reload, no restart).

- `<host>.css` / `<host>.js`: that site and its subdomains, in every Chrome tab
  and web-app window (the vibeOS extension, `browser/extension`).
- `app/<desktop id>.css` / `.js`: that Electron app, e.g.
  `app/com.microsoft.VSCode.js` (`apps/vibeos-electron`; `apps/install-electron.sh`
  opens the apps up).

Scripts run once the page exists and get a `vibeos` object
(`bus/mod-runtime.js`): `vibeos.adapter({ kind, actions, record })` turns the
page into a typed surface whose actions appear in the app menu, the wheel's
Page layer and Spotlight, and in `bin/vibe ls`; `vibeos.onCleanup(fn)` undoes
what the script did. Saving a file again replaces the old version; deleting it
undoes it. Pushed by `bus/vibeos-mods`.

Reading sites (novels, fanfic, serials): `vibeos.chapter({ content, chapter, series,
next, prev, toc, when })` makes the page a "chapter" surface (next, prev, toc, text,
look, top) with the shared dark reading style. Every option is a selector or a
function and all are optional; the defaults guess (the element with the most text,
`rel=next` or a "Next chapter" link or button), so a site's mod names only what the
guess gets wrong. `look` switches between the reading style and the site's own.
Done: novellunar.com, royalroad.com.

Messaging apps: `vibeos.chat({ messages, author, text, time, chats, name, unread,
chat, composer, when })` makes the page a "chat" surface: `read` (the open
conversation as "[time] author: text"), `chats`, `open {name}`, `nextUnread`,
`compose`, `draft {text}`. Nothing sends: `draft` fills the message box and the
owner presses Enter; `look` switches between the shared chat look (palette in
`bus/mod-runtime.js` CHAT_CSS, each app's `<host>.css` maps its colour variables
onto it) and the app's own (automated sending is what gets accounts flagged; keep it that
way in new mods). Done: discord.com, web.whatsapp.com (checked signed in), app.slack.com (not yet
checked).

`bin/vibe eval web:<host> 'JS'` is the quickest way to look at a page before
writing its mod.
