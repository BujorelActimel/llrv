package rv64

// Copy propagation after register allocation: deletes a `mv d, s` when d
// already holds the same value as s. The typical case is a function that
// saves its incoming arguments in callee-saved registers and then passes
// them on to a call:
//
//     mv s1, a0        ; keep the argument across the call
//     mv a0, s1        ; deleted: a0 still holds it
//     call f
//
// The allocator coalesces copies between virtual registers, but cannot see
// that a physical register still holds a value after another register was
// chosen for it. LLVM's MachineCopyPropagation removes the same copies.
//
// One forward sweep per block, block-local: each physical register belongs
// to a class of registers known to hold the same value. `mv d, s` puts d into
// s's class; every other write (including a call's clobbers) gives the
// written register a class of its own. At the start of a block every
// register is in a class of its own. Deleting a copy whose destination
// already holds the value never changes what any later instruction reads.

Copyprop_Stats :: struct {
	removed: int, // copies deleted
}

copy_propagate :: proc(f: ^MFunction) -> Copyprop_Stats {
	stats: Copyprop_Stats
	dead := make([]bool, len(f.insts), context.temp_allocator)
	cls: [64]u32
	next: u32

	fresh_all :: proc(cls: ^[64]u32, next: ^u32) {
		for &c in cls {
			c = next^
			next^ += 1
		}
	}
	fresh :: proc(cls: ^[64]u32, next: ^u32, r: Reg) {
		if r == ZERO {
			return // x0 always holds zero
		}
		assert(is_physical(r), "copy propagation runs after register allocation")
		cls[r] = next^
		next^ += 1
	}

	for blk in f.blocks {
		fresh_all(&cls, &next)
		for k in blk.first ..< blk.first + blk.n {
			inst := &f.insts[k]
			if inst.pseudo == .Mv {
				d, s := inst.rd, inst.rs1
				assert(is_physical(d) && is_physical(s), "copy propagation runs after register allocation")
				if cls[d] == cls[s] {
					dead[k] = true
					stats.removed += 1
				} else if d != ZERO {
					cls[d] = cls[s]
				}
				continue
			}
			if inst.pseudo == .None && INFO[inst.op].format == .Fixed {
				fresh_all(&cls, &next) // ebreak, fence: forget everything
				continue
			}
			if d := operands(inst).def; d != NO_REG {
				fresh(&cls, &next, d)
			}
			for r in implicit_defs(f, inst) {
				fresh(&cls, &next, Reg(r))
			}
		}
	}

	if stats.removed > 0 {
		out := make([dynamic]MInst, 0, len(f.insts) - stats.removed)
		for &b in f.blocks {
			first := u32(len(out))
			for k in b.first ..< b.first + b.n {
				if !dead[k] {
					append(&out, f.insts[k])
				}
			}
			b.first, b.n = first, u32(len(out)) - first
		}
		f.insts = out
	}
	return stats
}
