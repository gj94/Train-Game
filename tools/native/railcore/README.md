# railcore: native feasibility prototype (30 November 2026)

Not part of the game. Two pieces of the simulation in a C++ GDExtension, to measure
what a native port would gain before deciding on one.

## Result (R72 two-line map, 13:00 state, i9-13980HX)

| Work | GDScript | Native | Gain | Results |
|---|---:|---:|---:|---|
| Shortest-path solve, 3,630 states (data in native arrays) | 810 us | 19 us | x43 | bit-identical |
| Occupancy over 41 script trains and their path dictionaries | 91 us | 31 us | x2.9 | identical |

Native code pays about x40 where the data lives in native arrays and about x3 where it
still walks script objects and dictionaries. A port worth doing moves the hot state
(train motion, paths, signal aspects, track topology) into native structures; translating
functions one by one over script data is not worth the build complexity.

## Build and run

1. Visual Studio 2026 with the C++ workload (MSVC, CMake, Ninja) is enough; no SCons.
2. `git clone --depth 1 --branch 10.0.0-stable https://github.com/godotengine/godot-cpp .local/native/godot-cpp`
   (MIT; it ships the Godot 4.7 API).
3. `tools/native/railcore/build.bat` writes `.local/native_bin/railcore.dll`.
4. Copy `railcore.gdextension` to `.local/` and run
   `<godot> --headless --path . --script res://tools/native/railcore/benchmark.gd`.
   The script loads the extension at run time (`GDExtensionManager.load_extension`), so
   the project itself never registers it.
