# Runs the regression suite and prints its results.
#   .\tests\run_tests.ps1          fast: the game runs as fast as it can (about a minute)
#   .\tests\run_tests.ps1 -Real    in real time, as the game is played (several minutes): the full check
#   .\tests\run_tests.ps1 -OddModel   as if on a very different character model (see tests/run_regression.gd)
param([switch]$Real, [switch]$OddModel, [string]$Godot = "C:\Users\User\Desktop\Godot_v4.7.2-stable_mono_win64\Godot.exe.exe")
$project = Split-Path -Parent $PSScriptRoot
if ($OddModel) { $env:BONESETTER_ODD_MODEL = "1" } else { Remove-Item Env:BONESETTER_ODD_MODEL -ErrorAction SilentlyContinue }
$speed = @()
if (-not $Real) { $speed = @("--fixed-fps", "60") }
$jobs = foreach ($scene in @("regression")) {
    Start-Job -ArgumentList $Godot, $project, $scene, $speed -ScriptBlock {
        param($godot, $project, $scene, $speed)
        & $godot --headless @speed --path $project "res://tests/$scene.tscn" 2>&1 |
            Select-String -Pattern "^FAIL|REGRESSION:|SCRIPT ERROR" | ForEach-Object { $_.Line }
    }
}
$jobs | Wait-Job | Receive-Job
$jobs | Remove-Job
