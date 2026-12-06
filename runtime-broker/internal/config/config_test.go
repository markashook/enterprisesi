package config

import "testing"

func TestDefaults(t *testing.T) {
	cfg := Defaults()
	if cfg.DistroName != "EnterpriseSI" {
		t.Fatalf("unexpected distro: %s", cfg.DistroName)
	}
	if cfg.PipeName != "EnterpriseSI-Manager" {
		t.Fatalf("unexpected pipe: %s", cfg.PipeName)
	}
	if cfg.MonitorIntervalSec < 1 {
		t.Fatal("invalid monitor interval")
	}
}
