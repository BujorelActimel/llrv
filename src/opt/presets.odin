package opt

// Preset pipelines (CLAUDE.md, section 4.3): each is a point on the
// compile-time vs code-quality curve. A pass goes into a preset only with a
// measured benefit (docs/passes.md, docs/measurements.md). A preset may name
// other presets. llrv runs `default` unless -passes= says otherwise.

Preset :: struct {
	name:     string,
	pipeline: string,
}

PRESETS := []Preset{
	// the cheap core passes (docs/measurements.md, 2026-12-18): mem2reg
	// 52% -> 93% of clang -O1 in executed instructions, early-cse 93.5 -> 94.3%
	{"fast", "mem2reg,early-cse"},
	// inlining (threshold 40, callers capped at 4000) and the cleanup after
	// it: 94.3 -> 98.9%; jump threading and simplifycfg: 98.9 -> 99.5% (+66 ms
	// on sqlite3.ll). The 5x compile-time goal is judged on this one
	{"default", "fast,inline,globaldce,early-cse,jump-threading,simplifycfg"},
	{"aggressive", "default"}, // may exceed the compile-time goal; reported separately
}

find_preset :: proc(name: string) -> (string, bool) {
	for p in PRESETS {
		if p.name == name {
			return p.pipeline, true
		}
	}
	return "", false
}
