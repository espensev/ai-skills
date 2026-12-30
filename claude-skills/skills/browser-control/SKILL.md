---
name: browser-control
description: "Use when a task needs a live browser: navigating pages, reading DOM or page text, screenshots, form fills, console/network inspection, or web app testing. Use DevHome Opera Developer CDP through isolated devbrowser or an explicitly selected signed-in providerbrowser profile. Never use harness-bundled browser tooling (claude-in-chrome, browser-use, playwright) - it is disabled on purpose."
argument-hint: "[what to do in the browser]"
user-invocable: true
---

# Browser Control — DevHome CDP Routing

Browser automation on this machine goes through **Opera Developer** instances
managed by DevHome.Profile. Use the isolated `devbrowser` lane by default. Use
the signed-in `providerbrowser` lane only when the user explicitly names or
selects a persistent provider profile. The harness-bundled browser stacks are
deliberately disabled and must not be re-enabled or worked around — they
pop windows into the user's real session.

**Banned:** claude-in-chrome (extension into the live browser), the
browser-use plugin/daemon, playwright, and launching your own Chrome/Chromium
instance by hand.

**Allowed:** the CDP endpoints below, driven by chrome-devtools-mcp or direct
CDP calls (helper script included).

Running a repository's own Playwright suite belongs to `/qa`. Use its
configured runner and isolated test profile only when project and machine
rules allow it. A test runner never authorizes attaching to a personal
profile or bypassing the CDP rules for interactive inspection.

## Endpoints

| Port | Instance | Profile |
|------|----------|---------|
| Agent status `Port` | headless MCP | private to this Claude account |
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
registered Claude account home before inspecting its private endpoint.

```powershell
$env:CLAUDE_CONFIG_DIR
devbrowser -Mode Status -Agent Claude       # read-only
devbrowser -Mode Mcp -Agent Claude -WhatIf  # preview without launching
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
command must reuse it and open a new tab; it must never start another browser
merely to change its mode. If the port, profile, executable, endpoint health,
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

**Option A — chrome-devtools-mcp.** Prefer the verified private launcher
for interactive work, console, network and performance tracing. Do not start it bare.

### MCP attachment preflight (required)

Before calling any chrome-devtools-mcp browser tool, verify the **effective MCP
launch arguments**. Tool availability, an enabled plugin, or a successful MCP
server startup is not proof that the server is attached to DevHome Opera.

Inspect the effective MCP command in the active Claude configuration.

- **Private.** Verify `pwsh -NoLogo -NoProfile -NonInteractive -Command`
  loads the installed `$PROFILE.CurrentUserAllHosts` with output suppressed,
  rejects a missing or changed account home and invokes
  `DevHome.Profile\Invoke-DevHomeBrowserControl -Mode Mcp -Agent Claude`
  without account, port or URL overrides. Require agent status `State = Ready`,
  `LaunchMode = Headless`, `ProfileOwnerVerified = True` and the expected
  `ProfilePath`, loopback `Endpoint` and `Port`. The launcher passes the exact
  verified `WebSocketDebuggerUrl` to `--ws-endpoint`. Never construct it.
  If Opera restarts, reconnect the server and verify the new endpoint.

  ```powershell
  $h=$env:CLAUDE_CONFIG_DIR; . $PROFILE.CurrentUserAllHosts *> $null; if (!$h -or $h -ne $env:CLAUDE_CONFIG_DIR) { throw 'Claude home changed' }; DevHome.Profile\Invoke-DevHomeBrowserControl -Mode Mcp -Agent Claude
  ```
- **Shared.** An existing explicit `--browser-url http://127.0.0.1:9000`
  (use `9001` for the headless instance) must match the verified shared
  `Endpoint` and requested mode.
- **Selected provider.** Prefer direct CDP with the returned `Port`. Allow MCP
  only when its effective `--browser-url` exactly matches the returned `Endpoint`.

Do not call `list_pages` or any browser MCP tool to test a bare or unverified
registration. If attachment is unclear, use direct CDP on a verified endpoint.

**Option B — direct CDP via `cdp.mjs`.** Zero-dependency Node script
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

**Option C — raw HTTP for quick checks.**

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
  refuses, stop and report — do not bypass via manual process launch.
- `providerbrowser` is also identity-gated. Bail on any command error or
  unhealthy endpoint; never weaken its loopback or identity checks.
