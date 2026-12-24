import 'external_api.dart';
import 'model_catalog.dart';
import 'model_router.dart';

/// One line of the model selection.
class ModelOption {
  const ModelOption({
    required this.id,
    required this.name,
    this.available = true,
    this.favorite = false,
  });

  final String id;
  final String name;

  /// False for a local model that is not downloaded yet.
  final bool available;
  final bool favorite;

  /// Name of the provider, or null for a model on this phone.
  String? get provider => isExternalModel(id)
      ? ExternalProvider.byId(parseExternalModel(id).providerId).name
      : null;
}

String modelDisplayName(String id) => isExternalModel(id)
    ? parseExternalModel(id).model
    : ModelCatalog.all.where((model) => model.id == id).firstOrNull?.name ?? id;

/// All models for the selection: favorites first, in the order they were
/// marked, then local models, then those of the external provider.
List<ModelOption> modelOptions({
  required Set<String> installed,
  required List<String> external,
  required List<String> favorites,
}) {
  final ids = <String>{
    for (final model in ModelCatalog.all) model.id,
    ...installed,
    ...external,
  };
  final starred = favorites.where(ids.contains).toSet();
  return [
    for (final id in {...starred, ...ids})
      ModelOption(
        id: id,
        name: modelDisplayName(id),
        available: isExternalModel(id) || installed.contains(id),
        favorite: starred.contains(id),
      ),
  ];
}
