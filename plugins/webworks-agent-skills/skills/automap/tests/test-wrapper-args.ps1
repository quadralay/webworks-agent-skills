<#
test-wrapper-args.ps1
Integration tests for Invoke-Automap.ps1 argument handling: wrapper option
parsing, pass-through fidelity, default flag injection, the explicit-target
requirement, the refusal of command lines AutoMap can't use, and exit codes.

Runs the wrapper as a child Windows PowerShell 5.1 process (the supported
baseline) against a stub executable that records the arguments it receives,
so no ePublisher installation is needed. The stub replays AutoMap's stderr
messages from STUB_STDERR.

Usage: powershell -ExecutionPolicy Bypass -File test-wrapper-args.ps1
Exit code: 0 if all assertions pass, 1 otherwise.
#>

$ErrorActionPreference = 'Stop'

$scriptDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$wrapper = Join-Path $scriptDir '..\scripts\Invoke-Automap.ps1'

# --- Sandbox: stub AutoMap + sample project files -------------------------

$work = Join-Path $env:TEMP ("automap-wrapper-test-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $work | Out-Null

$stub = Join-Path $work 'stub-automap.cmd'
Set-Content -LiteralPath $stub -Encoding Ascii -Value @'
@echo off
if not defined STUB_EXIT set STUB_EXIT=0
echo %* > "%STUB_OUT%"
if defined STUB_STDOUT echo %STUB_STDOUT%
if not defined STUB_STDERR goto done
>&2 echo %STUB_STDERR%
:done
exit /b %STUB_EXIT%
'@

$project = Join-Path $work 'sample.wep'
Set-Content -LiteralPath $project -Encoding Ascii -Value @'
<Project><Formats><Format TargetName="Target A"/><Format TargetName="Target B"/></Formats></Project>
'@

$job = Join-Path $work 'sample.waj'
Set-Content -LiteralPath $job -Encoding Ascii -Value @'
<Job name="Sample Job"><Targets><Target name="Target A" build="True"/><Target name="Target B" build="False"/></Targets></Job>
'@

$stationery = Join-Path $work 'sample.wxsp'
Set-Content -LiteralPath $stationery -Encoding Ascii -Value @'
<Project><Formats><Format TargetName="Target A"/></Formats></Project>
'@

$composition = Join-Path $work 'sample.wacj'
Set-Content -LiteralPath $composition -Encoding Ascii -Value @'
<CompositionJob name="Sample Composition" version="1.0"><Jobs><Job path="sample.waj" role="shell"/></Jobs><Destination name="Mirror"/></CompositionJob>
'@

$argsFile = Join-Path $work 'stub-args.txt'
$env:STUB_OUT = $argsFile
$env:STUB_EXIT = '0'

$script:Pass = 0
$script:Fail = 0

function Invoke-Wrapper {
    # Runs the wrapper in a child powershell.exe, returning combined output
    # and exit code.
    param([string[]]$WrapperArgs)

    Remove-Item -LiteralPath $env:STUB_OUT -ErrorAction SilentlyContinue
    # Under $ErrorActionPreference = 'Stop', PowerShell 5.1 turns redirected
    # native stderr lines into terminating NativeCommandErrors; relax while
    # the child runs.
    $previousEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & powershell -NoProfile -ExecutionPolicy Bypass -File $wrapper @WrapperArgs 2>&1 |
            ForEach-Object { $_.ToString() }
    }
    finally {
        $ErrorActionPreference = $previousEap
    }
    $stubArgs = ''
    if (Test-Path -LiteralPath $env:STUB_OUT) {
        $stubArgs = (Get-Content -LiteralPath $env:STUB_OUT -Raw).Trim()
    }
    return [pscustomobject]@{
        ExitCode = $LASTEXITCODE
        Output   = ($output -join "`n")
        StubArgs = $stubArgs
    }
}

function Assert {
    param([string]$Name, [bool]$Condition, [string]$Detail = '')

    if ($Condition) {
        $script:Pass++
        Write-Output "PASS: $Name"
    }
    else {
        $script:Fail++
        Write-Output "FAIL: $Name"
        if ($Detail) { Write-Output "      $Detail" }
    }
}

# --- Cases -----------------------------------------------------------------

# 1. Defaults injected before user args; build succeeds.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', $project)
Assert 'defaults: exit 0' ($r.ExitCode -eq 0) $r.Output
Assert 'defaults: -n injected' ($r.StubArgs -match '(^| )-n( |$)') $r.StubArgs
Assert 'defaults: --skip-reports injected' ($r.StubArgs -match '--skip-reports') $r.StubArgs
Assert 'defaults: injected flags precede user args' ($r.StubArgs -match '^-n --skip-reports ') $r.StubArgs
Assert 'defaults: quoted target survives' ($r.StubArgs -match '"Target A"') $r.StubArgs
Assert 'defaults: info line reported' ($r.Output -match '\[INFO\] Applied default flags: -n --skip-reports') $r.Output
Assert 'defaults: success line reported' ($r.Output -match '\[SUCCESS\] Build completed in \d+s') $r.Output

# 2. Already-present flags are not duplicated.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-n', '--skip-reports', '-t', 'Target A', $project)
Assert 'no duplicates: single -n' (@([regex]::Matches($r.StubArgs, '(^| )-n( |$)')).Count -eq 1) $r.StubArgs
Assert 'no duplicates: single --skip-reports' (@([regex]::Matches($r.StubArgs, '--skip-reports')).Count -eq 1) $r.StubArgs

# 3. Deploy intent suppresses -n but not --skip-reports.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', '-d', (Join-Path $work 'deploy'), $project)
Assert 'deploy intent: no -n injected' (-not ($r.StubArgs -match '(^| )-n( |$)')) $r.StubArgs
Assert 'deploy intent: --skip-reports still injected' ($r.StubArgs -match '--skip-reports') $r.StubArgs

# --destination redirects the deploy; -n would suppress the deploy asked for.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', '--destination', 'ProductionMirror', $project)
Assert 'deploy intent (--destination): no -n injected' (-not ($r.StubArgs -match '(^| )-n( |$)')) $r.StubArgs
Assert 'deploy intent (--destination): --skip-reports still injected' ($r.StubArgs -match '--skip-reports') $r.StubArgs

$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', '--destination=ProductionMirror', $project)
Assert 'deploy intent (--destination=): no -n injected' (-not ($r.StubArgs -match '(^| )-n( |$)')) $r.StubArgs

# --dryrun rehearses the deploy; -n would leave nothing to rehearse.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', '--dryrun', $project)
Assert 'deploy intent (--dryrun): no -n injected' (-not ($r.StubArgs -match '(^| )-n( |$)')) $r.StubArgs
Assert 'deploy intent (--dryrun): --skip-reports still injected' ($r.StubArgs -match '--skip-reports') $r.StubArgs

# 4. -NoDefaults: verbatim pass-through, no injection, no target requirement.
$r = Invoke-Wrapper @('-ExePath', $stub, '-NoDefaults', '--', $project)
Assert '-NoDefaults: exit 0' ($r.ExitCode -eq 0) $r.Output
Assert '-NoDefaults: nothing injected' ($r.StubArgs -eq ('"' + $project + '"') -or $r.StubArgs -eq $project) $r.StubArgs

# 5. Explicit-target requirement: no -t and no waiver fails with target list.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', $project)
Assert 'target guard: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'target guard: lists targets' (($r.Output -match 'Target A') -and ($r.Output -match 'Target B')) $r.Output
Assert 'target guard: AutoMap not invoked' ($r.StubArgs -eq '') $r.StubArgs

# 6. Job files list enabled markers in the guard message.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', $job)
Assert 'job guard: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'job guard: enabled marker' ($r.Output -match 'Target A \(enabled\)') $r.Output

# 7. -AllTargets waives only the target requirement; defaults still apply.
$r = Invoke-Wrapper @('-ExePath', $stub, '-AllTargets', '--', $job)
Assert '-AllTargets: exit 0' ($r.ExitCode -eq 0) $r.Output
Assert '-AllTargets: defaults still injected' ($r.StubArgs -match '^-n --skip-reports ') $r.StubArgs

# 8. Wrapper options are not recognized after the -- separator.
$r = Invoke-Wrapper @('-ExePath', $stub, '-AllTargets', '--', '-NoDefaults', $project)
Assert 'post-separator: -NoDefaults forwarded verbatim' ($r.StubArgs -match '-NoDefaults') $r.StubArgs

# 9. Missing project file: exit 4.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'X', (Join-Path $work 'missing.wep'))
Assert 'missing file: exit 4' ($r.ExitCode -eq 4) $r.Output

# 10. No project file argument at all: exit 2.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'X')
Assert 'no project file: exit 2' ($r.ExitCode -eq 2) $r.Output

# 11. Build failure: stub exit code surfaces as wrapper exit 1.
$env:STUB_EXIT = '7'
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', $project)
$env:STUB_EXIT = '0'
Assert 'build failure: exit 1' ($r.ExitCode -eq 1) $r.Output
Assert 'build failure: reported with code' ($r.Output -match '\[ERROR\] Build failed with exit code 7') $r.Output

# 12. -ExePath without a value: exit 2.
$r = Invoke-Wrapper @('-ExePath')
Assert 'dangling -ExePath: exit 2' ($r.ExitCode -eq 2) $r.Output

# 13. Composition job (.wacj): recognized, native semantics, no target guard.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '--dryrun', $composition)
Assert 'wacj: exit 0' ($r.ExitCode -eq 0) $r.Output
Assert 'wacj: nothing injected' (-not ($r.StubArgs -match '(^| )-n( |$)') -and -not ($r.StubArgs -match '--skip-reports')) $r.StubArgs
Assert 'wacj: --dryrun forwarded verbatim' ($r.StubArgs -match '--dryrun') $r.StubArgs
Assert 'wacj: native-semantics info line' ($r.Output -match '\[INFO\] Composition job \(\.wacj\)') $r.Output

# 14. Composition job with explicit -NoDefaults: no redundant info line.
$r = Invoke-Wrapper @('-ExePath', $stub, '-NoDefaults', '--', $composition)
Assert 'wacj -NoDefaults: exit 0' ($r.ExitCode -eq 0) $r.Output
Assert 'wacj -NoDefaults: no info line' (-not ($r.Output -match '\[INFO\] Composition job')) $r.Output

# 15. Composition log scan: <job name>-log.txt beside the .wacj is summarized.
$compositionLog = Join-Path $work 'Sample Composition-log.txt'
Set-Content -LiteralPath $compositionLog -Encoding Ascii -Value @'
Composition job 'Sample Composition' started.
[WARN] parcel 'Extra' has no descriptor; omitted.
[ERROR] Destination 'Mirror' is not defined in deploy.prefs, the --deploysettings overlay, or inline in the composition job.
'@
$r = Invoke-Wrapper @('-ExePath', $stub, '--', $composition)
Assert 'wacj log scan: counts reported' ($r.Output -match '\[ERROR\] 1 warning\(s\), 1 error\(s\) in Sample Composition-log\.txt') $r.Output
Assert 'wacj log scan: exit code unaffected' ($r.ExitCode -eq 0) $r.Output
Remove-Item -LiteralPath $compositionLog -ErrorAction SilentlyContinue

# 16. Workspace command: no project file needed, nothing injected, and the
#     CLI's stdout (the command's result) is relayed.
$env:STUB_STDOUT = "Docs`tD:\Docs\Jobs`tD:\Docs\Staging"
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '--listworkspaces')
Assert 'workspace list: exit 0' ($r.ExitCode -eq 0) $r.Output
Assert 'workspace list: forwarded verbatim, nothing injected' ($r.StubArgs -eq '--listworkspaces') $r.StubArgs
Assert 'workspace list: stdout relayed' ($r.Output -match "Docs`tD:\\Docs\\Jobs`tD:\\Docs\\Staging") $r.Output
Assert 'workspace list: no build lines' (-not ($r.Output -match '\[SUCCESS\]|\[INFO\]|No project or job file')) $r.Output
Remove-Item Env:\STUB_STDOUT -ErrorAction SilentlyContinue

# 17. --addworkspace with its folders, and --removeworkspace in the
#     space-separated form, reach the CLI as given.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '--addworkspace=Docs', '--workspacejobs=D:\Docs\Jobs', '--workspacestaging=D:\Docs\Staging')
Assert 'workspace add: exit 0' ($r.ExitCode -eq 0) $r.Output
Assert 'workspace add: forwarded verbatim' ($r.StubArgs -eq '--addworkspace=Docs --workspacejobs=D:\Docs\Jobs --workspacestaging=D:\Docs\Staging') $r.StubArgs
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '--removeworkspace', 'Docs')
Assert 'workspace remove: forwarded verbatim' ($r.StubArgs -eq '--removeworkspace Docs') $r.StubArgs

# 18. A companion option alone is still a workspace command: the CLI, not
#     the wrapper, reports what is missing.
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '--workspacejobs=D:\Docs\Jobs')
Assert 'workspace companion: AutoMap invoked' ($r.StubArgs -eq '--workspacejobs=D:\Docs\Jobs') $r.StubArgs

# 19. A refused workspace command: CLI exit code surfaces as wrapper exit 1.
$env:STUB_EXIT = '1'
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '--addworkspace=Docs', '--workspacejobs=D:\Other', '--workspacestaging=D:\Docs\Staging')
$env:STUB_EXIT = '0'
Assert 'workspace refused: exit 1' ($r.ExitCode -eq 1) $r.Output
Assert 'workspace refused: reported with code' ($r.Output -match '\[ERROR\] Workspace command failed with exit code 1') $r.Output

# 20. A Stationery (.wxsp) is refused before launch: AutoMap would build
#     nothing and exit 1 (2027.1+) or 0 (through 2026.1). -NoDefaults does
#     not waive the refusal.
$r = Invoke-Wrapper @('-ExePath', $stub, '-NoDefaults', '--', $stationery)
Assert 'wxsp: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'wxsp: explained' ($r.Output -match '\[ERROR\] AutoMap does not build a Stationery \(\.wxsp\)') $r.Output
Assert 'wxsp: AutoMap not invoked' ($r.StubArgs -eq '') $r.StubArgs

# 21. More than one file is refused before launch: AutoMap would build
#     nothing and exit 1 (2027.1+) or 0 (through 2026.1).
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', $project, $job)
Assert 'two files: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'two files: explained' ($r.Output -match '\[ERROR\] AutoMap runs one job or project file at a time; got 2') $r.Output
Assert 'two files: AutoMap not invoked' ($r.StubArgs -eq '') $r.StubArgs

# 22. AutoMap reports an unknown long option and exits 0 (through 2026.1):
#     the wrapper relays the line and fails the run instead of reporting
#     success.
$env:STUB_STDERR = 'error:  unknown option specified (--all-targets)'
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', '--all-targets', $project)
Assert 'unknown long option: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'unknown long option: AutoMap line relayed' ($r.Output -match 'error:  unknown option specified \(--all-targets\)') $r.Output
Assert 'unknown long option: explained' ($r.Output -match '\[ERROR\] AutoMap rejected an unknown option') $r.Output
Assert 'unknown long option: no success line' (-not ($r.Output -match '\[SUCCESS\]')) $r.Output

# 23. The short-option form, under -NoDefaults too.
$env:STUB_STDERR = "error:  unknown option 'x' specified."
$r = Invoke-Wrapper @('-ExePath', $stub, '-NoDefaults', '--', '-cx', $project)
Assert 'unknown short option: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'unknown short option: explained' ($r.Output -match '\[ERROR\] AutoMap rejected an unknown option') $r.Output

# 24. An option that takes a value before the end of a bundle.
$env:STUB_STDERR = "error:  invalid option combination 'tc'"
$r = Invoke-Wrapper @('-ExePath', $stub, '-NoDefaults', '--', $project, '-tc')
Assert 'invalid combination: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'invalid combination: AutoMap line relayed' ($r.Output -match "error:  invalid option combination 'tc'") $r.Output
Assert 'invalid combination: explained' ($r.Output -match '\[ERROR\] AutoMap rejected an option combination') $r.Output
Assert 'invalid combination: no success line' (-not ($r.Output -match '\[SUCCESS\]')) $r.Output

# 25. The same line with AutoMap's exit code 1 (2027.1+): still exit 2, not
#     the exit 1 of a failed build.
$env:STUB_EXIT = '1'
$r = Invoke-Wrapper @('-ExePath', $stub, '-NoDefaults', '--', $project, '-tc')
$env:STUB_EXIT = '0'
Assert 'invalid combination, AutoMap exit 1: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'invalid combination, AutoMap exit 1: no build failure line' (-not ($r.Output -match 'Build failed')) $r.Output

# 26. AutoMap finds no file (here an option took the file as its value)
#     and exits 0 (through 2026.1).
$env:STUB_STDERR = 'No job or project file specified'
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', '-s', $project)
Assert 'no file run: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'no file run: explained' ($r.Output -match '\[ERROR\] AutoMap found no job or project file to run') $r.Output
Assert 'no file run: no success line' (-not ($r.Output -match '\[SUCCESS\]')) $r.Output

# 27. A workspace command with an unknown option fails the same way.
$env:STUB_STDERR = 'error:  unknown option specified (--bogus)'
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '--listworkspaces', '--bogus')
Assert 'workspace unknown option: exit 2' ($r.ExitCode -eq 2) $r.Output
Assert 'workspace unknown option: explained' ($r.Output -match '\[ERROR\] AutoMap rejected an unknown option') $r.Output

# 28. Other stderr lines (AutoMap's own [ERROR] log lines) pass through and
#     leave the result to the exit code.
$env:STUB_STDERR = '[ERROR] Some document could not be read.'
$r = Invoke-Wrapper @('-ExePath', $stub, '--', '-t', 'Target A', $project)
Assert 'other stderr: relayed' ($r.Output -match '\[ERROR\] Some document could not be read\.') $r.Output
Assert 'other stderr: exit code decides' (($r.ExitCode -eq 0) -and ($r.Output -match '\[SUCCESS\]')) $r.Output
Remove-Item Env:\STUB_STDERR -ErrorAction SilentlyContinue

# --- Results ---------------------------------------------------------------

Remove-Item -Recurse -Force -LiteralPath $work -ErrorAction SilentlyContinue
Remove-Item Env:\STUB_OUT -ErrorAction SilentlyContinue
Remove-Item Env:\STUB_EXIT -ErrorAction SilentlyContinue
Remove-Item Env:\STUB_STDOUT -ErrorAction SilentlyContinue
Remove-Item Env:\STUB_STDERR -ErrorAction SilentlyContinue

Write-Output ''
Write-Output "Results: $($script:Pass) passed, $($script:Fail) failed"

if ($script:Fail -eq 0) { exit 0 } else { exit 1 }
