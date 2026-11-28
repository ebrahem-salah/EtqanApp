import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/foundation.dart';
import 'package:zego_express_engine/zego_express_engine.dart';

/// Records mixed room audio (local mic + remote playback streams) via Zego Express SDK
/// into a temporary PCM file and produces a valid WAV file ready for server upload.
class SessionAudioRecorderService {
  bool _isRecording = false;
  String? _rawPcmPath;
  String? _outputWavPath;
  IOSink? _sink;
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  int _dataBytesWritten = 0;
  int _sampleRate = 16000;
  int _channels = 1;
  bool _formatCaptured = false;

  bool get isRecording => _isRecording;
  String? get outputFilePath => _outputWavPath;
  int get dataBytesWritten => _dataBytesWritten;

  Future<String?> startRecording({required String roomId}) async {
    if (_isRecording) return _outputWavPath;

    final safeRoom = roomId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final ts = DateTime.now().millisecondsSinceEpoch;
    final tempDir = Directory.systemTemp.path;
    final rawPath = '$tempDir/etqan_raw_${safeRoom}_$ts.pcm';
    final wavPath = '$tempDir/etqan_rec_${safeRoom}_$ts.wav';

    try {
      final rawFile = File(rawPath);
      if (await rawFile.exists()) {
        await rawFile.delete();
      }
      _sink = rawFile.openWrite(mode: FileMode.writeOnly);
      _buffer.clear();
      _rawPcmPath = rawPath;
      _outputWavPath = wavPath;
      _dataBytesWritten = 0;
      _sampleRate = 16000;
      _channels = 1;
      _formatCaptured = false;
      _isRecording = true;

      ZegoExpressEngine.onMixedAudioData = _handleMixedAudioData;

      final param = ZegoAudioFrameParam(
        ZegoAudioSampleRate.SampleRate16K,
        ZegoAudioChannel.Mono,
      );
      await ZegoExpressEngine.instance.startAudioDataObserver(
        ZegoAudioDataCallbackBitMask.Mixed,
        param,
      );

      return wavPath;
    } catch (e) {
      debugPrint('SessionAudioRecorderService.startRecording error: $e');
      await _cleanupFailedStart();
      rethrow;
    }
  }

  void _handleMixedAudioData(
    Uint8List data,
    int dataLength,
    ZegoAudioFrameParam param,
  ) {
    if (!_isRecording || dataLength <= 0 || _sink == null) return;

    if (!_formatCaptured) {
      final sr = _sampleRateToHz(param.sampleRate);
      if (sr > 0) _sampleRate = sr;
      _channels = param.channel == ZegoAudioChannel.Stereo ? 2 : 1;
      _formatCaptured = true;
    }

    final int sliceLen = dataLength <= data.length ? dataLength : data.length;
    if (sliceLen <= 0) return;

    // Copy immediately since the platform buffer may be reused across frames.
    final copy = Uint8List.fromList(data.sublist(0, sliceLen));
    _buffer.add(copy);
    _dataBytesWritten += sliceLen;

    // Flush roughly once per second (~32 KB @ 16kHz 16-bit mono) to avoid UI-thread I/O jitter.
    if (_buffer.length >= 32768) {
      _sink?.add(_buffer.takeBytes());
    }
  }

  Future<String?> stopRecording() async {
    if (!_isRecording) return _outputWavPath;
    _isRecording = false;
    ZegoExpressEngine.onMixedAudioData = null;

    try {
      await ZegoExpressEngine.instance.stopAudioDataObserver();
    } catch (_) {}

    try {
      if (_buffer.isNotEmpty) {
        _sink?.add(_buffer.takeBytes());
      }
      await _sink?.flush();
      await _sink?.close();
    } catch (_) {}
    _sink = null;

    final rawPath = _rawPcmPath;
    final wavPath = _outputWavPath;
    _rawPcmPath = null;

    if (rawPath == null || wavPath == null || _dataBytesWritten <= 0) {
      await deleteLocalFile(rawPath);
      _outputWavPath = null;
      return null;
    }

    try {
      final rawFile = File(rawPath);
      if (!await rawFile.exists()) {
        _outputWavPath = null;
        return null;
      }

      final int pcmLength = await rawFile.length();
      if (pcmLength <= 0) {
        await rawFile.delete();
        _outputWavPath = null;
        return null;
      }

      final wavFile = File(wavPath);
      final header = _buildWavHeader(
        pcmDataBytes: pcmLength,
        sampleRate: _sampleRate,
        channels: _channels,
        bitsPerSample: 16,
      );

      final outSink = wavFile.openWrite(mode: FileMode.writeOnly);
      outSink.add(header);
      await outSink.addStream(rawFile.openRead());
      await outSink.flush();
      await outSink.close();

      await deleteLocalFile(rawPath);
      return wavPath;
    } catch (e) {
      debugPrint('SessionAudioRecorderService.stopRecording finalize error: $e');
      await deleteLocalFile(rawPath);
      await deleteLocalFile(wavPath);
      _outputWavPath = null;
      return null;
    }
  }

  Future<void> _cleanupFailedStart() async {
    _isRecording = false;
    ZegoExpressEngine.onMixedAudioData = null;
    try {
      await ZegoExpressEngine.instance.stopAudioDataObserver();
    } catch (_) {}
    try {
      await _sink?.close();
    } catch (_) {}
    _sink = null;
    _buffer.clear();
    await deleteLocalFile(_rawPcmPath);
    await deleteLocalFile(_outputWavPath);
    _rawPcmPath = null;
    _outputWavPath = null;
  }

  int _sampleRateToHz(ZegoAudioSampleRate rate) {
    switch (rate) {
      case ZegoAudioSampleRate.SampleRate8K:
        return 8000;
      case ZegoAudioSampleRate.SampleRate16K:
        return 16000;
      case ZegoAudioSampleRate.SampleRate22K:
        return 22050;
      case ZegoAudioSampleRate.SampleRate24K:
        return 24000;
      case ZegoAudioSampleRate.SampleRate32K:
        return 32000;
      case ZegoAudioSampleRate.SampleRate44K:
        return 44100;
      case ZegoAudioSampleRate.SampleRate48K:
        return 48000;
      case ZegoAudioSampleRate.Unknown:
        return 16000;
    }
  }

  Future<void> deleteLocalFile(String? path) async {
    if (path == null || path.isEmpty) return;
    try {
      final f = File(path);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }

  Uint8List _buildWavHeader({
    required int pcmDataBytes,
    required int sampleRate,
    required int channels,
    required int bitsPerSample,
  }) {
    final byteRate = sampleRate * channels * (bitsPerSample ~/ 8);
    final blockAlign = channels * (bitsPerSample ~/ 8);
    final chunkSize = 36 + pcmDataBytes;

    final bd = ByteData(44);
    // "RIFF"
    bd.setUint8(0, 0x52);
    bd.setUint8(1, 0x49);
    bd.setUint8(2, 0x46);
    bd.setUint8(3, 0x46);
    bd.setUint32(4, chunkSize, Endian.little);
    // "WAVE"
    bd.setUint8(8, 0x57);
    bd.setUint8(9, 0x41);
    bd.setUint8(10, 0x56);
    bd.setUint8(11, 0x45);
    // "fmt "
    bd.setUint8(12, 0x66);
    bd.setUint8(13, 0x6D);
    bd.setUint8(14, 0x74);
    bd.setUint8(15, 0x20);
    bd.setUint32(16, 16, Endian.little); // PCM subchunk size
    bd.setUint16(20, 1, Endian.little); // PCM format
    bd.setUint16(22, channels, Endian.little);
    bd.setUint32(24, sampleRate, Endian.little);
    bd.setUint32(28, byteRate, Endian.little);
    bd.setUint16(32, blockAlign, Endian.little);
    bd.setUint16(34, bitsPerSample, Endian.little);
    // "data"
    bd.setUint8(36, 0x64);
    bd.setUint8(37, 0x61);
    bd.setUint8(38, 0x74);
    bd.setUint8(39, 0x61);
    bd.setUint32(40, pcmDataBytes, Endian.little);

    return bd.buffer.asUint8List();
  }
}
