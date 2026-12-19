param([string]$Relay = '')
$ErrorActionPreference = 'Stop'
$given = $Relay.Trim()
if (-not $given) {
    $file = Join-Path (Split-Path -Parent $PSScriptRoot) 'build/relay-server.txt'
    if (Test-Path -LiteralPath $file -PathType Leaf) {
        foreach ($line in [IO.File]::ReadAllLines($file)) {
            $text = $line.Trim()
            if ($text -and -not $text.StartsWith('#')) { $given = $text; break }
        }
    }
}
if (-not $given -or $given -eq 'off') { return '' }
if ($given.Length -gt 120 -or $given -notmatch '^(?:[A-Za-z0-9][A-Za-z0-9.-]*|\[[0-9A-Fa-f:.]+\])(?::(\d{1,5}))?$') {
    throw "Not a relay server (host or host:port): $given"
}
if ($Matches[1] -and ([int]$Matches[1] -lt 1 -or [int]$Matches[1] -gt 65535)) { throw "Not a port: $given" }
return $given
