; SPDX-License-Identifier: GPL-3.0-or-later
; Standalone layer fixture. Sample at x+offset and multiply RGB by the tint.
target triple = "air64-apple-macosx14.0.0"
%texture = type { ptr addrspace(1) }
declare {<4 x half>, i8} @air.sample_texture_2d.v4f16(ptr addrspace(1), ptr addrspace(2), <2 x float>, i1, <2 x i32>, i1, float, float, i32)
define <4 x half> @tint(<2 x float> %p, %texture %image, [5 x <2 x float>] %map, float %offset, <3 x float> %color) {
  %texturePtr = extractvalue %texture %image, 0
  %x = extractvalue [5 x <2 x float>] %map, 0
  %y = extractvalue [5 x <2 x float>] %map, 1
  %scale = fadd <2 x float> %x, %y
  %shift = insertelement <2 x float> zeroinitializer, float %offset, i32 0
  %q = fadd <2 x float> %p, %shift
  %uv = fmul <2 x float> %q, %scale
  %sample = call {<4 x half>, i8} @air.sample_texture_2d.v4f16(ptr addrspace(1) %texturePtr, ptr addrspace(2) null, <2 x float> %uv, i1 true, <2 x i32> zeroinitializer, i1 true, float 0.0, float 0.0, i32 0)
  %pixel = extractvalue {<4 x half>, i8} %sample, 0
  %rgb = shufflevector <3 x float> %color, <3 x float> poison, <4 x i32> <i32 0, i32 1, i32 2, i32 poison>
  %rgba = insertelement <4 x float> %rgb, float 1.0, i32 3
  %factor = fptrunc <4 x float> %rgba to <4 x half>
  %result = fmul <4 x half> %pixel, %factor
  ret <4 x half> %result
}
!air.visible = !{!0}
!0 = !{ptr @tint, !1, !1}
!1 = !{}
