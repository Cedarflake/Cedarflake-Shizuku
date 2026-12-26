import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'activation_controller.dart';

class NativeActivationSource {
  NativeActivationSource({
    this.channel = const MethodChannel('cedarflake.shizuku/activation'),
  });

  final MethodChannel channel;
  Future<void> Function(List<ActivationRequest>)? _onActivation;
  bool _started = false;
  bool _draining = false;
  bool _pending = false;
  bool _closing = false;
  bool _disposed = false;

  Future<void> start(
    Future<void> Function(List<ActivationRequest>) onActivation,
  ) async {
    if (_started || _disposed) {
      throw StateError('The activation source cannot be started again.');
    }
    _started = true;
    _onActivation = onActivation;
    channel.setMethodCallHandler(_handleMethod);
    _draining = true;
    try {
      _dispatch(await channel.invokeMethod<Object?>('ready'));
    } finally {
      _draining = false;
    }
    await _drainPending();
  }

  Future<Object?> _handleMethod(MethodCall call) async {
    if (call.method != 'pending') {
      throw MissingPluginException('Unknown activation method: ${call.method}');
    }
    if (_closing || _disposed) return null;
    _pending = true;
    unawaited(_drainPending().catchError(_reportError));
    return null;
  }

  Future<void> _drainPending() async {
    if (_draining || _closing || _disposed) return;
    _draining = true;
    try {
      while (_pending && !_closing && !_disposed) {
        _pending = false;
        _dispatch(await channel.invokeMethod<Object?>('takePending'));
      }
    } finally {
      _draining = false;
    }
  }

  void _dispatch(Object? value) {
    if (_closing || _disposed) return;
    if (value is! List || value.length > 32) {
      throw const FormatException('Invalid activation batch.');
    }
    if (value.isEmpty) return;
    final batch = List<ActivationRequest>.unmodifiable(
      value.map(_decodeRequest),
    );
    // A later batch can supersede an unfinished open operation.
    unawaited(
      Future<void>.sync(() => _onActivation?.call(batch))
          .catchError(_reportError),
    );
  }

  static ActivationRequest _decodeRequest(Object? item) {
    if (item is! Map ||
        item['arguments'] is! List ||
        item['workingDirectory'] is! String) {
      throw const FormatException('Invalid activation request.');
    }
    final arguments = item['arguments'] as List;
    final directory = item['workingDirectory'] as String;
    if (arguments.length > 64 ||
        directory.isEmpty ||
        directory.length > 131072 ||
        directory.contains('\u0000') ||
        arguments.any(
          (argument) =>
              argument is! String ||
              argument.length > 131072 ||
              argument.contains('\u0000'),
        )) {
      throw const FormatException('Invalid activation arguments.');
    }
    return ActivationRequest(
      List<String>.unmodifiable(arguments.cast<String>()),
      workingDirectory: directory,
    );
  }

  Future<void> beginClose() async {
    if (_disposed || _closing) return;
    _closing = true;
    try {
      await channel.invokeMethod<void>('closing');
    } catch (_) {
      _closing = false;
      rethrow;
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _onActivation = null;
    channel.setMethodCallHandler(null);
  }

  static void _reportError(Object error, StackTrace stack) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stack,
        library: 'activation',
      ),
    );
  }
}
