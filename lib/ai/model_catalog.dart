class ModelDescriptor {
  const ModelDescriptor({
    required this.id,
    required this.name,
    required this.repo,
    required this.fileName,
    required this.approximateSizeBytes,
    required this.recommendation,
  });

  final String id;
  final String name;
  final String repo;
  final String fileName;
  final int approximateSizeBytes;
  final String recommendation;

  Uri get downloadUri => Uri.https(
    'huggingface.co',
    '$repo/resolve/main/$fileName',
    {'download': 'true'},
  );

  static const gemma4E4b = ModelDescriptor(
    id: 'gemma-4-E4B-it',
    name: 'Gemma 4 E4B',
    repo: 'litert-community/gemma-4-E4B-it-litert-lm',
    fileName: 'gemma-4-E4B-it.litertlm',
    approximateSizeBytes: 3654 * 1024 * 1024,
    recommendation: 'Best quality',
  );

  static const gemma4E2b = ModelDescriptor(
    id: 'gemma-4-E2B-it',
    name: 'Gemma 4 E2B',
    repo: 'litert-community/gemma-4-E2B-it-litert-lm',
    fileName: 'gemma-4-E2B-it.litertlm',
    approximateSizeBytes: 2600 * 1024 * 1024,
    recommendation: 'For more devices',
  );

  static const all = [gemma4E4b, gemma4E2b];
}

abstract final class ModelCatalog {
  static const gemma4E4b = ModelDescriptor.gemma4E4b;
  static const gemma4E2b = ModelDescriptor.gemma4E2b;
  static const all = [gemma4E4b, gemma4E2b];
}
