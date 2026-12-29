# Integrate in a disposable checkout. Never push a merge or execute upstream code with a write token.
param(
    [ValidateSet('stable','main','pinned')][string]$Target = 'stable',
    [ValidateSet('win-x64','macos-arm64')][string]$Platform = 'win-x64'
)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Location (Split-Path $PSScriptRoot -Parent)
if (git status --porcelain --untracked-files=normal) { throw 'Use a clean checkout' }
$repo = 'Lee-xeo/Claude-Cage'
$base = git rev-parse HEAD
$ref = $null
if ($Target -eq 'stable') {
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/releases/latest" -Headers @{Accept='application/vnd.github+json'}
    if ($release.draft -or $release.prerelease -or $release.tag_name -cnotmatch '^v\d+\.\d+\.\d+$') {
        throw 'Unexpected upstream release, review before integrating'
    }
    $ref = "refs/tags/$($release.tag_name)"
} elseif ($Target -eq 'main') {
    $ref = 'refs/heads/main'
}
$up = $base
if ($ref) {
    git fetch --no-tags "https://github.com/$repo.git" $ref
    $up = git rev-parse 'FETCH_HEAD^{commit}'
}
$name = "cage-$Platform-$Target-$($base.Substring(0,12))-$($up.Substring(0,12))"
Write-Host "Fork $base, upstream $ref $up"
if ($env:GITHUB_EVENT_NAME -eq 'schedule') {
    $existing = gh api "repos/$env:GITHUB_REPOSITORY/actions/artifacts?name=$name" --jq '[.artifacts[] | select(.expired == false)] | length'
    if ([int]$existing -gt 0) {
        Write-Host "Verified artifact already available: $name"
        'build=no' >> $env:GITHUB_OUTPUT
        return
    }
}
if ($ref) {
    git -c user.name=CI -c user.email=ci@example.invalid merge --no-commit --no-ff $up
    if (git diff --cached --name-only -- fork-ci .github/workflows/backend.yml internal/cage/fork_probe_test.go) {
        throw 'Upstream changed fork integration files'
    }
    if ($Target -eq 'stable' -and "v$((Get-Content VERSION -Raw).Trim())" -cne $release.tag_name) {
        throw 'Merged version does not match the published release'
    }
}
$dir = New-Item -ItemType Directory -Path '_output/fork' -Force
@{platform=$Platform; fork=$base; target=$Target; ref=$ref; upstream=$up; tree=(git write-tree); signed=$false} |
    ConvertTo-Json | Set-Content -Encoding utf8 (Join-Path $dir 'source.json')
if ($env:GITHUB_OUTPUT) {
    "artifact=$name" >> $env:GITHUB_OUTPUT
    'build=yes' >> $env:GITHUB_OUTPUT
}
