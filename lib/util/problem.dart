import 'package:flutter/services.dart';

import '../ai/external_api.dart';

/// The learner sent a message while no model is loaded.
class NoModelReadyException implements Exception {
  const NoModelReadyException();
}

/// An error in words a learner understands. [message] is an English UI key.
/// [details] holds the technical text, or null when it would add nothing.
({String message, String? details}) describeProblem(Object error) {
  if (error is ExternalApiException) {
    return (message: error.message, details: null);
  }
  if (error is NoModelReadyException) {
    return (
      message:
          'No model is ready yet. Open the model picker to download or select one.',
      details: null,
    );
  }
  if (error is PlatformException) {
    final text = '${error.message ?? ''} ${error.details ?? ''}'.trim();
    final message = switch (error.code) {
      'model_missing' => 'This model is not downloaded yet.',
      'model_downloading' => 'The model is still downloading.',
      'model_corrupt' =>
        'The model file is incomplete. Please download it again.',
      'model_loading' => 'The model is still loading. Try again in a moment.',
      'model_load_failed' when _outOfMemory.hasMatch(text) =>
        'There is not enough free memory. Close other apps or use the smaller model.',
      'model_load_failed' when text.contains('greater than file size') =>
        'The model file is incomplete. Please download it again.',
      'model_load_failed' => 'The model could not be started on this device.',
      'generation_failed' => 'The model stopped with an error.',
      _ => 'Something went wrong.',
    };
    return (message: message, details: '${error.code}\n$text'.trim());
  }
  return (message: 'Something went wrong.', details: '$error');
}

final RegExp _outOfMemory = RegExp(
  r'out of memory|RESOURCE_EXHAUSTED|failed to allocate|cannot allocate|\bOOM\b',
  caseSensitive: false,
);
