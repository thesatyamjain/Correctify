import 'dart:async';
import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'llm_channel.dart';

enum ModelStatus {
  notDownloaded,
  downloading,
  ready,
  error,
}

class ModelManager {
  // Model identifier & default direct link (Gemma-2B MediaPipe Task bundle)
  static const String modelFileName = 'gemma-2b-it-cpu-int4.bin';
  
  // Default mirror URL for Gemma 2B MediaPipe task file (hosted on Google Storage / HuggingFace)
  static const String defaultModelUrl =
      'https://storage.googleapis.com/mediapipe-models/llm_inference/gemma-2b-it-cpu-int4.bin';

  static Future<String> getModelPath() async {
    final dir = await getApplicationDocumentsDirectory();
    final modelDir = Directory('${dir.path}/models');
    if (!await modelDir.exists()) {
      await modelDir.create(recursive: true);
    }
    return '${modelDir.path}/$modelFileName';
  }

  static Future<bool> isModelDownloaded() async {
    final path = await getModelPath();
    final file = File(path);
    if (!await file.exists()) return false;
    // Basic verification: model should be at least 100MB
    final len = await file.length();
    return len > 100 * 1024 * 1024;
  }

  static Future<int> getExistingModelSize() async {
    final path = await getModelPath();
    final file = File(path);
    if (await file.exists()) {
      return await file.length();
    }
    return 0;
  }

  /// Downloads the on-device LLM model with progress stream callback (0.0 to 1.0)
  static Stream<double> downloadModel({String? customUrl}) async* {
    final url = Uri.parse(customUrl ?? defaultModelUrl);
    final targetPath = await getModelPath();
    final tempPath = '$targetPath.part';

    final client = http.Client();
    IOSink? sink;
    final tempFile = File(tempPath);
    var completed = false;
    try {
      final request = http.Request('GET', url);
      final response = await client.send(request).timeout(const Duration(seconds: 30));

      if (response.statusCode != 200) {
        throw Exception('Server returned HTTP ${response.statusCode}');
      }

      final contentLength = response.contentLength ?? 0;
      sink = tempFile.openWrite();

      var received = 0;
      await for (final chunk in response.stream.timeout(const Duration(seconds: 30))) {
        sink.add(chunk);
        received += chunk.length;
        if (contentLength > 0) {
          yield received / contentLength;
        } else {
          yield -1.0; // Indeterminate
        }
      }

      await sink.flush();
      await sink.close();
      sink = null;

      final finalFile = File(targetPath);
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tempFile.rename(targetPath);
      completed = true;
      yield 1.0;
    } finally {
      await sink?.close();
      if (!completed && await tempFile.exists()) {
        await tempFile.delete();
      }
      client.close();
    }
  }

  static Future<void> deleteModel() async {
    await LlmChannel.releaseModel();
    final path = await getModelPath();
    final file = File(path);
    if (await file.exists()) {
      await file.delete();
    }
  }
}
