package cage

import "testing"

// Keep an independent expected endpoint: a merge must not silently revert it
// or turn a mismatch from the same country into an accepted static exit.
func TestForkCloudflareStaticExit(t *testing.T) {
	count := 0
	for _, service := range exitProbeServices {
		if service.id == "cftrace" {
			count++
			if service.endpoint != "https://1.0.0.1/cdn-cgi/trace" || !service.trace {
				t.Fatal("Cloudflare fallback or response parser changed")
			}
		}
	}
	if count != 1 {
		t.Fatalf("got %d Cloudflare fallbacks, want 1", count)
	}
	base := ExitLocation{IP: "8.8.8.8", CountryCode: "US"}
	policy := ExitPolicy{Mode: "static"}.BindMissing(base)
	for ip, want := range map[string]CheckState{"8.8.8.8": CheckPassed, "8.8.4.4": CheckFailed} {
		got, _ := policy.Evaluate(ip, &ExitLocation{IP: ip, CountryCode: base.CountryCode})
		if got != want {
			t.Fatalf("static exit %q: got %v, want %v", ip, got, want)
		}
	}
}
