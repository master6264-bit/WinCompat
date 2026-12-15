# Graphics Backends Evaluation (Phase 4.2B)

This document evaluates Direct3D-to-Metal/Vulkan translation backends for WinCompat on Apple Silicon.

## Comparison Table

| Backend | API Coverage | Graphics Target | Apple Silicon Suitability | Licensing | Limitations |
|---|---|---|---|---|---|
| **D3DMetal** (Apple GPTK) | DirectX 11, DirectX 12 | Metal | High (native Apple Metal) | **Proprietary** (Apple GPTK EULA; cannot be redistributed in open-source apps) | Requires user-installed GPTK or CrossOver/Whisky; no DX9/DX10 |
| **DXMT** | DirectX 10, DirectX 11 | Metal | High (native Apple Metal) | Open-source (LGPL / MIT-compatible) | No DirectX 12 support; younger project than DXVK |
| **DXVK** | DirectX 8, 9, 10, 11 | Vulkan (via MoltenVK → Metal) | Moderate–High | Open-source (zlib/libpng) | Requires MoltenVK on macOS; extra Vulkan→Metal translation layer |
| **VKD3D-Proton** | DirectX 12 | Vulkan (via MoltenVK → Metal) | Low–Moderate on macOS | Open-source (LGPL-2.1) | MoltenVK lacks several Vulkan extensions required by VKD3D-Proton |
| **WineD3D** | DirectX 1–11 | OpenGL (macOS) / Vulkan | Low (macOS OpenGL is deprecated at 4.1) | Open-source (LGPL-2.1) | Poor performance and compatibility on macOS |

## Findings

- **No graphics backend was benchmarked with a 3D game in Phase 4.2B** (this phase focused on core runtime, PE execution, and installer validation).
- **Licensing constraint**: D3DMetal cannot be bundled directly into WinCompat; WinCompat must support user-supplied or system-installed backends (e.g., D3DMetal when GPTK is present) alongside open-source backends (DXMT, DXVK+MoltenVK).
- **DirectX 12**: Should not be promised universally; D3DMetal is the primary viable DX12 path on macOS, while DXMT/DXVK cover DX9–DX11.
