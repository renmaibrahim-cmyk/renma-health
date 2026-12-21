// RENMA VOICE V3.2: raw PCM diagnostics and direct AudioBuffer playback.
import 'dart:async';
import 'dart:js_interop';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:web/web.dart' as wa;

class RenmaVoicePlayer {
  final _completed = StreamController<void>.broadcast();
  wa.AudioContext? _context;
  wa.AudioBuffer? _buffer;
  wa.AudioBufferSourceNode? _source;
  JSFunction? _ended;
  bool _disposed = false;
  int _generation = 0;
  String _diagnostics = '';

  Stream<void> get onPlayerComplete => _completed.stream;
  String get diagnostics => _diagnostics;

  Future<void> prepareWav(Uint8List bytes) async {
    if (_disposed) throw StateError('Audio player is closed.');
    await stop();
    if (_disposed) throw StateError('Audio player is closed.');
    final generation = ++_generation;
    // Inspect the received PCM before handing anything to the browser.
    // RENMA records standard PCM signed 16-bit little-endian WAV.
    if (bytes.length < 44 || bytes.length > 10 * 1024 * 1024) {
      throw StateError('V3.2: Invalid WAV length ${bytes.length}');
    }
    final data = ByteData.sublistView(bytes);
    String tag(int offset) => String.fromCharCodes(bytes.sublist(offset, offset + 4));
    if (tag(0) != 'RIFF' || tag(8) != 'WAVE') {
      throw StateError('V3.2: WAV RIFF header missing.');
    }
    final riffEnd = data.getUint32(4, Endian.little) + 8;
    if (riffEnd > bytes.length || riffEnd < 44) {
      throw StateError('V3.2: Invalid RIFF length.');
    }
    int? fmtOffset;
    int? pcmOffset;
    int? pcmLength;
    for (var p = 12; p + 8 <= riffEnd;) {
      final kind = tag(p);
      final size = data.getUint32(p + 4, Endian.little);
      final start = p + 8;
      if (size > riffEnd - start) {
        throw StateError('V3.2: Truncated WAV chunk.');
      }
      if (kind == 'fmt ' && size >= 16) fmtOffset ??= start;
      if (kind == 'data' && pcmOffset == null) {
        pcmOffset = start;
        pcmLength = size;
      }
      p = start + size + (size.isOdd ? 1 : 0);
    }
    if (fmtOffset == null || pcmOffset == null || pcmLength == null) {
      throw StateError('V3.2: WAV format or PCM data missing.');
    }
    final format = data.getUint16(fmtOffset, Endian.little);
    final channels = data.getUint16(fmtOffset + 2, Endian.little);
    final sampleRate = data.getUint32(fmtOffset + 4, Endian.little);
    final blockAlign = data.getUint16(fmtOffset + 12, Endian.little);
    final bits = data.getUint16(fmtOffset + 14, Endian.little);
    if (format != 1 || (channels != 1 && channels != 2) || bits != 16 ||
        blockAlign != channels * 2 || sampleRate < 8000 || sampleRate > 96000 ||
        pcmLength == 0 || pcmLength % blockAlign != 0) {
      throw StateError('V3.2: Unsupported WAV (PCM16 mono/stereo required).');
    }
    final frames = pcmLength ~/ blockAlign;
    final samples = List.generate(channels, (_) => Float32List(frames));
    var rawPeak = 0;
    double sum = 0;
    for (var i = 0; i < frames; i++) {
      for (var c = 0; c < channels; c++) {
        final n = data.getInt16(pcmOffset + (i * channels + c) * 2, Endian.little);
        final magnitude = n.abs();
        if (magnitude > rawPeak) rawPeak = magnitude;
        final value = n / 32768.0;
        samples[c][i] = value;
        sum += value * value;
      }
    }
    final rms = math.sqrt(sum / (frames * channels));
    _diagnostics = 'V3.2 | ${bytes.length} bytes | '
        '${(frames / sampleRate).toStringAsFixed(2)}s | '
        'rawPeak=$rawPeak/32768 | RMS=${rms.toStringAsFixed(6)}';
    if (rawPeak == 0) {
      throw StateError('Received PCM is all zero: $_diagnostics');
    }
    // Bypass decodeAudioData: convert the PCM directly into an AudioBuffer.
    final context = _context ??= wa.AudioContext();
    final buffer = context.createBuffer(channels, frames, sampleRate);
    double bufferPeak = 0;
    for (var c = 0; c < channels; c++) {
      buffer.copyToChannel(samples[c].toJS, c);
      for (final value in buffer.getChannelData(c).toDart) {
        final magnitude = value.abs();
        if (magnitude > bufferPeak) bufferPeak = magnitude;
      }
    }
    _diagnostics = '$_diagnostics | bufferPeak=${bufferPeak.toStringAsFixed(6)}';
    if (_disposed || generation != _generation) {
      throw StateError('Audio preparation was cancelled.');
    }
    if (bufferPeak == 0) {
      throw StateError('PCM transfer to AudioBuffer failed: $_diagnostics');
    }
    _buffer = buffer;
  }

  // Resume must be invoked synchronously within the second user gesture.
  Future<void> playPrepared() {
    final context = _context;
    final buffer = _buffer;
    if (_disposed || context == null || buffer == null || _source != null) {
      throw StateError('Audio is not prepared or already playing.');
    }
    final generation = _generation;
    final resume = context.resume().toDart;
    return _start(context, buffer, generation, resume);
  }

  Future<void> _start(wa.AudioContext context, wa.AudioBuffer buffer,
      int generation, Future<dynamic> resume) async {
    await resume.timeout(const Duration(seconds: 10));
    if (_disposed || generation != _generation) {
      throw StateError('Audio playback was cancelled.');
    }
    if (context.state != 'running') {
      throw StateError('AudioContext state: ${context.state}');
    }
    final destination = context.destination;
    final source = context.createBufferSource()..buffer = buffer;
    source.connect(destination);
    _source = source;
    final ended = ((wa.Event _) {
      if (_disposed || generation != _generation) return;
      _diagnostics = '$_diagnostics | ended';
      _completed.add(null);
      unawaited(stop());
    }).toJS;
    _ended = ended;
    source.addEventListener('ended', ended);
    source.start(0);
    _diagnostics = '$_diagnostics | context=${context.state}';
  }

  Future<void> playWav(Uint8List bytes) async {
    await prepareWav(bytes);
    await playPrepared();
  }

  Future<void> stop() async {
    ++_generation;
    final source = _source;
    final ended = _ended;
    _source = null;
    _ended = null;
    _buffer = null;
    // Invalidate callbacks before stopping, and disconnect immediately.
    if (source != null) {
      if (ended != null) source.removeEventListener('ended', ended);
      try { source.stop(0); } catch (_) {}
      try { source.disconnect(); } catch (_) {}
    }
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await stop();
    final context = _context;
    _context = null;
    try { if (context != null) await context.close().toDart; } catch (_) {}
    await _completed.close();
  }
}
