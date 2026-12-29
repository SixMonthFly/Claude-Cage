#!/usr/bin/env bash
# Apple Silicon backend only. No Developer ID, signing secrets or VM needed.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]]
export GOOS=darwin GOARCH=arm64 GOWORK=off GOFLAGS=-mod=readonly
out=_output/fork/backend
mkdir -p "$out"
[[ -z $(ls -A "$out") ]] || { echo 'Expected an empty output directory' >&2; exit 1; }
version=$(tr -d '\r\n' < VERSION)
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+([-+][a-zA-Z0-9.-]+)?$ ]]
tags=$(awk '/^TAGS :=/ {print $3}' Makefile)
[[ -n $tags ]]
tests='^(TestForkCloudflareStaticExit|TestExitProbeServicesInvariants|TestExitProbeSlowPrimaryDoesNotDelayFallback|TestExitProbeFailedServicesStartNextImmediately|TestExitProbeUsesIPv4ServiceThroughProxy|TestExitProbeProxyRejectionDoesNotFallbackOrLeakResponse|TestExitPolicyStaticAndGeographicChanges|TestTraceIPRequiresSingleLine)$'
go test -trimpath -tags "$tags" -count=1 -v -run "$tests" ./internal/cage | tee _output/fork/tests.log
grep -q '^--- PASS: TestForkCloudflareStaticExit ' _output/fork/tests.log
make cage
exe=_output/bin/cage
[[ $(lipo -archs "$exe") == arm64 ]]
codesign --verify --strict "$exe"
codesign -d --entitlements - --xml "$exe" > _output/fork/entitlements.plist
[[ $(/usr/libexec/PlistBuddy -c 'Print :com.apple.security.virtualization' _output/fork/entitlements.plist) == true ]]
"$exe" verify-vm-assets
"$exe" verify-web-assets
[[ $("$exe" version) == "$version" ]]
git diff --exit-code -- .
stage=_output/fork/macos-arm64
mkdir -p "$stage"
install -m 755 "$exe" "$stage/cage"
if [[ -f _output/fork/source.json ]]; then cp _output/fork/source.json "$stage/"; fi
(cd "$stage" && shasum -a 256 cage > SHA256SUMS && shasum -a 256 -c SHA256SUMS)
# Archive before upload so the Unix executable bit survives Actions downloads.
tar -czf "$out/cage-macos-arm64.tar.gz" -C "$stage" .
(cd "$out" && shasum -a 256 cage-macos-arm64.tar.gz > SHA256SUMS)
