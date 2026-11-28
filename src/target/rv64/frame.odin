package rv64

// Frame lowering (docs/codegen-roadmap.md, section 5): lays out the frame
// objects, adds prologue and epilogue, and turns every frame-object operand
// into an sp-relative one.
//
//         | incoming stack    |    arguments 9 and up, in the caller's
//         | arguments         |    outgoing area: F + 0, F + 8, ...
//   high  +-------------------+ <- sp at entry (16-byte aligned)
//         | saved ra          |    F-8, if the function makes a call
//         | frame objects     |    allocas, spill slots
//         | outgoing args     |    0(sp) up, largest stack_bytes of any call
//   low   +-------------------+ <- sp after the prologue
//
// F is rounded up to 16, so sp stays aligned at every call. No frame
// pointer: the frame has a fixed size. Offsets must fit in 12 bits for now
// (large frames come with M2).

lower_frame :: proc(f: ^MFunction) {
	has_call := false
	outgoing: u64
	for &inst in f.insts {
		if is_call(&inst) {
			has_call = true
			outgoing = max(outgoing, u64(call_info(f, &inst).stack_bytes))
		}
	}

	off := outgoing
	for &obj in f.frame {
		if obj.incoming {
			continue
		}
		a := u64(obj.align)
		off = (off + a - 1) & ~(a - 1)
		obj.offset = i64(off)
		off += obj.size
	}
	if has_call {
		off = (off + 7) & ~u64(7)
		off += 8 // ra
	}
	size := (off + 15) & ~u64(15)
	if size > 2047 {
		cg_fail("frame: @%s: frame of %d bytes needs offsets beyond 12 bits (not implemented yet)", f.name, size)
	}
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
			append(&out, mk_i(.Addi, SP, SP, -f_size))
			if has_call {
				append(&out, mk_store(.Sd, RA, SP, f_size - 8))
			}
		}
		for inst in block_insts(f, b) {
			n := inst
			if .Frame in n.flags {
				n.flags -= {.Frame}
				n.imm += f.frame[u32(n.rs1)].offset
				n.rs1 = SP
				if !fits_signed(n.imm, 12) {
					cg_fail("frame: @%s: stack offset %d needs more than 12 bits (not implemented yet)", f.name, n.imm)
				}
			}
			if n.pseudo == .Ret && f_size > 0 {
				if has_call {
					append(&out, mk_i(.Ld, RA, SP, f_size - 8))
				}
				append(&out, mk_i(.Addi, SP, SP, f_size))
			}
			append(&out, n)
		}
		append(&blocks, MBlock{first, u32(len(out)) - first})
	}
	delete(f.insts)
	delete(f.blocks)
	f.insts = out
	f.blocks = blocks
	f.frame_size = f_size
}
