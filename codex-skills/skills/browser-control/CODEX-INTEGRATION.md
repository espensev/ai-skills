# Codex Integration - DevHome Browser Control

This reference governs the Codex-side attachment of `chrome-devtools-mcp` to
the DevHome-managed Opera Developer instances. Read it when installing,
changing, troubleshooting, or accepting the rich MCP path. Normal browser work
should follow `SKILL.md` and use direct `cdp.mjs` whenever this attachment is
not proven.

Prefer the private headless `devbrowser` endpoint for this Codex account.
Shared isolated ports 9001 (headless) and 9000 (visible) remain available.
The signed-in provider lane is allowed only when the user explicitly
names or selects a persistent profile with `providerbrowser <provider>`. Do not
infer a provider from the site, task, URL, or apparent account need. DevHome
maintains one shared browser process and endpoint per provider on its
deterministic, catalog-assigned loopback port. The provider lane runs headless
by default; use `-Mode Visible` only for login, CAPTCHA, consent, or attended
work. The persistent provider profile must not be described as isolated.

## Read-only preflight

Check the account home in the current process against the registered
Codex home. Inspect the effective server before any browser operation.
An enabled plugin and visible MCP tools do not prove attachment.

```powershell
$env:CODEX_HOME
codex mcp get chrome-devtools --json
codex mcp list
```

### Private account launcher

Verify `pwsh -NoLogo -NoProfile -NonInteractive -Command` followed by this
single argument. It loads the installed profile quietly and rejects a missing
or changed account home. Do not use a `.cmd` shim or pass account, port or
URL overrides.

```powershell
$h=$env:CODEX_HOME; . $PROFILE.CurrentUserAllHosts *> $null; if (!$h -or $h -ne $env:CODEX_HOME) { throw 'Codex home changed' }; DevHome.Profile\Invoke-DevHomeBrowserControl -Mode Mcp -Agent Codex
```

In profile-loaded PowerShell, inspect the same account.

```powershell
$browser = devbrowser -Mode Status -Agent Codex
$browser | Select-Object State, Port, Endpoint, ProfilePath, ProfileOwnerVerified, LaunchMode, WebSocketDebuggerUrl
```

Require `State = Ready`, `LaunchMode = Headless`, `ProfileOwnerVerified = True`
and the expected account profile and loopback port. The launcher passes the
exact verified `WebSocketDebuggerUrl` as `--ws-endpoint`. A guessed URL or
successful HTTP probe cannot establish ownership. To preview the port without
starting Opera, use `devbrowser -Mode Mcp -Agent Codex -WhatIf`.

### Shared or explicitly selected provider endpoint

For an existing explicit `--browser-url=http://127.0.0.1:9001` or equivalent
two-argument form, require a healthy shared endpoint verified by `devbrowser`
in the intended mode. Use 9000 only for a visible session. Reject competing
targets or an unverified owner.

For `providerbrowser <provider>`, prefer direct CDP. Run helper examples from
the installed directory containing this guide, [cdp.mjs](cdp.mjs) and
[SKILL.md](SKILL.md). Use the provider result only after checking ownership.

```powershell
$browser = providerbrowser <provider> -Url 'https://example.com/'
if ($browser.ProfileOwnerVerified -ne $true) { throw 'Unverified provider profile' }
$port = $browser.Port
node ./cdp.mjs --port $port tabs
```

Concurrent agents use the same provider command. A healthy endpoint owned by
the exact selected profile and configured executable must be reused to open a
new tab. Agents must never start another browser merely to change its mode. The command
must fail closed on an occupied or unhealthy port, mismatched or ambiguous
ownership, or any unproved state. Preserve the command's loopback and identity
guards. Require `ProfileOwnerVerified = True`. Do not kill or restart the
profile, and do not close user tabs.

For the provider lane, the only acceptable MCP target is the exact `Endpoint`
returned by `providerbrowser`. Do not call `list_pages` or any other browser MCP
tool until the effective `--browser-url` proves that exact target. Otherwise
use direct `cdp.mjs` with the command-returned `Port`.

## Direct fallback

Do not call `list_pages` to probe an unverified server. A bare server can
launch a separate Chrome profile. If the MCP registration cannot be verified,
use the helper with the verified port. For shared headless work, run this
from the skill directory when a browser launch is in scope.

```powershell
$browser = devbrowser -Mode Headless -Ensure -Port 9001
if ($browser.State -ne 'Ready' -or $browser.ProfileOwnerVerified -ne $true -or $browser.LaunchMode -ne 'Headless') { throw 'Unverified shared endpoint' }
node ./cdp.mjs --port $browser.Port tabs
```

## Registration changes

Codex plugin cache directories are generated, versioned material. Never patch
the cached `.claude-plugin/plugin.json` or another cache file to add arguments;
an upgrade or reconciliation can overwrite it.

With explicit authority for a machine-local Codex configuration change, use
one of these supported ownership models:

1. Configure the installed plugin through a supported plugin override that is
   visible in `codex mcp get`.
2. For an independently managed registration, disable or remove the competing
   plugin registration before using `codex mcp add chrome-devtools` with the
   private launcher above. For DevHome-owned settings, change the owning
   source and use its installer.

Do not leave plugin-provided and standalone servers publishing the same
`chrome-devtools` registration. Do not make either change merely because a
browser task was requested. Use direct CDP as the fallback.

## Acceptance after a change

1. Verify the local machine identity before changing DevHome browser or Codex
   state.
2. Check the effective command and target account before starting a fresh
   Codex session to reconstruct the MCP process.
3. Repeat the preflight in that session. Stop unless the selected endpoint
   and effective attachment are verified.
4. Compare `list_pages` with `cdp.mjs tabs` using `--port` with the verified
   port. Both must identify the same known DevHome Opera target.
5. Open, inspect, and close one disposable tab. Confirm no separate Chrome
   profile or unmanaged browser process was created.

Only then may the rich MCP path be described as accepted. Source-package tests
and direct-CDP smoke tests do not substitute for this attended integration
check.

## Account-action boundary

Navigation and read-only assistance are scoped to the user's request. Do not
submit, send, post, purchase, delete, change account settings, or disclose data
without explicit instruction for that action. Close only disposable tabs the
agent opened, and only when safe.
