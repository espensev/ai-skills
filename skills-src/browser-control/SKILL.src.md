---
name: browser-control
{{#claude}}
description: "Use when a task needs a live browser: navigating pages, reading DOM or page text, screenshots, form fills, console/network inspection, or web app testing. Use DevHome Opera Developer CDP through isolated devbrowser or an explicitly selected signed-in providerbrowser profile. Never use harness-bundled browser tooling (claude-in-chrome, browser-use, playwright) - it is disabled on purpose."
argument-hint: "[what to do in the browser]"
user-invocable: true
{{/claude}}
{{#codex,grok}}
description: "Use when inspecting or operating live pages through DevHome Opera CDP. Start isolated. Do not use for running a repository test suite."
{{/codex,grok}}
---

# Browser Control {{dash}} DevHome CDP Routing

Browser automation on this machine goes through **Opera Developer** instances
managed by DevHome.Profile. Use the isolated `devbrowser` lane by default. Use
the signed-in `providerbrowser` lane only when the user explicitly names or
selects a persistent provider profile. The harness-bundled browser stacks are
deliberately disabled and must not be re-enabled or worked around {{dash}} they
pop windows into the user's real session.

{{#claude}}
**Banned:** claude-in-chrome (extension into the live browser), the
browser-use plugin/daemon, playwright, and launching your own Chrome/Chromium
instance by hand.
{{/claude}}
{{#codex}}
**Banned:** the bundled `browser` and `chrome` plugins, `chrome:control-chrome`,
browser-harness, playwright, and launching your own Chrome/Chromium instance
by hand.
{{/codex}}

{{#grok}}
Keep interactive automation on the managed endpoints. Do not launch a
separate browser or attach to the user's personal profile.
{{/grok}}
**Allowed:** the CDP endpoints below, driven by chrome-devtools-mcp or direct
CDP calls (helper script included).

Running a repository's own Playwright suite belongs to `{{cmd}}qa`. Use its
configured runner and isolated test profile only when project and machine
rules allow it. A test runner never authorizes attaching to a personal
profile or bypassing the CDP rules for interactive inspection.

## Endpoints

| Port | Instance | Profile |
|------|----------|---------|
| Agent status `Port` | headless MCP | private to this {{Provider}} account |
| 9001 | headless | shared isolated `opera-headless` state dir |
| 9000 | visible  | shared isolated `opera-visible` state dir |
| returned `Port` | headless by default; visible opt-in | catalog-selected persistent provider profile; not isolated |

All endpoints are loopback-only. Ports 9000 and 9001 use isolated profiles, so
they do not touch persistent provider sessions. The signed-in persistent
provider profile must not be described as isolated. Do not infer a provider
profile from a site, task, URL, or apparent account need.
For a separate test profile, use `devbrowser -Mode Headless -Ensure -Port <n>`
on an unused port outside 9010–9099. Never guess an account's private port.

## Launch / status: devbrowser

Use the PowerShell function in a profile-loaded `pwsh` session. Never pass
named switches through a `.cmd` shim. Check that the current process uses the
registered {{Provider}} account home before inspecting its private endpoint.

```powershell
{{#codex}}
$env:CODEX_HOME
{{/codex}}
{{#claude}}
$env:CLAUDE_CONFIG_DIR
{{/claude}}
{{#grok}}
$env:GROK_HOME
{{/grok}}
devbrowser -Mode Status -Agent {{Provider}}       # read-only
devbrowser -Mode Mcp -Agent {{Provider}} -WhatIf  # preview without launching
```

For shared fallback or a task that needs the visible session, select one
of these commands. `-Ensure` launches if stopped and reuses only the verified
owner in the requested mode. Stop on an identity, ownership or mode conflict.

```powershell
devbrowser -Mode Headless -Ensure -Port 9001
devbrowser -Mode Visible -Ensure
```

To open a tab on the verified visible instance, use
`devbrowser -Mode Open -Port 9000 -Url 'https://example.com/'`.

## Explicit signed-in provider lane: providerbrowser

Use `providerbrowser <provider>` only after the user explicitly names or selects
that persistent provider profile. DevHome maintains one shared browser process
and endpoint per provider on its deterministic, catalog-assigned loopback port.
The lane runs headless by default. Use `-Mode Visible` only for login, CAPTCHA,
consent, or attended work.

Concurrent agents call the same command. If that provider endpoint is already
healthy and owned by the exact selected profile and configured executable, the
{{#claude,codex}}
command must reuse it and open a new tab; it must never start another browser
merely to change its mode. If the port, profile, executable, endpoint health,
{{/claude,codex}}
{{#grok}}
command must reuse it and bring the existing window to the foreground.
Open a tab only when the user supplied a URL. Never start another browser
merely to change its mode. If the port, profile, executable, endpoint health,
{{/grok}}
or owner cannot be proved, fail closed and report the conflict. Preserve the
loopback and machine-identity guards; do not bypass them with a manual launch.
The command succeeds only after its result reports
`ProfileOwnerVerified = True`. The signed-in persistent provider profile must
not be described as isolated. Do not infer a provider profile from a site,
task, URL, or apparent account need.

```powershell
$browser = providerbrowser <provider> -Url 'https://example.com/'
if ($browser.ProfileOwnerVerified -ne $true) { throw 'Unverified provider profile' }
$port = $browser.Port
Invoke-RestMethod "http://127.0.0.1:$port/json/version"
node <skill-dir>/cdp.mjs --port $port tabs

# Visible is an explicit attended exception:
providerbrowser <provider> -Mode Visible -Url 'https://example.com/'
```

Do not kill or restart a provider profile to gain access. Do not close user
tabs. Close only disposable tabs the agent opened, and only when safe.

## Driving the browser

**Option A {{dash}} chrome-devtools-mcp.** Prefer the verified private launcher
for interactive work, console, network and performance tracing. Do not start it bare.

### MCP attachment preflight (required)

Before calling any chrome-devtools-mcp browser tool, verify the **effective MCP
launch arguments**. Tool availability, an enabled plugin, or a successful MCP
server startup is not proof that the server is attached to DevHome Opera.

{{#codex}}
For Codex, inspect `codex mcp get chrome-devtools --json` and `codex mcp list`.
Read [CODEX-INTEGRATION.md](CODEX-INTEGRATION.md) before
changing the Codex MCP or plugin registration.
{{/codex}}
{{#grok}}
Check the effective server arguments in Grok without printing unrelated settings.
{{/grok}}
{{#claude}}
Inspect the effective MCP command in the active Claude configuration.
{{/claude}}

- **Private.** Verify `pwsh -NoLogo -NoProfile -NonInteractive -Command`
  loads the installed `$PROFILE.CurrentUserAllHosts` with output suppressed,
  rejects a missing or changed account home and invokes
  `DevHome.Profile\Invoke-DevHomeBrowserControl -Mode Mcp -Agent {{Provider}}`
  without account, port or URL overrides. Require agent status `State = Ready`,
  `LaunchMode = Headless`, `ProfileOwnerVerified = True` and the expected
  `ProfilePath`, loopback `Endpoint` and `Port`. The launcher passes the exact
  verified `WebSocketDebuggerUrl` to `--ws-endpoint`. Never construct it.
  If Opera restarts, reconnect the server and verify the new endpoint.
{{#claude}}

  ```powershell
  $h=$env:CLAUDE_CONFIG_DIR; . $PROFILE.CurrentUserAllHosts *> $null; if (!$h -or $h -ne $env:CLAUDE_CONFIG_DIR) { throw 'Claude home changed' }; DevHome.Profile\Invoke-DevHomeBrowserControl -Mode Mcp -Agent Claude
  ```
{{/claude}}
{{#grok}}

  ```powershell
  $h=$env:GROK_HOME; . $PROFILE.CurrentUserAllHosts *> $null; if (!$h -or $h -ne $env:GROK_HOME) { throw 'Grok home changed' }; DevHome.Profile\Invoke-DevHomeBrowserControl -Mode Mcp -Agent Grok
  ```
{{/grok}}
- **Shared.** An existing explicit `--browser-url http://127.0.0.1:9000`
  (use `9001` for the headless instance) must match the verified shared
  `Endpoint` and requested mode.
- **Selected provider.** Prefer direct CDP with the returned `Port`. Allow MCP
  only when its effective `--browser-url` exactly matches the returned `Endpoint`.

Do not call `list_pages` or any browser MCP tool to test a bare or unverified
registration. If attachment is unclear, use direct CDP on a verified endpoint.

**Option B {{dash}} direct CDP via `cdp.mjs`.** Zero-dependency Node script
next to this SKILL.md (Node 22+, no npm install). Replace `<skill-dir>` with
that directory. Pass the verified `$port` on every call. Omitting it selects
the shared visible instance on 9000.

```bash
node <skill-dir>/cdp.mjs --port $port status
node <skill-dir>/cdp.mjs --port $port tabs
node <skill-dir>/cdp.mjs --port $port new https://example.com/
node <skill-dir>/cdp.mjs --port $port goto 3 https://foo/
node <skill-dir>/cdp.mjs --port $port eval 3 "document.title"
node <skill-dir>/cdp.mjs --port $port text 3
node <skill-dir>/cdp.mjs --port $port screenshot 3 out.png
node <skill-dir>/cdp.mjs --port $port close 3
```

Tab argument is a `tabs` index or an id prefix. Exit code 1 with a clear
message on any failure (endpoint down, bad tab, page exception).

**Option C {{dash}} raw HTTP for quick checks.**

```bash
curl -s "http://127.0.0.1:$port/json/version"
curl -s "http://127.0.0.1:$port/json/list"
```

## Rules of engagement

- Navigation and read-only assistance are scoped to the user's request.
  Do not submit, send, post, purchase, delete, change account settings, or
  disclose data without explicit instruction for that action.
- Reuse the running instances; don't kill or restart ones you didn't start.
  The user often has work open in the visible instance.
- Headless-first for scraping/testing; use the visible instance when the user
  should see what's happening or has already staged state there.
- `devbrowser` mutations are identity-gated to this machine (snd-desk); if it
  refuses, stop and report {{dash}} do not bypass via manual process launch.
- `providerbrowser` is also identity-gated. Bail on any command error or
  unhealthy endpoint; never weaken its loopback or identity checks.
