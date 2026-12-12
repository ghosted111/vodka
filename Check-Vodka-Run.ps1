# Summary of one VODKA run: length, crash, FPS, GPU memory, RT drop-outs.
# Usage: Check-Vodka-Run.ps1            (the newest run log)
#        Check-Vodka-Run.ps1 <log file>
param([string]$Log)

$logs = Join-Path $PSScriptRoot 'logs'
if (-not (Test-Path (Join-Path $logs 'runs'))) { $logs = Join-Path $PSScriptRoot 'vodka-win64\logs' }
if (-not $Log) {
    $newest = Get-ChildItem (Join-Path $logs 'runs') -Filter 'run-*.log' -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if (-not $newest) { Write-Host "No run logs in $logs\runs yet."; exit 1 }
    $Log = $newest.FullName
}
$lines = Get-Content -LiteralPath $Log -Encoding UTF8 | ForEach-Object { $_ -replace "`e\[[0-9;]*m", '' }

function Stamp($line) {
    if ($line -match '\d{4}-\d\d-\d\dT(\d\d:\d\d:\d\d)') {
        return [datetime]::ParseExact($Matches[1], 'HH:mm:ss', $null)
    }
}
function Pct($sorted, $p) {
    if ($sorted.Count -eq 0) { return 0 }
    $sorted[[math]::Min($sorted.Count - 1, [math]::Floor($sorted.Count * $p))]
}

$stamped = $lines | Where-Object { $_ -match '^\d{4}-\d\d-\d\dT' }
$start = Stamp ($stamped | Select-Object -First 1)
$end = Stamp ($stamped | Select-Object -Last 1)
$length = if ($start -and $end) { $end - $start } else { $null }
if ($length -and $length.TotalSeconds -lt 0) { $length = $length.Add([timespan]::FromDays(1)) }

$build = $lines | Select-String -Pattern 'VODKA-BUILD-ID:([^;"]+)' | Select-Object -First 1 | ForEach-Object { $_.Matches.Groups[1].Value }
$mods = ($lines | Select-String -Pattern 'mod loaded.*?mod_name=(\S+)' | ForEach-Object { $_.Matches.Groups[1].Value }) -join ', '
$options = $lines | Select-String -Pattern 'options set: (.*)' | Select-Object -First 1 | ForEach-Object { $_.Matches.Groups[1].Value }

# FPS lines every ~5 s; more than 2000 draws a frame is gameplay (menus and
# loading draw fewer).
$fps = @(); $prep = @(); $draws = @(); $lowSpots = @()
foreach ($l in $lines) {
    if ($l -match '([\d.]+) fps, .*?\(([\d.]+) ms preparing.*?(\d+) draws/frame') {
        if ([int]$Matches[3] -gt 2000) {
            $fps += [double]$Matches[1]; $prep += [double]$Matches[2]; $draws += [int]$Matches[3]
            if ([double]$Matches[1] -lt 25) { $lowSpots += ('{0} {1} fps, {2} draws' -f (Stamp $l).ToString('HH:mm:ss'), $Matches[1], $Matches[3]) }
        }
    }
}
$fpsSorted = $fps | Sort-Object
$prepSorted = $prep | Sort-Object

# GPU memory (LARP_MEM_LOG=1).
$vram = @(); $budget = 0; $kept = @()
foreach ($l in $lines) {
    if ($l -match "card's own memory in use (\d+) of a budget of (\d+)") { $vram += [int]$Matches[1]; $budget = [int]$Matches[2] }
    if ($l -match 'kept mip textures (\d+)') { $kept += [int]$Matches[1] }
}

$refused = @($lines | Select-String -SimpleMatch 'host size is larger').Count
$crash = $lines | Select-String -Pattern 'unhandled exception (0x[0-9a-f]+) at (\S+)' | Select-Object -First 1
$dump = $lines | Select-String -Pattern 'crash dump written to (.*)' | Select-Object -First 1 | ForEach-Object { $_.Matches.Groups[1].Value }
$exit = $lines | Select-String -Pattern 'VODKA exited with code (-?\d+)' | Select-Object -Last 1 | ForEach-Object { $_.Matches.Groups[1].Value }

Write-Host ''
Write-Host "Run:     $(Split-Path $Log -Leaf)"
Write-Host "Build:   $build"
if ($length) { Write-Host ("Length:  {0}:{1:00} min ({2:HH:mm:ss} to {3:HH:mm:ss} UTC)" -f [int][math]::Floor($length.TotalMinutes), $length.Seconds, $start, $end) }
Write-Host "Mods:    $(if ($mods) { $mods } else { 'none' })"
if ($options) { Write-Host "Game:    $options" }
Write-Host ''
if ($fps.Count) {
    Write-Host ('FPS:     median {0}, worst 5% {1}, lowest {2}  ({3} samples of gameplay)' -f (Pct $fpsSorted 0.5), (Pct $fpsSorted 0.05), $fpsSorted[0], $fps.Count)
    Write-Host ('CPU prep per frame: median {0} ms, worst {1} ms; busiest {2} draws/frame' -f (Pct $prepSorted 0.5), $prepSorted[-1], ($draws | Measure-Object -Maximum).Maximum)
    if ($lowSpots.Count) {
        Write-Host "Dips under 25 fps ($($lowSpots.Count)):"
        $lowSpots | Select-Object -First 8 | ForEach-Object { Write-Host "   $_" }
    }
} else { Write-Host 'FPS:     no gameplay samples' }
if ($vram.Count) {
    $peak = ($vram | Measure-Object -Maximum).Maximum
    Write-Host ('GPU mem: peak {0:N1} GB of a {1:N1} GB budget ({2}%)' -f ($peak / 1024), ($budget / 1024), [math]::Round(100 * $peak / [math]::Max($budget, 1)))
    if ($kept.Count) { Write-Host ('Texture cache (kept): peak {0:N1} GB' -f (($kept | Measure-Object -Maximum).Maximum / 1024)) }
} else { Write-Host 'GPU mem: not logged (LARP_MEM_LOG=1 is off)' }
Write-Host "RT drop-outs (car shadows): $refused"
Write-Host ''
if ($crash) {
    Write-Host "CRASH:   $($crash.Matches.Groups[1].Value) at $($crash.Matches.Groups[2].Value) after $([int]$length.TotalMinutes) min" -ForegroundColor Red
    if ($crash.Matches.Groups[2].Value -like '*+0x3265ff9') { Write-Host '         (the known stack-corruption crash)' -ForegroundColor Red }
    if ($dump) { Write-Host "Dump:    $dump" -ForegroundColor Red }
} elseif ($exit -and $exit -ne '0') {
    Write-Host "Exited with code $exit (no crash report in the log)" -ForegroundColor Yellow
} else {
    Write-Host 'No crash.' -ForegroundColor Green
}
Write-Host ''
