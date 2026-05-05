# skwasm `Canvas.drawAtlas` wasm stack overflow — minimal repro

Minimal reproduction for [flutter/flutter#185995](https://github.com/flutter/flutter/issues/185995). Fix proposed in [flutter/flutter#185997](https://github.com/flutter/flutter/pull/185997).

## What you should see

On stock Flutter `master` (and `beta`), with the `skwasm` web renderer, the page logs to the browser console:

```
RuntimeError: memory access out of bounds
    at https://www.gstatic.com/flutter-canvaskit/<engine-hash>/skwasm.wasm:wasm-function[274]
    ...
```

Nothing renders. The crash fires inside `skwasm.wasm` from a single `Canvas.drawAtlas` call with 4096 entries.

## Why it crashes

The skwasm `drawAtlas` implementation writes per-entry `RSTransform`/`Rect`/`Color` arrays into the wasm stack via `withStackScope` / `_emscripten_stack_alloc`. The Emscripten stack budget is the default 64 KiB. ~4096 entries (~144 KiB) overflows into the heap, and the next `malloc` (typically inside `paint_create`) traps with `memory access out of bounds`.

The threshold is around ~1800 entries; anything below that fits.

## How to reproduce

```sh
git clone <this-repo-url>
cd skwasm-repro
flutter pub get
flutter run -d chrome --wasm
# or:  flutter build web --wasm --release && serve build/web
```

Open Chrome DevTools → Console. The exception appears immediately on first paint.

The repro is a fresh `flutter create --platforms=web` project with two changes:

1. `lib/main.dart` — a `CustomPainter` that calls `Canvas.drawAtlas(atlas, transforms, rects, ...)` with `transforms.length == 4096`. The atlas is a 16×16 red square built at runtime; no assets needed.
2. `web/flutter_bootstrap.js` — added because `flutter create` no longer emits one. It explicitly forces the skwasm renderer:

   ```js
   _flutter.loader.load({
     config: {
       renderer: "skwasm",
     },
   });
   ```

   Without that file, Chrome may auto-pick canvaskit on this machine and the bug won't surface.

## Verified on

- Flutter `3.44.0-1.0.pre-427`, channel `master`, framework rev `789b8d42d9`, engine rev `fbeb606531` (2026-05-05) — **crashes**.
- Same setup with PR [#185997](https://github.com/flutter/flutter/pull/185997) applied — **renders**.
- Flutter `3.44.0-0.3.pre`, channel `beta`, framework rev `22533d1211` — also crashes (same root cause).

## Output of `flutter doctor -v` (master channel)

```
[✓] Flutter (Channel master, 3.44.0-1.0.pre-427, on macOS 26.3.1 25D771280a darwin-arm64, locale en-FR)
    • Framework revision 789b8d42d9 (2026-05-05)
    • Engine revision fbeb606531
    • Dart version 3.13.0 (build 3.13.0-97.0.dev)
[✓] Chrome - develop for the web
    • Google Chrome 147.0.7727.138
```
