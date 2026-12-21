import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

/// Preserve the existing native Android/iOS/desktop audio implementation.
class RenmaVoicePlayer {
  final AudioPlayer _player = AudioPlayer();

  String get diagnostics => 'native';

  Stream<void> get onPlayerComplete => _player.onPlayerComplete;

  Future<void> playWav(Uint8List bytes) =>
      _player.play(BytesSource(bytes, mimeType: 'audio/wav'), volume: 1.0);

  Uint8List? _prepared;
  Future<void> prepareWav(Uint8List bytes) async {
    await stop();
    _prepared = bytes;
  }
  Future<void> playPrepared() {
    final bytes = _prepared;
    if (bytes == null) throw StateError('Audio is not prepared.');
    return playWav(bytes);
  }
  Future<void> stop() {
    _prepared = null;
    return _player.stop();
  }
  Future<void> dispose() => _player.dispose();
}
