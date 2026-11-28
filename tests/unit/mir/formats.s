# Golden output of the all_formats test (mir_test.odin). Physical registers
# only, so llvm-mc must accept it as is.
formats:
.LBB0_0:
	add	a0, a1, a2
	fadd.d	fa0, fa1, fs0, rne
	fcvt.w.d	a0, fa0, rtz
	fmv.x.d	t0, ft0
	feq.d	a0, fa0, ft11
	addi	sp, sp, -2048
	ld	ra, 2040(sp)
	fld	fs2, -8(s0)
	jalr	zero, 0(t6)
	slli	a0, a0, 63
	sraiw	a0, a0, 31
	sd	ra, 8(sp)
	fsw	ft1, -4(a7)
	bltu	a0, s11, .LBB0_1
	lui	t3, 1048575
	jal	ra, .LBB0_1
	ebreak
.LBB0_1:
	li	t0, -4886718345
	lla	a0, msg
	lla	a1, msg+16
	call	puts	# args: a0 a1; results: a0
	jalr	ra, 0(t1)	# args: a0 fa0; results: fa0; stack: 16
	call	puts	# args: -; results: -
	mv	s0, a0
	fmv.d	fs0, fa0
	j	.LBB0_0
	ret	# live: fa0
	ret
