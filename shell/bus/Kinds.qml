pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// Labels and keys for record kinds' actions (kinds.json). Views ask here
// rather than hard-coding per kind; an unknown action still gets an entry.
Singleton {
  readonly property var table: {
    try { return JSON.parse(file.text()); } catch (e) { return {}; }
  }
  FileView { id: file; path: Qt.resolvedUrl("kinds.json"); blockLoading: true; watchChanges: true; onFileChanged: reload() }

  function title(kind: string): string { return (table[kind] || {}).title || kind; }
  function action(kind: string, name: string): var {
    const a = ((table[kind] || {}).actions || {})[name];
    return a ? Object.assign({ name: name }, a)
             : { name: name, key: name.charAt(0).toUpperCase(), code: name.charAt(0), label: name };
  }
}
