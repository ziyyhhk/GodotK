/**************************************************************************/
/*  cpu_feature_validation.c                                              */
/**************************************************************************/
/*                         This file is part of:                          */
/*                             GODOT ENGINE                               */
/*                        https://godotengine.org                         */
/**************************************************************************/
/* Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md). */
/* Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.                  */
/*                                                                        */
/* Permission is hereby granted, free of charge, to any person obtaining  */
/* a copy of this software and associated documentation files (the        */
/* "Software"), to deal in the Software without restriction, including    */
/* without limitation the rights to use, copy, modify, merge, publish,    */
/* distribute, sublicense, and/or sell copies of the Software, and to     */
/* permit persons to whom the Software is furnished to do so, subject to  */
/* the following conditions:                                              */
/*                                                                        */
/* The above copyright notice and this permission notice shall be         */
/* included in all copies or substantial portions of the Software.        */
/*                                                                        */
/* THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,        */
/* EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF     */
/* MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. */
/* IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY   */
/* CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT,   */
/* TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE      */
/* SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.                 */
/**************************************************************************/

#include <windows.h>
#ifdef _MSC_VER
#include <intrin.h> // For builtin __cpuid.
#else
void __cpuid(int *r_cpuinfo, int p_info) {
	// Note: Some compilers have a buggy `__cpuid` intrinsic, using inline assembly (based on LLVM-20 implementation) instead.
	__asm__ __volatile__(
			"xchgq %%rbx, %q1;"
			"cpuid;"
			"xchgq %%rbx, %q1;"
			: "=a"(r_cpuinfo[0]), "=r"(r_cpuinfo[1]), "=c"(r_cpuinfo[2]), "=d"(r_cpuinfo[3])
			: "0"(p_info));
}
#endif

#ifndef PF_SSE4_2_INSTRUCTIONS_AVAILABLE
#define PF_SSE4_2_INSTRUCTIONS_AVAILABLE 38
#endif

#ifdef WINDOWS_SUBSYSTEM_CONSOLE
extern int WINAPI mainCRTStartup();
#else
extern int WINAPI WinMainCRTStartup();
#endif

#if defined(__GNUC__) || defined(__clang__)
extern int WINAPI ShimMainCRTStartup() __attribute__((used));
#endif

extern int WINAPI ShimMainCRTStartup() {
	BOOL win_sse42_supported = FALSE;
	BOOL cpuid_sse42_supported = FALSE;

	int cpuinfo[4];
	__cpuid(cpuinfo, 0x01);

	win_sse42_supported = IsProcessorFeaturePresent(PF_SSE4_2_INSTRUCTIONS_AVAILABLE);
	cpuid_sse42_supported = cpuinfo[2] & (1 << 20);

#ifdef GODOTK_AVX2
	// GodotK CI builds target x86-64-v3 (AVX2/FMA/BMI1/BMI2): require them here
	// so older CPUs get a clear message instead of an illegal-instruction crash.
	BOOL cpuid_avx2_supported = FALSE;
	{
		unsigned int eax_xcr0 = 0;
		unsigned int edx_xcr0 = 0;
#ifdef _MSC_VER
		unsigned long long xcr0 = _xgetbv(0);
		eax_xcr0 = (unsigned int)xcr0;
		edx_xcr0 = (unsigned int)(xcr0 >> 32);
#else
		__asm__ __volatile__(".byte 0x0F, 0x01, 0xD0" : "=a"(eax_xcr0), "=d"(edx_xcr0) : "c"(0)); // xgetbv(0), no AVX needed at compile time
#endif
		BOOL ymm_state = (eax_xcr0 & 0x06) == 0x06;
		if (cpuinfo[0] >= 7) {
			int cpuinfo7[4];
			__cpuid(cpuinfo7, 0x07);
			cpuid_avx2_supported = (cpuinfo[2] & (1 << 28)) && (cpuinfo[2] & (1 << 27)) && (cpuinfo[2] & (1 << 12)) && (cpuinfo7[1] & (1 << 5)) && (cpuinfo7[1] & (1 << 3)) && (cpuinfo7[1] & (1 << 8)) && ymm_state;
		}
	}
#endif

	if ((win_sse42_supported || cpuid_sse42_supported)
#ifdef GODOTK_AVX2
			&& cpuid_avx2_supported
#endif
	) {
#ifdef WINDOWS_SUBSYSTEM_CONSOLE
		return mainCRTStartup();
#else
		return WinMainCRTStartup();
#endif
	} else {
#ifdef GODOTK_AVX2
		MessageBoxW(NULL, L"A CPU with AVX2 (x86-64-v3, Haswell 2013+) instruction set support is required for this GodotK build.", L"Godot Engine", MB_OK | MB_ICONEXCLAMATION | MB_TASKMODAL);
#else
		MessageBoxW(NULL, L"A CPU with SSE4.2 instruction set support is required.", L"Godot Engine", MB_OK | MB_ICONEXCLAMATION | MB_TASKMODAL);
#endif
		return -1;
	}
}
