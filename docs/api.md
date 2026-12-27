# AltTab's API for other programs

(This fork, version 1, 2026-12-27.) AltTab knows windows: which there are, in what order they were used, how to bring one forward. Another program may know what the windows are *for*: their projects, the machines behind terminal windows, what each macOS Desktop is used for. This page is all that passes between the two. AltTab names no other program here, and works without one.

There are three ways, one per direction and kind:

| From | What | How |
| --- | --- | --- |
| the other program | what it knows (state) | a JSON file AltTab reads each time it opens |
| the other program | what it wants done (requests) | JSON over AltTab's message port |
| AltTab | "go to this Desktop" | the URL the file gives for that Desktop |

State goes through a file so that either side can start, stop or crash without the other: AltTab shows what the file last said, and needs nobody to answer while it opens.

## The file

`windowAttributesFiles` lists the files (`~` is allowed). A later file wins per window and attribute. Unknown keys and malformed entries are skipped.

```json
{"version": 1,
 "windows": {"1234": {"project": ["A", "B"], "machine": "box-1"}},
 "colors": {"project": {"A": "#ff9f0a"}},
 "numbers": {"project": {"A": 2}},
 "spaces": {"4": {"number": 2, "name": "A", "color": "#ff9f0a", "url": "example://desktop?id=4"}}}
```

* `windows`: by window id (`CGWindowID`), attributes and their values: a string, or a list whose first is the one the window shows now. The first decides its color, and which filter shows it.
* `colors`: by attribute and value, `#rrggbb`.
* `numbers`: by attribute and value, 1 to 9: the key that shows only that value while AltTab is open. Best kept the same from day to day.
* `spaces`: the Desktops by space id. `number` and `name` are shown; the number should stay with the Desktop when macOS rearranges them. `url` is opened, in the background, when the user asks to go there. Without `url` AltTab focuses the Desktop's most recently used window it knows.

Write it atomically (to a temporary file, then rename).

What AltTab does with it is up to its settings: `windowColorAttribute`, `titlesPaneOtherSpaces` and `windowGroupAttribute<N>` ([introduction](introduction.md)).

## Requests

A request is one UTF-8 JSON object sent to the `CFMessagePort` named `com.lwouis.alt-tab-macos.cli`; the reply is another. No port: AltTab is not running. It answers on its main thread, which also runs its shortcuts: ask when something changed or every few seconds, not in a loop.

```json
{"v": 1, "op": "focus", "window": 1234}
```
```json
{"ok": true}
{"ok": false, "code": "unknownWindow", "error": "no window 1234"}
```

| `op` | Also | Reply |
| --- | --- | --- |
| `hello` | | `api` (this version), `ops` (what this AltTab can do), `build` |
| `windows` | | `windows`, as `--detailed-list` prints them; `filter`, when one lasts |
| `focus` | `window` | closes the switcher and brings the window forward, wherever it is |
| `close`, `minimize`, `deminimize` | `window` | accepted; the window may still ask to save |
| `filter` | `filter` | `filter`: what the switcher shows from now on, also in one that is open |

`filter` is `{"attribute": "project", "only": ["A"]}`, `{"attribute": "project", "except": ["A"]}`, or `null` for everything. The value `""` stands for the windows without the attribute. It is what the user gets by clicking in the key and then **Keep**, and they can end it there. It lasts until AltTab quits.

`code` is one of `badRequest`, `unsupportedVersion`, `unknownOp`, `unknownWindow`, `refused`. A filter is refused when nothing on screen would say that windows are hidden (`showTitlesPane` off, `windowColorAttribute` empty, or another style than Thumbnails).

**Changes.** New ops, new optional fields and new codes do not change the version: look in `ops`, and ignore what you do not know. The version goes up when something here changes its meaning. An AltTab without this API answers a request with the string `"error"`.

The `--verb` command line (`--detailed-list`, `--focus=<id>`, …) uses the same port and stays for scripts; `--side-pane`, `--side-pane-press=<index>`, `--side-pane-rest=<index>` and `--side-pane-digit=<0-9>` are for checking the titles pane from a shell. None of these are part of the API.

## Why two programs

AltTab must answer a key within a frame or two and must not fail; the other program may be slow, call the network, or be restarted ten times a day. The process between them keeps that so. It also keeps them apart as works: AltTab is GPL-3, and a program that contained its code would have to be as well. Should they be merged, this page is the list of what would become function calls.
