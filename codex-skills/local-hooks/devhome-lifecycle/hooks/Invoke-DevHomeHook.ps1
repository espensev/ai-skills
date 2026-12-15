[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [ValidateSet('UserPromptSubmit')]
    [string] $Event
)

$ErrorActionPreference = 'Stop'

try {
    $rawInput = [Console]::In.ReadToEnd()
    $payload = $rawInput | ConvertFrom-Json -Depth 20
}
catch {
    Write-Output '{}'
    exit 0
}

$prompt = [string] $payload.prompt
$secretPatterns = @(
    '-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----',
    '\bsk-(?:proj-|ant-api\d{2}-)?[A-Za-z0-9_-]{20,}\b',
    '\bgh[pousr]_[A-Za-z0-9]{30,}\b',
    '\bgithub_pat_[A-Za-z0-9_]{40,}\b',
    '\bAKIA[0-9A-Z]{16}\b',
    '\bxox[baprs]-[A-Za-z0-9-]{20,}\b'
)

foreach ($pattern in $secretPatterns) {
    if ($prompt -cmatch $pattern) {
        [ordered]@{
            decision = 'block'
            reason = 'The prompt appears to contain a secret or private key. Remove or redact it before submitting.'
        } | ConvertTo-Json -Compress | Write-Output
        exit 0
    }
}

Write-Output '{}'
exit 0
