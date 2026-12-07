# Verifies the imagegen MCP target follows the local/server selection (PowerShell launchers).
. (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "lib.ps1")
$env:LL_TEST_SQUIRE_IP = "10.9.9.9"

$cop = Join-Path $PS_REPO "scripts\copilot-local.ps1"

$roster = Join-Path $PS_REPO "scripts\local-models.json"
Invoke-LauncherPs1 -Src $cop -Providers "local,server" -Inputs @("2", "11") -LocalRoster $roster
Assert-Eq "copilot experimental model" $true ($script:PS_LAST_OUT -like "*CAPTURE model=qwen3:8b*imagegen=on*")
Assert-Eq "copilot experimental port" $true ($script:PS_LAST_OUT -like "*IMAGEGEN_PORT=8002*")
Assert-Eq "copilot experimental backend" $true ($script:PS_LAST_OUT -like "*IMAGEGEN_BACKEND=qwen-image-2.1-turbo*")
Invoke-LauncherPs1 -Src $cop -Providers "local,server" -Inputs @("1", "7") -LocalRoster $roster
Assert-Eq "copilot production port" $true ($script:PS_LAST_OUT -like "*IMAGEGEN_PORT=8001*")
Assert-Eq "copilot production backend" $true ($script:PS_LAST_OUT -like "*IMAGEGEN_BACKEND=hidream-o1*")
Invoke-LauncherPs1 -Src $cop -Providers "local,server" -Inputs @("3", "5") -LocalRoster $roster
Assert-Eq "copilot server port" $true ($script:PS_LAST_OUT -like "*IMAGEGEN_PORT=8001*")

# Local image profiles must restrict the tool set so the 8B model's ~24K prompt cap is not consumed by
# static tool definitions. Other profiles keep the full tool set.
function Get-LastArgv { @($script:PS_LAST_OUT -split "`n" | Where-Object { $_ -like 'ARGV_ITEM=*' } | ForEach-Object { ($_ -replace '^ARGV_ITEM=', '').TrimEnd("`r") }) }
function Get-AvailableTools($argv) {
    $start = [array]::IndexOf($argv, '--available-tools')
    if ($start -lt 0) { return @() }
    $tools = @()
    for ($i = $start + 1; $i -lt $argv.Count -and -not $argv[$i].StartsWith('--'); $i++) { $tools += $argv[$i] }
    $tools
}

Invoke-LauncherPs1 -Src $cop -Providers "local,server" -Inputs @("1", "7") -LocalRoster $roster
$argv = Get-LastArgv
$tools = Get-AvailableTools $argv
Assert-Eq "hidream image profile disables built-in MCPs" $true ($argv -contains '--disable-builtin-mcps')
Assert-Eq "hidream image profile tool set" "view,create,powershell,imagegen-mcp-generate_image,imagegen-mcp-imagegen_status" ($tools -join ',')
Assert-Eq "hidream image profile keeps git safety" $true ($argv -contains '--deny-tool=shell(git commit)')

Invoke-LauncherPs1 -Src $cop -Providers "local,server" -Inputs @("2", "11") -LocalRoster $roster
$tools = Get-AvailableTools (Get-LastArgv)
Assert-Eq "qwen image profile adds edit tool" $true ($tools -contains 'imagegen-mcp-edit_image')

Invoke-LauncherPs1 -Src $cop -Providers "local,server" -Inputs @("1", "1") -LocalRoster $roster
$argv = Get-LastArgv
Assert-Eq "coding profile keeps full tool set" $false ($argv -contains '--available-tools')
Assert-Eq "coding profile keeps built-in MCPs" $false ($argv -contains '--disable-builtin-mcps')

Invoke-LauncherPs1 -Src $cop -Providers "local,server" -Inputs @("3", "5") -LocalRoster $roster
$argv = Get-LastArgv
Assert-Eq "server profile keeps full tool set" $false ($argv -contains '--available-tools')
if (PS-Summary "imagegen-context-ps") { exit 0 } else { exit 1 }
