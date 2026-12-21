// RENMA HEALTH — Professional Chat / Camera (ADD-ONLY MODULE)
//
// Standalone preview:
//   flutter run -d chrome -t lib/renma_chat_camera.dart
//
// Prerequisite (ask the project owner before updating pubspec.yaml):
//   flutter pub add camera:^0.12.2
//
// This file does NOT modify Doctor Portal, Pharmacy Dashboard, login, or
// Supabase. Taking/sending a photo in the preview stays on the local device.
// The host chat will receive photo.bytes and send it via its own private,
// access-controlled storage/messages implementation in a later phase.
//
// Works with the `camera` package on Android, iOS, and Web (HTTPS/localhost).
// Windows computer camera is available when running the Flutter WEB target
// in a supported browser; native Windows camera is not covered here.

import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

/// A captured image returned to the chat route; the image is NOT uploaded.
@immutable
class RenmaChatPhoto {
  const RenmaChatPhoto({required this.bytes, required this.fileName});

  final Uint8List bytes;
  final String fileName;
}

/// A camera screen that can be opened from Doctor Portal or Pharmacy Chat.
///
/// Example use from a future chat screen:
/// ```dart
/// final photo = await Navigator.of(context).push<RenmaChatPhoto>(
///   MaterialPageRoute(builder: (_) => const RenmaChatCameraPage()),
/// );
/// if (photo != null) {
///   // Upload privately only after the chat backend and RLS are ready.
///   // photo.bytes; photo.fileName;
/// }
/// ```
class RenmaChatCameraPage extends StatefulWidget {
  const RenmaChatCameraPage({super.key});

  @override
  State<RenmaChatCameraPage> createState() => _RenmaChatCameraPageState();
}

class _RenmaChatCameraPageState extends State<RenmaChatCameraPage> {
  static const Color _navy = Color(0xFF11192D);
  static const Color _emerald = Color(0xFF009D70);
  static const int _maxPhotoBytes = 10 * 1024 * 1024;

  CameraController? _controller;
  List<CameraDescription> _cameras = const [];
  CameraDescription? _selectedCamera;
  Uint8List? _photoBytes;
  String? _error;
  bool _opening = true;
  bool _taking = false;
  int _openGeneration = 0;

  @override
  void initState() {
    super.initState();
    _openCamera();
  }

  Future<void> _openCamera({CameraDescription? choice}) async {
    final generation = ++_openGeneration;
    if (mounted) {
      setState(() {
        _opening = true;
        _error = null;
      });
    }
    CameraController? pending;
    try {
      final cameras = _cameras.isEmpty ? await availableCameras() : _cameras;
      if (cameras.isEmpty) {
        throw StateError('هیچ کامێرایەک نەدۆزرایەوە.');
      }
      final selected = choice ?? cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      pending = CameraController(
        selected,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await pending.initialize();
      if (!mounted || generation != _openGeneration) {
        await pending.dispose();
        return;
      }
      final old = _controller;
      setState(() {
        _controller = pending;
        _selectedCamera = selected;
        _cameras = cameras;
        _opening = false;
      });
      if (old != null) await old.dispose();
    } catch (error) {
      if (pending != null) {
        await pending.dispose();
      }
      if (!mounted || generation != _openGeneration) return;
      setState(() {
        _opening = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _switchCamera() async {
    if (_opening || _taking || _photoBytes != null || _cameras.length < 2) {
      return;
    }
    final next = _cameras.firstWhere(
      (item) => item.name != _selectedCamera?.name,
      orElse: () => _cameras.first,
    );
    await _openCamera(choice: next);
  }

  Future<void> _capture() async {
    final controller = _controller;
    if (_opening || _taking || controller == null ||
        !controller.value.isInitialized || _photoBytes != null) {
      return;
    }
    setState(() {
      _taking = true;
      _error = null;
    });
    try {
      final captured = await controller.takePicture();
      final bytes = await captured.readAsBytes();
      if (bytes.isEmpty) throw StateError('وێنەکە بەتاڵە.');
      if (bytes.length > _maxPhotoBytes) {
        throw StateError('قەبارەی وێنەکە لە ١٠ مێگابایت زیاترە.');
      }
      if (!mounted) return;
      setState(() => _photoBytes = bytes);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'گرتنی وێنە سەرکەوتوو نەبوو: $error');
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  void _retake() {
    setState(() {
      _photoBytes = null;
      _error = null;
    });
  }

  void _usePhoto() {
    final bytes = _photoBytes;
    if (bytes == null) return;
    Navigator.of(context).pop(
      RenmaChatPhoto(
        bytes: bytes,
        fileName: 'renma_chat_${DateTime.now().millisecondsSinceEpoch}.jpg',
      ),
    );
  }

  @override
  void dispose() {
    ++_openGeneration;
    _controller?.dispose();
    super.dispose();
  }

  Widget _cameraContent() {
    if (_photoBytes != null) {
      return Image.memory(
        _photoBytes!,
        fit: BoxFit.contain,
        gaplessPlayback: true,
      );
    }
    if (_opening) {
      return const Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(color: _emerald),
          SizedBox(height: 14),
          Text('کامێرا دەکرێتەوە...',
              style: TextStyle(color: Colors.white)),
        ],
      );
    }
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized ||
        _error != null) {
      return Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.no_photography_outlined,
                color: Colors.white70, size: 48),
            const SizedBox(height: 14),
            const Text('نەتوانرا کامێرا بکرێتەوە.',
                style: TextStyle(color: Colors.white, fontSize: 17)),
            const SizedBox(height: 8),
            const Text(
              'مۆڵەتی کامێرا بدە. لە Web پێویستە localhost یان HTTPS بێت.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 15),
            OutlinedButton.icon(
              onPressed: _openCamera,
              icon: const Icon(Icons.refresh),
              label: const Text('هەوڵدانەوە'),
              style: OutlinedButton.styleFrom(
                foregroundColor: Colors.white,
              ),
            ),
          ],
        ),
      );
    }
    return Center(
      child: AspectRatio(
        aspectRatio: controller.value.aspectRatio,
        child: CameraPreview(controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _photoBytes != null;
    final canTake = !_opening && !_taking && _error == null &&
        _controller?.value.isInitialized == true;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF4F7FA),
        appBar: AppBar(
          backgroundColor: _navy,
          foregroundColor: Colors.white,
          title: const Text('کامێرای چاتی RENMA'),
          centerTitle: false,
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 850),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: Colors.black,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: _cameraContent(),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 9),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(color: Colors.red)),
                    ],
                    const SizedBox(height: 14),
                    if (!hasPhoto)
                      Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          FilledButton.icon(
                            onPressed: canTake ? _capture : null,
                            icon: const Icon(Icons.camera_alt_rounded),
                            label: Text(_taking ? 'چاوەڕوانبە...' : 'وێنە بگرە'),
                            style: FilledButton.styleFrom(
                              backgroundColor: _emerald,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 15),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: canTake && _cameras.length > 1
                                ? _switchCamera
                                : null,
                            icon: const Icon(Icons.cameraswitch_outlined),
                            label: const Text('گۆڕینی کامێرا'),
                          ),
                        ],
                      )
                    else
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          OutlinedButton.icon(
                            onPressed: _retake,
                            icon: const Icon(Icons.refresh),
                            label: const Text('دووبارە وێنە بگرە'),
                          ),
                          FilledButton.icon(
                            onPressed: _usePhoto,
                            icon: const Icon(Icons.send_rounded),
                            label: const Text('بگەڕێوە بۆ چات بە وێنەکە'),
                            style: FilledButton.styleFrom(
                              backgroundColor: _emerald,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 20, vertical: 15),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 10),
                    const Text(
                      'ئەم بەشە تەنها وێنە دەگرێت؛ بێ پەیوەستکردنی چات '
                      'هیچ وێنەیەک بۆ Supabase یان کەسێکی تر نانێردرێت.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11, color: Color(0xFF66758B)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// Self-contained PREVIEW entry point. It does not affect the app's main.dart.
void main() {
  runApp(const RenmaChatCameraPreviewApp());
}

class RenmaChatCameraPreviewApp extends StatelessWidget {
  const RenmaChatCameraPreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: const Color(0xFF009D70)),
      home: const _RenmaCameraPreviewHome(),
    );
  }
}

class _RenmaCameraPreviewHome extends StatefulWidget {
  const _RenmaCameraPreviewHome();

  @override
  State<_RenmaCameraPreviewHome> createState() => _RenmaCameraPreviewHomeState();
}

class _RenmaCameraPreviewHomeState extends State<_RenmaCameraPreviewHome> {
  RenmaChatPhoto? _photo;

  Future<void> _open() async {
    final result = await Navigator.of(context).push<RenmaChatPhoto>(
      MaterialPageRoute(builder: (_) => const RenmaChatCameraPage()),
    );
    if (result != null && mounted) setState(() => _photo = result);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('RENMA CHAT — پێشبینینی کامێرا')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 550),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.all(22),
              children: [
                const Icon(Icons.forum_outlined, size: 50, color: Color(0xFF009D70)),
                const SizedBox(height: 14),
                const Text(
                  'تاقیکردنەوەی کامێرای چاتی دکتۆر و دەرمانساز',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 10),
                const Text(
                  'ئەمە تەنها تاقیکردنەوەی سەربەخۆی کامێرایە. '
                  'هێشتا بە چات یان Supabase نەبەستراوە.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 25),
                FilledButton.icon(
                  onPressed: _open,
                  icon: const Icon(Icons.camera_alt_outlined),
                  label: const Text('کردنەوەی کامێرا'),
                ),
                if (_photo != null) ...[
                  const SizedBox(height: 20),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.memory(_photo!.bytes, height: 280, fit: BoxFit.contain),
                  ),
                  const SizedBox(height: 8),
                  Text('وێنە وەرگیرا: ${_photo!.fileName}',
                      textAlign: TextAlign.center),
                  const Text('وێنەکە بۆ هیچ کەسێک نەنێردراوە.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.deepOrange)),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
