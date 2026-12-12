[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$Message,

    [string]$Details = "",

    [string[]]$Paths = @(),

    [switch]$NoPush
)

$ErrorActionPreference = 'Stop'
$env:GIT_TERMINAL_PROMPT = '0'
$script:RepoRoot = $null

trap {
    Write-Output 'RESULT=error'
    Write-Output ('ERROR=' + ($_.Exception.Message -replace "`r?`n", ' | '))
    exit 1
}

function Invoke-Native {
    param([string[]]$Arguments)

    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $code = 1
    $output = @()

    try {
        $output = & git @Arguments 2>&1
        $code = $LASTEXITCODE
    } catch {
        $output = @($_.Exception.Message)
    } finally {
        $ErrorActionPreference = $previous
    }

    return [PSCustomObject]@{
        Code   = $code
        Output = (($output | ForEach-Object { $_.ToString() }) -join "`n").Trim()
    }
}

function Invoke-Git {
    param(
        [string[]]$Arguments,
        [switch]$AllowFailure
    )

    $result = Invoke-Native -Arguments (@('-C', $script:RepoRoot) + $Arguments)

    if ($result.Code -ne 0 -and -not $AllowFailure) {
        throw "git $($Arguments -join ' ') failed with exit code $($result.Code)`n$($result.Output)"
    }

    return $result
}

function Write-Result {
    param([string]$Name, [string]$Value)
    Write-Output ("{0}={1}" -f $Name, $Value)
}

function Find-SensitiveFiles {
    param([string[]]$Files)

    $patterns = @(
        '(^|/)\.env($|\.)',
        '(^|/)\.envrc$',
        '(^|/)id_(rsa|dsa|ecdsa|ed25519)(\.|$)',
        '\.(pem|key|pfx|p12|jks|keystore)$',
        '(^|/)credentials(\.(json|ya?ml|txt|ini|toml|xml))?$',
        '(^|/)(secret|secrets)(\.(json|ya?ml|txt|ini|toml|xml))?$',
        '(^|/)\.(npmrc|pypirc|netrc|git-credentials)$',
        '(^|/)\.ssh/'
    )

    $hits = @()
    foreach ($file in $Files) {
        if ([string]::IsNullOrWhiteSpace($file)) { continue }
        $name = [System.IO.Path]::GetFileName($file)
        if ($name -match '^\.env\.(example|sample|template)$') { continue }
        if ($name -match '\.pub$') { continue }

        foreach ($pattern in $patterns) {
            if ($file -match $pattern) {
                $hits += $file
                break
            }
        }
    }
    return $hits
}

if ([string]::IsNullOrWhiteSpace($Message)) {
    Write-Result 'RESULT' 'invalid_message'
    Write-Result 'ERROR' 'Commit message is empty.'
    exit 1
}

$gitVersion = Invoke-Native -Arguments @('--version')
if ($gitVersion.Code -ne 0) {
    Write-Result 'RESULT' 'git_not_found'
    Write-Result 'ERROR' 'Git is not installed or not on PATH.'
    exit 1
}

$root = Invoke-Native -Arguments @('rev-parse', '--show-toplevel')
if ($root.Code -ne 0) {
    Write-Result 'RESULT' 'not_a_repository'
    Write-Result 'ERROR' 'Current directory is not inside a Git repository.'
    exit 1
}
$script:RepoRoot = ($root.Output -split "`n")[0].Trim()

foreach ($ref in @('MERGE_HEAD', 'CHERRY_PICK_HEAD', 'REVERT_HEAD', 'REBASE_HEAD')) {
    $check = Invoke-Git -Arguments @('rev-parse', '-q', '--verify', $ref) -AllowFailure
    if ($check.Code -eq 0) {
        Write-Result 'RESULT' 'operation_in_progress'
        Write-Result 'ERROR' "$ref exists. Finish or abort the operation before auto-commit."
        exit 1
    }
}

$gitDir = (Invoke-Git -Arguments @('rev-parse', '--git-dir')).Output
if (-not [System.IO.Path]::IsPathRooted($gitDir)) {
    $gitDir = Join-Path $script:RepoRoot $gitDir
}
foreach ($dirName in @('rebase-merge', 'rebase-apply')) {
    if (Test-Path -LiteralPath (Join-Path $gitDir $dirName)) {
        Write-Result 'RESULT' 'operation_in_progress'
        Write-Result 'ERROR' "$dirName exists. Finish or abort the rebase before auto-commit."
        exit 1
    }
}

$unmerged = Invoke-Git -Arguments @('diff', '--name-only', '--diff-filter=U')
if (-not [string]::IsNullOrWhiteSpace($unmerged.Output)) {
    $unmergedList = @($unmerged.Output -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    Write-Result 'RESULT' 'unmerged_files'
    Write-Result 'ERROR' ('Unmerged files: ' + ($unmergedList -join ', '))
    exit 1
}

if ($Paths.Count -gt 0) {
    $resolvedPaths = @()
    foreach ($path in $Paths) {
        if ([System.IO.Path]::IsPathRooted($path)) {
            $resolvedPaths += $path
        } else {
            $resolvedPaths += (Join-Path (Get-Location).Path $path)
        }
    }
    Invoke-Git -Arguments (@('add', '--') + $resolvedPaths) | Out-Null
} else {
    $changed = @()
    $changed += (Invoke-Git -Arguments @('diff', '--name-only')).Output -split "`n"
    $changed += (Invoke-Git -Arguments @('diff', '--cached', '--name-only')).Output -split "`n"
    $changed += (Invoke-Git -Arguments @('ls-files', '--others', '--exclude-standard')).Output -split "`n"
    $changed = @($changed | ForEach-Object { $_.Trim() } | Where-Object { $_ })

    $sensitive = @(Find-SensitiveFiles -Files $changed)
    if ($sensitive.Count -gt 0) {
        Write-Result 'RESULT' 'sensitive_files'
        Write-Result 'ERROR' ('Refusing to stage sensitive files: ' + ($sensitive -join ', '))
        exit 1
    }

    Invoke-Git -Arguments @('add', '-A') | Out-Null
}

$staged = (Invoke-Git -Arguments @('diff', '--cached', '--name-only')).Output
$stagedFiles = @($staged -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })

if ($stagedFiles.Count -eq 0) {
    Write-Result 'RESULT' 'nothing_to_commit'
    Write-Result 'DETAIL' 'No staged changes.'
    exit 0
}

$sensitiveStaged = @(Find-SensitiveFiles -Files $stagedFiles)
if ($sensitiveStaged.Count -gt 0) {
    Invoke-Git -Arguments (@('reset', '-q', '--') + $sensitiveStaged) -AllowFailure | Out-Null
    Write-Result 'RESULT' 'sensitive_files'
    Write-Result 'ERROR' ('Refusing to commit sensitive files (unstaged): ' + ($sensitiveStaged -join ', '))
    exit 1
}

$header = $Message.Trim()
$fullMessage = $header
if (-not [string]::IsNullOrWhiteSpace($Details)) {
    $fullMessage = $header + "`n`n" + $Details.Trim()
}

$messageFile = Join-Path ([System.IO.Path]::GetTempPath()) ('auto-commit-' + [guid]::NewGuid().ToString('N') + '.txt')
$utf8 = New-Object System.Text.UTF8Encoding($false)
[System.IO.File]::WriteAllText($messageFile, $fullMessage + "`n", $utf8)

try {
    Invoke-Git -Arguments @('commit', '-F', $messageFile) | Out-Null
} finally {
    Remove-Item -LiteralPath $messageFile -Force -ErrorAction SilentlyContinue
}

$hash = (Invoke-Git -Arguments @('rev-parse', '--short', 'HEAD')).Output
$branchResult = Invoke-Git -Arguments @('symbolic-ref', '--quiet', '--short', 'HEAD') -AllowFailure
$branch = if ($branchResult.Code -eq 0) { $branchResult.Output } else { '' }

Write-Result 'RESULT' 'committed'
Write-Result 'COMMIT' $hash
Write-Result 'BRANCH' $branch
Write-Result 'FILES' $stagedFiles.Count

$status = Invoke-Git -Arguments @('status', '--porcelain')
$remaining = @($status.Output -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ }).Count
Write-Result 'REMAINING' $remaining

if ($NoPush) {
    Write-Result 'PUSH' 'skipped'
    Write-Result 'DETAIL' 'Push disabled by -NoPush.'
    exit 0
}

if ([string]::IsNullOrWhiteSpace($branch)) {
    Write-Result 'PUSH' 'skipped'
    Write-Result 'DETAIL' 'Detached HEAD; commit kept locally.'
    exit 0
}

$remoteResult = Invoke-Git -Arguments @('remote') -AllowFailure
$remotes = @($remoteResult.Output -split "`n" | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($remotes.Count -eq 0) {
    Write-Result 'PUSH' 'skipped'
    Write-Result 'DETAIL' 'No Git remote configured; commit kept locally.'
    exit 0
}

$remoteName = if ($remotes -contains 'origin') { 'origin' } else { $remotes[0] }
$upstreamResult = Invoke-Git -Arguments @('rev-parse', '--abbrev-ref', '--symbolic-full-name', '@{u}') -AllowFailure

if ($upstreamResult.Code -eq 0) {
    $pushArgs = @('push')
    $upstreamName = $upstreamResult.Output
} else {
    $pushArgs = @('push', '-u', $remoteName, $branch)
    $upstreamName = "$remoteName/$branch"
}

$pushResult = Invoke-Git -Arguments $pushArgs -AllowFailure
if ($pushResult.Code -ne 0) {
    Write-Result 'PUSH' 'failed'
    Write-Result 'DETAIL' ($pushResult.Output -replace "`r?`n", ' | ')
    exit 2
}

Write-Result 'PUSH' 'ok'
Write-Result 'UPSTREAM' $upstreamName
exit 0
