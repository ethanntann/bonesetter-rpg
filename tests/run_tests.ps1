# Runs the regression suite and prints its results. Each part of it (see _parts in regression_test.gd)
# runs in a copy of the game of its own, several at a time.
#   .\tests\run_tests.ps1                       everything
#   .\tests\run_tests.ps1 -Changed              only the parts for what has changed since they last passed
#   .\tests\run_tests.ps1 -Only modesty,hip     only these parts
#   .\tests\run_tests.ps1 -List                 the parts there are
#   ... -Real        in real time, as the game is played (several minutes)
#   ... -OddModel    as if on a very different character model (see tests/run_regression.gd)
param([switch]$Changed, [string[]]$Only = @(), [switch]$List, [switch]$Real, [switch]$OddModel, [int]$Copies = 6,
      [string]$Godot = "C:\Users\User\Desktop\Godot_v4.7.2-stable_mono_win64\Godot.exe.exe")
$project = Split-Path -Parent $PSScriptRoot
$stampPath = Join-Path $project ".godot\tests_passed.json"   # what each part last passed with
$suiteText = [IO.File]::ReadAllText((Join-Path $PSScriptRoot "regression_test.gd"))

# the parts, the longest first (so no long one is left to run alone at the end)
$long = @("tutorial", "bodies", "dislocation", "visit1", "music", "small")
$names = @([regex]::Matches($suiteText, '"(\w+)": _part_\w+,|"(tutorial)": _tutorial_run') | ForEach-Object { $_.Groups[1].Value + $_.Groups[2].Value })
$parts = @($long | Where-Object { $names -contains $_ }) + @($names | Where-Object { $long -notcontains $_ })
if ($List) { $names -join ", "; exit 0 }

# which parts a file's change can break: the first pattern that matches it. Anything not listed here
# (the patient, the hands, the treatment, a new file...) is for every part.
$breaks = @(
    @("^(tools|docs|prototypes)/|^\.|^tests/(showcase|run_tests)|^main\.tscn$", "none"),
    @("^tests/tutorial_text_fixture\.json$|^game/tutorial\.gd$|^ui/tutorial_", "tutorial"),
    @("^data/(tutorial_text|patient_lines)\.json$", "none"),     # (words: the tests read their own copy)
    @("^game/modesty\.gd$|^game/(moon_window|head_pillow)\.gd$", "modesty,start"),
    @("^game/melody\.gd$", "music"),
    @("^game/reflex", "reflexes,kinds,visit1,midback,tutorial"),
    @("^ui/reflex_", "reflexes,kinds,tutorial"),
    @("^game/reduction\.gd$", "dislocation,hip,tutorial"),
    @("^game/body_weight_thrust\.gd$", "midback,lowback,pelvis,anywhere,tutorial"),
    @("^game/roll_", "hurting,midback,arms,tutorial"),
    @("^game/(court_day|main_demos)\.gd$|^ui/(demo_menu|title_screen|end_screen|end_text|card_text|result_card|name_reveal|pause_menu|scroll_|case_scroll)", "day,visit1,hurting,opening,tutorial"),
    @("^game/(death_scene|overstretch|inflammation)\.gd$", "hurting,visit1,modesty"),
    @("^ui/(fps_counter|vignette|flick_streak|impact_masks|screen_effects|world_pops|glow_text)\.gd$|^util/glow\.gd$", "visit1,tutorial"),
    @("^(ui/speech_bubble|autoload/sfx)\.gd$", "start,visit1,music,bodies"),
    @("^data/patient_generator\.gd$", "day,bodies,reflexes,opening,tutorial")
)

function Get-TextHash([string]$text) {
    $md5 = [Security.Cryptography.MD5]::Create()
    [BitConverter]::ToString($md5.ComputeHash([Text.Encoding]::UTF8.GetBytes($text))).Replace("-", "")
}

# what each part depends on, as one hash a part: the files whose change can break it, and its own checks
function Get-PartHashes {
    $uses = @{}
    foreach ($p in $parts) { $uses[$p] = New-Object Text.StringBuilder }
    $prefix = $project.Length + 1
    $files = Get-ChildItem $project -Directory | Where-Object { $_.Name -notmatch '^\.|^(tools|docs|prototypes)$' } |
        ForEach-Object { Get-ChildItem $_.FullName -Recurse -File -Include *.gd, *.tscn, *.tres, *.json }
    $files = @($files) + @(Get-Item (Join-Path $project "project.godot"))
    foreach ($f in ($files | Sort-Object FullName)) {
        $rel = $f.FullName.Substring($prefix).Replace("\", "/")
        if ($rel -eq "tests/regression_test.gd") { continue }
        $which = $parts
        foreach ($b in $breaks) { if ($rel -match $b[0]) { $which = @($b[1].Split(",")); break } }
        if ($which[0] -eq "none") { continue }
        $h = Get-TextHash ([IO.File]::ReadAllText($f.FullName))
        foreach ($p in $which) { if ($uses.ContainsKey($p)) { [void]$uses[$p].Append("$rel $h;") } }
    }
    # the suite itself: a part's own function is that part's; everything shared is for every part
    $shared = New-Object Text.StringBuilder
    foreach ($block in [regex]::Split($suiteText, '(?m)^(?=func )')) {
        $name = [regex]::Match($block, '^func (?:_part_)?(\w+)').Groups[1].Value
        if ($name -eq "_tutorial_run") { $name = "tutorial" }
        if ($block -match '^func (_part_|_tutorial_run)' -and $uses.ContainsKey($name)) { [void]$uses[$name].Append($block) }
        else { [void]$shared.Append($block) }
    }
    $hashes = @{}
    foreach ($p in $parts) { $hashes[$p] = Get-TextHash ($uses[$p].ToString() + $shared.ToString()) }
    $hashes
}

# every part's last passing hash, if there is one (kept apart for the odd model)
$mode = if ($OddModel) { "odd" } else { "normal" }
$passed = @{}
if (Test-Path $stampPath) { (Get-Content $stampPath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $passed[$_.Name] = $_.Value } }
$hashes = Get-PartHashes

$run = $parts
if ($Only.Count -gt 0) {
    $asked = @($Only | ForEach-Object { $_.Split(",") } | Where-Object { $_ })
    $unknown = @($asked | Where-Object { $parts -notcontains $_ })
    if ($unknown.Count -gt 0) { "No part called $($unknown -join ', '). They are: $($names -join ', ')"; exit 2 }
    $run = @($parts | Where-Object { $asked -contains $_ })
} elseif ($Changed) {
    $run = @($parts | Where-Object { $passed["$mode $_"] -ne $hashes[$_] })
    if ($run.Count -eq 0) { "Nothing has changed since every part last passed."; exit 0 }
    "Running: $($run -join ', ')"
}

$env:BONESETTER_ODD_MODEL = if ($OddModel) { "1" } else { $null }
$arguments = @("--headless", "--path", "`"$project`"", "res://tests/regression.tscn")
if (-not $Real) { $arguments = @("--fixed-fps", "60") + $arguments }
$out = Join-Path ([IO.Path]::GetTempPath()) "bonesetter_tests_$PID"
New-Item -ItemType Directory -Force $out | Out-Null
$clock = [Diagnostics.Stopwatch]::StartNew()
$waiting = New-Object Collections.Queue (, $run)
$running = @()
$good = 0; $bad = 0
while ($waiting.Count -gt 0 -or $running.Count -gt 0) {
    while ($waiting.Count -gt 0 -and $running.Count -lt $Copies) {
        $part = $waiting.Dequeue()
        $env:BONESETTER_ONLY = $part
        $process = Start-Process $Godot -ArgumentList $arguments -PassThru -WindowStyle Hidden `
            -RedirectStandardOutput "$out\$part.txt" -RedirectStandardError "$out\$part.err.txt"
        $running += [pscustomobject]@{ Part = $part; Process = $process }
    }
    Start-Sleep -Milliseconds 100
    $done = @($running | Where-Object { $_.Process.HasExited })
    $running = @($running | Where-Object { $done -notcontains $_ })
    foreach ($r in $done) {
        $r.Process.WaitForExit()
        $text = @(Get-Content "$out\$($r.Part).txt" -Encoding UTF8) + @(Get-Content "$out\$($r.Part).err.txt" -Encoding UTF8)
        $result = [regex]::Match(($text -join "`n"), 'REGRESSION: (\d+) passed, (\d+) failed')
        $wrong = @($text | Where-Object { $_ -match '^FAIL|SCRIPT ERROR|Parse Error' })
        if (-not $result.Success) { $wrong += "FAIL  it stopped before the end" }
        $good += [int]("0" + $result.Groups[1].Value)
        $bad += [Math]::Max([int]("0" + $result.Groups[2].Value), [int]($wrong.Count -gt 0))
        if ($wrong.Count -gt 0) { "$($r.Part):"; $wrong | Select-Object -Unique | ForEach-Object { "  $_" }; $passed.Remove("$mode $($r.Part)") }
        elseif (-not $Real) { $passed["$mode $($r.Part)"] = $hashes[$r.Part] }
    }
}
Remove-Item Env:BONESETTER_ONLY, Env:BONESETTER_ODD_MODEL -ErrorAction SilentlyContinue
Remove-Item $out -Recurse -Force
[IO.File]::WriteAllText($stampPath, ($passed | ConvertTo-Json))
"REGRESSION: $good passed, $bad failed, in $($run.Count) parts ($([int]$clock.Elapsed.TotalSeconds) s)"
exit ([int]($bad -gt 0))
