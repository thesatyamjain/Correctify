import 'dart:async';
import 'package:flutter/services.dart';

class IncomingPayload {
  final String? text;
  final bool isReadOnly;
  final String? action;

  IncomingPayload({
    this.text,
    required this.isReadOnly,
    this.action,
  });

  bool get isProcessText => action == 'android.intent.action.PROCESS_TEXT';
  bool get canReplaceInPlace => isProcessText && !isReadOnly;
}

class LlmChannel {
  static const MethodChannel _channel = MethodChannel('com.correctify.app/llm');

  /// Fetches any text handed over via Android Intent (PROCESS_TEXT or SEND)
  static Future<IncomingPayload> getIncomingText() async {
    try {
      final res = await _channel.invokeMethod<Map>('getIncomingText');
      if (res == null) {
        return IncomingPayload(isReadOnly: true);
      }
      return IncomingPayload(
        text: res['text'] as String?,
        isReadOnly: res['isReadOnly'] as bool? ?? true,
        action: res['action'] as String?,
      );
    } catch (_) {
      return IncomingPayload(isReadOnly: true);
    }
  }

  /// Finishes the activity and replaces highlighted text directly in the caller app
  static Future<bool> finishWithReplacement(String replacementText) async {
    try {
      final res = await _channel.invokeMethod<bool>(
        'finishWithReplacement',
        {'text': replacementText},
      );
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Initializes MediaPipe GenAI LlmInference with the provided local .bin / .task file
  static Future<bool> initModel(String modelPath) async {
    try {
      final res = await _channel.invokeMethod<bool>(
        'initModel',
        {'modelPath': modelPath},
      );
      return res ?? false;
    } catch (e) {
      rethrow;
    }
  }

  /// Checks if MediaPipe is actively loaded in memory
  static Future<bool> isModelLoaded() async {
    try {
      final res = await _channel.invokeMethod<bool>('isModelLoaded');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Releases the in-memory MediaPipe LLM instance
  static Future<void> releaseModel() async {
    try {
      await _channel.invokeMethod<bool>('releaseModel');
    } catch (_) {}
  }

  /// Executes on-device inference using MediaPipe Task
  static Future<String> generate(String prompt) async {
    final res = await _channel.invokeMethod<String>(
      'generate',
      {'prompt': prompt},
    );
    return res ?? '';
  }

  /// Checks if the Live Floating Assistant AccessibilityService is enabled
  static Future<bool> isAccessibilityEnabled() async {
    try {
      final res = await _channel.invokeMethod<bool>('isAccessibilityEnabled');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Opens Android Accessibility Settings so the user can enable Live Floating Assistant
  static Future<void> openAccessibilitySettings() async {
    try {
      await _channel.invokeMethod<bool>('openAccessibilitySettings');
    } catch (_) {}
  }
}
