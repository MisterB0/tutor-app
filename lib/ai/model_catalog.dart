class ModelDescriptor {
  const ModelDescriptor({
    required this.id,
    required this.name,
    required this.repo,
    required this.revision,
    required this.fileName,
    required this.approximateSizeBytes,
    required this.recommendation,
  });

  final String id;
  final String name;
  final String repo;

  /// Commit of the model repository. The file at `main` can change to a format
  /// that the LiteRT-LM version of the app cannot read, as it did on
  /// 2026-12-14. Raise both together.
  final String revision;
  final String fileName;
  final int approximateSizeBytes;
  final String recommendation;

  Uri get downloadUri => Uri.https(
    'huggingface.co',
    '$repo/resolve/$revision/$fileName',
    {'download': 'true'},
  );

  static const gemma4E4b = ModelDescriptor(
    id: 'gemma-4-E4B-it',
    name: 'Gemma 4 E4B',
    repo: 'litert-community/gemma-4-E4B-it-litert-lm',
    revision: 'b36a48015f01c40eb6f973fc4dd3b7e67d1f734e',
    fileName: 'gemma-4-E4B-it.litertlm',
    approximateSizeBytes: 3486040064,
    recommendation: 'Best quality',
  );

  static const gemma4E2b = ModelDescriptor(
    id: 'gemma-4-E2B-it',
    name: 'Gemma 4 E2B',
    repo: 'litert-community/gemma-4-E2B-it-litert-lm',
    revision: 'c6a1202a829ddd234650c1adaebfa7215c935c8b',
    fileName: 'gemma-4-E2B-it.litertlm',
    approximateSizeBytes: 2481831936,
    recommendation: 'For more devices',
  );

  /// Text only and without the app's tools; here to compare with E2B.
  static const lfm3 = ModelDescriptor(
    id: 'LFM3-1.7B_mixed_int4_ekv4096',
    name: 'LFM3 1.7B',
    repo: 'litert-community/LFM3-1.7B-LiteRT',
    revision: '19480fe6a578396991728c48981cbf39407f6bf8',
    fileName: 'LFM3-1.7B_mixed_int4_ekv4096.litertlm',
    approximateSizeBytes: 1441693696,
    recommendation: 'Experimental',
  );

  static const all = [gemma4E4b, gemma4E2b, lfm3];
}

abstract final class ModelCatalog {
  static const gemma4E4b = ModelDescriptor.gemma4E4b;
  static const gemma4E2b = ModelDescriptor.gemma4E2b;
  static const lfm3 = ModelDescriptor.lfm3;
  static const all = ModelDescriptor.all;
}
