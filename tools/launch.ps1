param([string]$Godot = $env:GODOT)
$ErrorActionPreference = 'Stop'
try {
    $engine = & (Join-Path $PSScriptRoot 'find-godot.ps1') -Godot $Godot
    if ($engine -match '_console\.exe$') {
        $guiEngine = $engine -replace '_console\.exe$', '.exe'
        if (-not (Test-Path -LiteralPath $guiEngine -PathType Leaf)) {
            throw "Godot GUI executable not found: $guiEngine"
        }
        $engine = $guiEngine
    }
    $projectRoot = Split-Path -Parent $PSScriptRoot
    $arguments = @('--path', ('"{0}"' -f $projectRoot))
    $relay = & (Join-Path $PSScriptRoot 'relay-server.ps1')
    if ($relay) { $arguments += @('--', "--relay=$relay") }
    Start-Process -FilePath $engine -ArgumentList $arguments -WorkingDirectory $projectRoot -WindowStyle Normal | Out-Null
    exit 0
} catch {
    Add-Type -AssemblyName System.Windows.Forms
    [System.Windows.Forms.MessageBox]::Show($_.Exception.Message, 'Game launch failed') | Out-Null
    exit 1
}
