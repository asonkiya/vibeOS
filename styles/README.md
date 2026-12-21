Styles, applied live (no reload, no restart) through the vibeOS bus:

- `<host>.css` restyles that site and its subdomains in every Chrome tab and
  web-app window (the vibeOS extension, `browser/extension`).
- `app/<desktop id>.css` restyles that Electron app (`apps/vibeos-electron`;
  `apps/install-electron.sh` opens the apps up), e.g. `app/com.microsoft.VSCode.css`.

Delete a file to remove its style. Pushed by `bus/vibeos-styles`.
