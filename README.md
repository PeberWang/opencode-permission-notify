# opencode-permission-notify

Approval prompts from OpenCode, as a native macOS floating panel in the top-right
corner of your screen — with **Allow once / Always / Reject** buttons, so you never
have to switch back to the OpenCode window to answer.

- **Non-activating** — the panel is an `NSWindowStyleMaskNonactivatingPanel`; clicking a button does not bring OpenCode forward or interrupt what you are doing
- **Quiet when it should be** — if OpenCode is already frontmost, nothing pops up
- **Never lost** — answers are written back immediately; after 5 minutes the panel closes and hands the request back to the in-window prompt
- **No dependencies** — no terminal-notifier, no notification permission; the helper binary ships with the package

## Install

```jsonc
// ~/.config/opencode/opencode.jsonc
{
  "plugins": ["opencode-permission-notify"]
}
```

Or point at a local checkout while developing:

```jsonc
{
  "plugins": ["/absolute/path/to/permission-notify"]
}
```

On first load the bundled universal binary (arm64 + x86_64) is extracted to
`~/Library/Application Support/opencode/permission-notify/bin/notify-request`.

**Requirements**: macOS, OpenCode V2 (desktop or TUI — the plugin runs in the
server).

## How it works

```
OpenCode server emits permission.asked
   ↓  the plugin filters by location (only the instance owning the session's
      directory handles it)
notify-request:
   OpenCode is frontmost → exit quietly
   otherwise draw a panel in the top-right corner and wait for a click
   ↓  stdout: index of the chosen button
ctx.permission.reply({ sessionID, requestID, decision })
```

The three buttons map to the `once` / `always` / `reject` decisions.

## Permission classes

Every request is classified once, in the `permission` `evaluate` hook, before
OpenCode publishes it, into six classes:

| Class | What |
| --- | --- |
| 1 | Irreversible or out of bounds: delete, sudo, credentials, publish/push, writes outside the project, anything unclassifiable |
| 2 | Read outside the project |
| 3 | Run a shell command inside the project |
| 4 | Write inside the project |
| 5 | Read inside the project |
| 6 | No side effects (queries, listing, reading OpenCode config) |

There are two layers of rules, and they never mix.

**When you use OpenCode yourself, only its own rules apply** (the `permission` in
`opencode.jsonc`, and its defaults). What OpenCode allows goes through, what it
asks about shows the panel and waits for you, what it denies is denied. The
settings below change nothing here.

**The settings are for OpenClaw Docket's project manager**, in the sessions
Docket opens for a handoff (marked in their metadata; a 🦞 title by the inbox
convention counts too). Per class you choose:

- *Same as the agent* (the default): OpenCode's own rule, as above;
- *Ask me*: the panel asks you;
- *The PM*: classes 2 to 4 are allowed and logged, and the PM reviews them when it
  verifies the run; class 1 is held until the PM decides (allow or reject), and the
  panel asks you when it is unsure, does not answer within two minutes or Docket is offline;
- *Allow*: allowed and logged.

A host `deny` always wins, in both layers.

The settings window (`/permission-classes` in OpenCode, `bin/permission-settings`,
or Docket's menu) shows OpenCode's own rule for each class next to your choice for
the PM; the plugin writes that column to `host-rules.json` from OpenCode's rules.
Only one window opens at a time. Settings are stored in
`~/Library/Application Support/opencode/permission-notify/settings.json`, only
the classes you changed, e.g. `{"permissionClasses": {"1": "pm"}}`, and apply to
the next request without restarting OpenCode.

Decision ledger (JSONL, one line per decision):
`~/Library/Application Support/opencode/permission-notify/ledger.jsonl`.
Fields include `ts`, `session`, `action`, `resources`, `host_effect`, `host_rule`,
`class`, `source` (`user` / `host`), `tier`, `handoff` (true in a Docket handoff), `reason`, `why`, `effect`.
See `HANDOFF.md` for the full list.

## Configuration

| Environment variable | Description |
| --- | --- |
| `PERMISSION_NOTIFY_HELPER` | Override the helper path (rarely needed) |
| `PERMISSION_NOTIFY_SETTINGS` | Override the settings file |
| `PERMISSION_NOTIFY_LEDGER` | Override the ledger file |
| `PERMISSION_NOTIFY_ASK_TIMEOUT_S` | Seconds before an unanswered panel counts as a rejection (default 300) |

Log file: `~/Library/Application Support/opencode/permission-notify/notify.log`

## Build from source

Requires Xcode Command Line Tools:

```sh
./build.sh          # builds bin/notify-request and bin/permission-settings (universal)
```

## Limitations

- macOS only
- Panels stack by request (up to five slots); many simultaneous requests overlap slightly
- Rejections do not carry feedback text yet (OpenCode supports reject-with-reason; this only sends `reject`)

## License

MIT

---

## 中文说明

把 OpenCode 的授权请求变成屏幕右上角的 macOS 原生浮窗，带「允许一次 / 总是允许 / 拒绝」
三个按钮，不抢焦点、不用切回窗口；OpenCode 已在前台时不弹。通用二进制助手随包分发。

安装：在 `~/.config/opencode/opencode.jsonc` 的 `plugins` 中加 `"opencode-permission-notify"`。
仅支持 macOS + OpenCode V2。

授权分级见上文 Permission classes：你直接用 OpenCode 时只照它自己的规则；设置只管案头交办里 PM 代你和它交互时，每一类可选同编程代理、问我、交给 PM、放行。设置文件
`~/Library/Application Support/opencode/permission-notify/settings.json`（配置项 `permissionClasses`），
判定台账 `~/Library/Application Support/opencode/permission-notify/ledger.jsonl`，一次判定一行。
