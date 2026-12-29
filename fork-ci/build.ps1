# Run in a clean, disposable checkout with PowerShell 7, Go and Node.js.
[CmdletBinding()]
param()
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
Set-Location (Split-Path $PSScriptRoot -Parent)
. ./scripts/windows-common.ps1
# Hosted runners can have multiple Go installations. setup-go puts its SDK first.
$go = Get-Command go.exe -CommandType Application | Select-Object -First 1 -ExpandProperty Source
& $go version
Get-Command npm.cmd, uv.exe -CommandType Application -ErrorAction Stop | Out-Null
$stage = Join-Path $PWD '_output/fork'
$out = Join-Path $stage 'backend'
New-Item -ItemType Directory -Path $out -Force | Out-Null
if (Get-ChildItem -Force $out) { throw "Output must be empty: $out" }
$version = (Get-Content VERSION -Raw).Trim()
$lima = (Get-Content internal/limaembed/lima-version -Raw).Trim()
if ($version -notmatch '^\d+\.\d+\.\d+([-+][\w.-]+)?$') { throw 'Unexpected upstream VERSION' }
$env:CGO_ENABLED = '0'
$env:GOARCH = 'amd64'
$env:GOOS = 'windows'
$env:GOWORK = 'off'
$tags = 'external_hcs,external_wsl2,yq_noxml,yq_nolua,yq_noini,yq_nohcl,yq_notoml,yq_noprops,yq_nocsv,yq_nouri,yq_nobase64,yq_nosh,yq_noshell'
$testPattern = '^(TestForkCloudflareStaticExit|TestExitProbeServicesInvariants|TestExitProbeSlowPrimaryDoesNotDelayFallback|TestExitProbeFailedServicesStartNextImmediately|TestExitProbeUsesIPv4ServiceThroughProxy|TestExitProbeProxyRejectionDoesNotFallbackOrLeakResponse|TestExitPolicyStaticAndGeographicChanges|TestTraceIPRequiresSingleLine)$'
& $go test -mod=readonly -trimpath -tags $tags -count=1 -run $testPattern ./internal/cage

npm.cmd --prefix ui ci --include=dev --no-audit --no-fund
npm.cmd run --prefix ui build
$assets = Join-Path $PWD 'internal/limaembed/assets'
$guest = Join-Path $stage 'lima-guestagent.Linux-x86_64'
$env:GOOS = 'linux'
& $go build -mod=readonly -trimpath -ldflags "-s -w -X github.com/lima-vm/lima/v2/pkg/version.Version=$lima" -o $guest github.com/lima-vm/lima/v2/cmd/lima-guestagent
$src = [IO.File]::OpenRead($guest)
try {
    $dst = [IO.File]::Create((Join-Path $assets 'lima-guestagent.Linux-x86_64.gz'))
    try {
        $zip = [IO.Compression.GZipStream]::new($dst, [IO.Compression.CompressionMode]::Compress)
        try { $src.CopyTo($zip) } finally { $zip.Dispose() }
    } finally { $dst.Dispose() }
} finally { $src.Dispose() }
New-Item -ItemType Directory -Path "$assets/templates" -Force | Out-Null
Copy-Item 'third_party/lima/templates/*' "$assets/templates" -Recurse -Force
New-CageTailnetAssets $go $stage
$env:GOOS = 'windows'
$exe = Join-Path $out 'cage.exe'
$flags = "-s -w -X github.com/Lee-xeo/Claude-Cage/internal/version.Version=$version -X github.com/lima-vm/lima/v2/pkg/version.Version=$lima"
& $go build -mod=readonly -trimpath -tags $tags -ldflags $flags -o $exe ./cmd/cage
& $exe verify-vm-assets
& $exe verify-web-assets
if ((& $exe version).Trim() -ne $version) { throw 'Backend version mismatch' }
git diff --exit-code -- .
$sha = (Get-FileHash $exe -Algorithm SHA256).Hash.ToLowerInvariant()
"$sha  cage.exe" | Set-Content -Encoding ascii "$out/SHA256SUMS"
$meta = Join-Path $stage 'source.json'
if (Test-Path $meta) { Copy-Item $meta $out }
Write-Host "Verified unsigned Windows amd64 backend $version ($sha)"
