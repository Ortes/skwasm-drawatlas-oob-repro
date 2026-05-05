// Minimal repro for https://github.com/flutter/flutter/issues/185995
//
// Calls Canvas.drawAtlas with 4096 entries on the skwasm renderer.
// Stock Flutter (master/beta) crashes with:
//   RuntimeError: memory access out of bounds
//
// The fix is in https://github.com/flutter/flutter/pull/185997 — chunking
// each native drawAtlas call to <= 1024 entries to stay inside the
// Emscripten 64 KiB wasm stack budget.
//
// Run with:
//   flutter run -d chrome --wasm
// (web/flutter_bootstrap.js is configured to force the skwasm renderer.)

import 'dart:ui' as ui;

import 'package:flutter/material.dart';

void main() => runApp(const ReproApp());

class ReproApp extends StatelessWidget {
  const ReproApp({super.key});
  @override
  Widget build(BuildContext context) =>
      const MaterialApp(home: Scaffold(body: ReproPage()));
}

class ReproPage extends StatefulWidget {
  const ReproPage({super.key});
  @override
  State<ReproPage> createState() => _ReproPageState();
}

class _ReproPageState extends State<ReproPage> {
  ui.Image? _atlas;

  @override
  void initState() {
    super.initState();
    _buildAtlas().then((img) {
      if (mounted) setState(() => _atlas = img);
    });
  }

  // Generate a tiny 16x16 red square as the atlas. No assets needed.
  Future<ui.Image> _buildAtlas() async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.drawRect(
      const Rect.fromLTWH(0, 0, 16, 16),
      Paint()..color = const Color(0xFFFF0000),
    );
    return recorder.endRecording().toImage(16, 16);
  }

  @override
  Widget build(BuildContext context) {
    if (_atlas == null) {
      return const Center(child: Text('building atlas…'));
    }
    return CustomPaint(
      painter: _OobPainter(_atlas!),
      size: Size.infinite,
    );
  }
}

class _OobPainter extends CustomPainter {
  _OobPainter(this.atlas);
  final ui.Image atlas;

  // 4096 entries — well above the ~1800-entry threshold where the
  // skwasm conversion overflows the wasm stack.
  static const int _count = 4096;

  @override
  void paint(Canvas canvas, Size size) {
    final transforms = List<RSTransform>.generate(_count, (i) {
      final col = (i % 64).toDouble();
      final row = (i ~/ 64).toDouble();
      return RSTransform(1, 0, col * 8, row * 8);
    });
    final rects = List<Rect>.filled(
      _count,
      const Rect.fromLTWH(0, 0, 16, 16),
    );

    // This call is what triggers the crash on stock skwasm.
    canvas.drawAtlas(atlas, transforms, rects, null, null, null, Paint());
  }

  @override
  bool shouldRepaint(covariant _OobPainter oldDelegate) => false;
}
