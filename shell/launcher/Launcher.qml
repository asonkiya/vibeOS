import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import QtQuick
import qs
import qs.plumb
import "../lib/fuzzy.js" as Fuzzy

// Search surface. Config.launcherMode places it:
//   "bar":       drops down from the search pill in the bar
//   "spotlight": a floating box in the middle of the screen
LazyLoader {
  active: LauncherState.open

  PanelWindow {
    id: win
    screen: Quickshell.screens[0]
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "vibeos-launcher"
    color: "transparent"

    readonly property bool spotlight: Config.launcherMode === "spotlight"
    // Whatever was typed can also go to the vibe agent, as the last result.
    // A sum first (if it is one), then matches, then the web and the vibe agent.
    // With a subject (the selection key): what can be done with it, narrowed
    // by what is typed. Otherwise, if what is typed is itself a thing (a link,
    // a path, a commit...), its verbs come first. A snippet's or quicklink's exact
    // keyword goes above everything; other snippets and links come after apps and files.
    readonly property string subject: LauncherState.subject
    Binding { target: Plumb; property: "text"; value: win.subject || field.text }
    Binding { target: Providers; property: "keyQuery"; value: win.subject ? "" : field.text }
    readonly property bool plumbed: !!Plumb.thing && Plumb.answered === (win.subject || field.text)
    readonly property var results: {
      const q = field.text;
      if (subject) return !plumbed ? [] : q.trim() ? Fuzzy.rank(Plumb.items, q, 8) : Plumb.items.slice(0, 8);
      if (!q.trim()) return Fuzzy.rank(Providers.all, q, 8);
      const kw0 = Providers.keyword(q), kwKeys = kw0.map(r => r.key);
      const c = Providers.calc(q);
      const thing = plumbed && !["text", "word"].includes(Plumb.thing.kind) ? Plumb.items.slice(0, 3) : [];
      const clips = Providers.clips(q);
      const found = Fuzzy.rank(Providers.all, q, Math.max(2, (c ? 4 : 5) - thing.length));
      const ql = q.trim().toLowerCase();
      // A bare keyword ("gh", ";s") never displaces something whose name is exactly what was typed (an app called that).
      const bare = kw0.filter(r => r.bare), exact = bare.length ? found.filter(r => (r.title || "").toLowerCase() === ql) : [];
      const kw = [...kw0.filter(r => !r.bare), ...exact, ...bare];
      const rest = found.filter(r => !exact.includes(r));
      // Snippets and links by their title, or by a stretch of their text: a scattered
      // match in a long preview is noise.
      const handy = ql.length < 2 ? [] : Fuzzy.rank(Providers.handyRows.filter(r => Fuzzy.score(q, r.title) > 0 || r.subtitle.toLowerCase().includes(ql)), q, 3).filter(r => !kwKeys.includes(r.key)).slice(0, thing.length ? 1 : 2);
      if (thing.length) return [...kw, ...Providers.keyHelp(q), ...thing, ...rest, ...handy, ...clips.slice(0, 1)];
      return [...kw, ...Providers.keyHelp(q), ...(c ? [c] : []), ...rest, ...FileSearch.results.slice(0, Math.max(0, 7 - found.length - clips.length)), ...handy, ...clips, Providers.web(q), Providers.ask(q)];
    }
    property int selected: 0
    property int keep: -1                 // after Shift Return: stay on that row while the list changes under it
    // The same rows again (a refresh that changed nothing visible) keep the selection.
    property string shownRows: ""
    onResultsChanged: {
      const sig = results.map(r => r.title + "\x1f" + (r.subtitle || "")).join("\x1e");
      if (keep >= 0) selected = near(keep, keepTag);
      else if (sig !== shownRows) selected = 0;
      shownRows = sig;
    }

    function run(i) {
      const it = results[i];
      if (it && it.fill !== undefined) { field.text = it.fill; field.cursorPosition = field.text.length; return; }
      LauncherState.hide();
      if (it) it.run();
    }
    // A row's second action (Shift Return): the launcher stays open.
    function runAlt(i) {
      const it = results[i];
      if (!it || !it.alt) return run(i);
      keep = i; keepTag = it.tag || "";
      it.alt.run();
    }
    // After a removal: the row that took its place, but never a row of another kind
    // (the web search) while one of the same kind is left, nearest below, then above.
    property string keepTag: ""
    function near(i, tag) {
      const n = results.length, at = Math.min(i, Math.max(n - 1, 0));
      if (!n || !tag || (results[at] && results[at].tag === tag)) return at;
      for (let d = 1; d < n; d++) {
        if (at + d < n && results[at + d].tag === tag) return at + d;
        if (at - d >= 0 && results[at - d].tag === tag) return at - d;
      }
      return at;
    }

    // Click outside closes. Spotlight dims the screen; bar mode does not.
    MouseArea { anchors.fill: parent; onClicked: LauncherState.hide() }
    Rectangle { anchors.fill: parent; color: "#000"; opacity: win.spotlight && Config.look !== "mac" ? 0.35 : 0 }

    Rectangle {
      id: box
      width: Theme.searchWidth + (win.spotlight ? 220 : 0)
      height: col.implicitHeight + 12
      x: (parent.width - width) / 2
      y: win.spotlight ? parent.height * 0.22 : Theme.searchTop
      radius: win.spotlight ? 16 : Theme.radius + 2
      color: Config.look === "mac" ? Qt.alpha(Theme.base, 0.94) : Theme.base
      border.color: win.spotlight ? Qt.alpha(Theme.text, 0.14) : Theme.accent
      border.width: 1
      MouseArea { anchors.fill: parent }   // swallow clicks inside the box

      Column {
        id: col
        x: 6; y: 6; width: parent.width - 12
        spacing: 4

        Rectangle {
          width: parent.width; height: win.spotlight ? 44 : Theme.searchHeight
          radius: Theme.radius; color: Theme.surface
          Text {
            visible: win.spotlight
            anchors { left: parent.left; leftMargin: 16; verticalCenter: parent.verticalCenter }
            text: "\uf002"    // magnifying glass
            color: Theme.subtext
            font { family: "Font Awesome 7 Free"; styleName: "Solid"; pixelSize: 18 }
          }
          TextInput {
            id: field
            anchors { fill: parent; leftMargin: win.spotlight ? 48 : 12; rightMargin: 12 }
            verticalAlignment: TextInput.AlignVCenter
            text: LauncherState.query
            onTextChanged: { LauncherState.query = text; win.keep = -1; }   // survives a reload
            focus: true
            color: Theme.text
            selectionColor: Theme.accent
            font { family: Theme.textFont; pixelSize: win.spotlight ? 20 : Theme.fontSize }
            Text {
              anchors.verticalCenter: parent.verticalCenter
              visible: !parent.text
              text: win.subject ? "What to do with it" : "Search apps, windows, files, actions"
              color: Theme.subtext
              font: parent.font
            }
            Keys.onPressed: e => {
              const n = win.results.length;
              if (e.key === Qt.Key_Escape) LauncherState.hide();
              else if (e.key === Qt.Key_Backspace && !text && win.subject) LauncherState.subject = "";
              else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) { win.keep = -1; win.selected = (win.selected + 1) % Math.max(n, 1); }
              else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) { win.keep = -1; win.selected = (win.selected - 1 + n) % Math.max(n, 1); }
              else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && (e.modifiers & Qt.ShiftModifier)) win.runAlt(win.selected);
              else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.run(win.selected);
              else return;
              e.accepted = true;
            }
          }
        }

        // What the search is about, when it is about something.
        Rectangle {
          visible: !!win.subject
          width: parent.width; height: 30; radius: Theme.radius - 2
          color: Qt.alpha(Theme.accent, 0.14)
          Text {
            id: kind
            x: 12; anchors.verticalCenter: parent.verticalCenter
            text: win.plumbed ? Plumb.thing.kind : "…"
            color: Theme.accent
            font { family: Theme.uiFont; pixelSize: Theme.fontSize - 2; weight: Font.Bold }
          }
          Text {
            anchors { left: kind.right; leftMargin: 10; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
            text: win.plumbed ? Plumb.thing.title : win.subject.trim().replace(/\s+/g, " ").slice(0, 80)
            color: Theme.text; elide: Text.ElideRight
            font { family: Theme.textFont; pixelSize: Theme.fontSize - 1 }
          }
        }

        Repeater {
          model: win.results
          Rectangle {
            required property var modelData
            required property int index
            width: col.width; height: win.spotlight ? 38 : 34
            radius: Theme.radius - 2
            color: index !== win.selected ? "transparent"
                 : Config.look === "mac" ? Qt.alpha(Theme.accent, 0.35) : Theme.surface

            IconImage {
              id: rowIcon
              x: 10 + (44 - implicitSize) / 2; anchors.verticalCenter: parent.verticalCenter
              implicitSize: 22
              visible: !!modelData.icon && status === Image.Ready
              source: modelData.icon ? Quickshell.iconPath(modelData.icon, true) : ""
            }
            // An app whose icon can't be found: a tile with its initial, so titles still line up.
            Rectangle {
              x: 10 + (44 - 22) / 2; anchors.verticalCenter: parent.verticalCenter
              width: 22; height: 22; radius: 5
              visible: !!modelData.icon && !rowIcon.visible
              color: Theme.overlay
              Text {
                anchors.centerIn: parent
                text: (modelData.title || "?")[0].toUpperCase()
                color: Theme.text
                font { family: Theme.uiFont; pixelSize: 12; weight: Font.Bold }
              }
            }
            Text {
              x: 10; width: 44; anchors.verticalCenter: parent.verticalCenter
              visible: !modelData.icon && !!modelData.glyph
              horizontalAlignment: Text.AlignHCenter
              text: modelData.glyph || ""
              color: index === win.selected ? Theme.text : Theme.subtext
              font { family: "Font Awesome 7 Free"; styleName: "Solid"; pixelSize: 17 }
            }
            Text {
              id: tag
              x: 10; width: 44; anchors.verticalCenter: parent.verticalCenter
              visible: !modelData.icon && !modelData.glyph
              text: modelData.tag
              color: index === win.selected ? Theme.accent : Theme.overlay
              font { family: Theme.font; pixelSize: Theme.fontSize - 3 }
            }
            Text {
              id: title
              anchors { left: tag.right; leftMargin: 10; verticalCenter: parent.verticalCenter }
              text: modelData.title; color: Theme.text
              font { family: Theme.textFont; pixelSize: Theme.fontSize }
            }
            Text {
              anchors { left: title.right; leftMargin: 10; right: altHint.visible ? altHint.left : parent.right; rightMargin: 10
                        verticalCenter: parent.verticalCenter }
              text: modelData.subtitle; color: Theme.subtext; elide: Text.ElideRight
              font { family: Theme.textFont; pixelSize: Theme.fontSize - 2 }
            }
            // The row's second action, in words like the shortcut sheet.
            Text {
              id: altHint
              anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
              visible: index === win.selected && !!modelData.alt
              text: modelData.alt ? "Shift Return: " + modelData.alt.label : ""
              color: Theme.subtext; opacity: 0.8
              font { family: Theme.uiFont; pixelSize: Theme.fontSize - 3 }
            }
            MouseArea {
              anchors.fill: parent; hoverEnabled: true
              onEntered: win.selected = index
              onClicked: mouse => (mouse.modifiers & Qt.ShiftModifier) ? win.runAlt(index) : win.run(index)
            }
          }
        }
      }
    }
  }
}
