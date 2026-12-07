package rv64

import "core:slice"

// Frame lowering (docs/codegen-roadmap.md, section 5): lays out the frame
// objects, adds prologue and epilogue, and turns every frame-object operand
// into an sp-relative one.
//
//         | incoming stack    |    arguments 9 and up, in the caller's
//         | arguments         |    outgoing area: F + 0, F + 8, ...
//   high  +-------------------+ <- sp at entry (16-byte aligned)
//         | va save area      |    variadic functions: a<n>-a7, so the
//         |                   |    variadic arguments are contiguous
//         | saved ra          |    if the function makes a call
//         | frame objects     |    allocas, spill slots
//         | outgoing args     |    0(sp) up, largest stack_bytes of any call
//   low   +-------------------+ <- sp after the prologue
//
// F is rounded up to 16, so sp stays aligned at every call. No frame
// pointer: the frame has a fixed size.
//
// Large frames: when F or an sp offset does not fit a 12-bit immediate, the
// address is computed into t6 first (li t6, off; add t6, sp, t6), and sp is
// adjusted with li + sub/add. t6 is reserved for this: isel and the
// register allocator never use it.

lower_frame :: proc(f: ^MFunction) {
	has_call := false
	outgoing: u64
	for &inst in f.insts {
		if is_call(&inst) {
			has_call = true
			outgoing = max(outgoing, u64(call_info(f, &inst).stack_bytes))
		}
	}

	// Most-accessed objects first, closest to sp: loads and stores reach
	// only +/-2 KiB from sp in one instruction, and spill slots and small
	// variables are accessed far more often than large arrays.
	uses := make([]u32, len(f.frame), context.temp_allocator)
	for &inst in f.insts {
		if .Frame in inst.flags {
			uses[u32(inst.rs1)] += 1
		}
	}
	order := make([]u32, len(f.frame), context.temp_allocator)
	for i in 0 ..< len(order) {
		order[i] = u32(i)
	}
	Ctx :: struct {
		f:    ^MFunction,
		uses: []u32,
	}
	ctx := Ctx{f, uses}
	context.user_ptr = &ctx
	slice.stable_sort_by(order, proc(a, b: u32) -> bool {
		c := (^Ctx)(context.user_ptr)
		if c.uses[a] != c.uses[b] {
			return c.uses[a] > c.uses[b]
		}
		return c.f.frame[a].size < c.f.frame[b].size
	})
	off := outgoing
	for oi in order {
		obj := &f.frame[oi]
		if obj.incoming {
			continue
		}
		a := u64(obj.align)
		off = (off + a - 1) & ~(a - 1)
		obj.offset = i64(off)
		off += obj.size
	}
	ra_off: i64 = -1
	if has_call {
		off = (off + 7) & ~u64(7)
		ra_off = i64(off)
		off += 8
	}
	size := (off + u64(f.va_save_bytes) + 15) & ~u64(15)
	f_size := i64(size)
	for &obj in f.frame {
		if obj.incoming {
			obj.offset = f_size + obj.in_offset
		}
	}

	out := make([dynamic]MInst, 0, len(f.insts) + 8)
	blocks := make([dynamic]MBlock, 0, len(f.blocks))
	for b in 0 ..< u32(len(f.blocks)) {
		first := u32(len(out))
		if b == 0 && f_size > 0 {
			adjust_sp(&out, -f_size)
			if has_call {
				sp_access(&out, mk_store(.Sd, RA, SP, ra_off))
			}
		}
		for inst in block_insts(f, b) {
			n := inst
			if .Frame in n.flags {
				n.flags -= {.Frame}
				n.imm += f.frame[u32(n.rs1)].offset
				n.rs1 = SP
			}
			if n.pseudo == .Ret && f_size > 0 {
				if has_call {
					sp_access(&out, mk_i(.Ld, RA, SP, ra_off))
				}
				adjust_sp(&out, f_size)
			}
			if n.pseudo == .None && n.rs1 == SP {
				sp_access(&out, n)
			} else {
				append(&out, n)
			}
		}
		append(&blocks, MBlock{first, u32(len(out)) - first})
	}
	delete(f.insts)
	delete(f.blocks)
	f.insts = out
	f.blocks = blocks
	f.frame_size = f_size
}

// sp += delta.
@(private)
adjust_sp :: proc(out: ^[dynamic]MInst, delta: i64) {
	if fits_signed(delta, 12) {
		append(out, mk_i(.Addi, SP, SP, delta))
		return
	}
	append(out, mk_li(T6, abs(delta)))
	append(out, mk_r(.Sub if delta < 0 else .Add, SP, SP, T6))
}

// An instruction with sp as its base (load, store, addi): as is when the
// offset fits in 12 bits, otherwise through t6 = sp + offset.
@(private)
sp_access :: proc(out: ^[dynamic]MInst, inst: MInst) {
	if fits_signed(inst.imm, 12) {
		append(out, inst)
		return
	}
	append(out, mk_li(T6, inst.imm))
	if inst.op == .Addi {
		// address computation: rd = sp + off
		append(out, mk_r(.Add, inst.rd, SP, T6))
		return
	}
	append(out, mk_r(.Add, T6, SP, T6))
	n := inst
	n.rs1 = T6
	n.imm = 0
	append(out, n)
}
