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
	// the cheap core passes; mem2reg: 52% -> 93% of clang -O1 in executed
	// instructions (docs/measurements.md, 2026-12-18)
	{"fast", "mem2reg"},
	{"default", "fast"},       // the 5x compile-time goal is judged on this one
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
