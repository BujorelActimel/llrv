package opt

// Preset pipelines (CLAUDE.md, section 4.3): each is a point on the
// compile-time vs code-quality curve. They are empty until passes exist; a
// pass goes into a preset only with a measured benefit (docs/passes.md).
// A preset may name other presets.

Preset :: struct {
	name:     string,
	pipeline: string,
}

PRESETS := []Preset{
	{"fast", ""},       // the cheap core passes
	{"default", ""},    // the 5x compile-time goal is judged on this one
	{"aggressive", ""}, // may exceed the compile-time goal; reported separately
}

find_preset :: proc(name: string) -> (string, bool) {
	for p in PRESETS {
		if p.name == name {
			return p.pipeline, true
		}
	}
	return "", false
}
