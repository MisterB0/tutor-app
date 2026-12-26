import '../data/local_learning_store.dart';
import 'path_models.dart';
import 'path_progress.dart';

/// Where the app opens after startup.
enum HomeMode { chat, path }

/// Learner-facing Story path preferences. Stored under the `path_*` and
/// `home_mode` keys in the existing `app_settings` table; no new table or
/// migration is needed for these.
class PathPreferences {
  const PathPreferences({
    this.homeMode = HomeMode.chat,
    this.startUnitId,
    this.interests = const [],
    this.placementDone = false,
    this.showRomaji = true,
    this.showKanji = false,
  });

  final HomeMode homeMode;

  /// Unit the learner placed into. Null means start at the first unit.
  final String? startUnitId;
  final List<String> interests;
  final bool placementDone;
  final bool showRomaji;

  /// Kanji with readings instead of kana alone.
  final bool showKanji;

  PathPreferences copyWith({
    HomeMode? homeMode,
    String? startUnitId,
    List<String>? interests,
    bool? placementDone,
    bool? showRomaji,
    bool? showKanji,
  }) => PathPreferences(
    homeMode: homeMode ?? this.homeMode,
    startUnitId: startUnitId ?? this.startUnitId,
    interests: interests ?? this.interests,
    placementDone: placementDone ?? this.placementDone,
    showRomaji: showRomaji ?? this.showRomaji,
    showKanji: showKanji ?? this.showKanji,
  );

  static PathPreferences fromSettings(Map<String, String> settings) {
    final mode = settings['home_mode'] == 'path' ? HomeMode.path : HomeMode.chat;
    final startUnit = settings['path_start_unit']?.trim();
    final interests = (settings['path_interests'] ?? '')
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList(growable: false);
    return PathPreferences(
      homeMode: mode,
      startUnitId: startUnit == null || startUnit.isEmpty ? null : startUnit,
      interests: interests,
      placementDone: settings['path_placement_done'] == '1',
      showRomaji: settings['path_show_romaji'] != '0',
      showKanji: settings['path_show_kanji'] == '1',
    );
  }

  Map<String, String> toSettings() => {
    'home_mode': homeMode == HomeMode.path ? 'path' : 'chat',
    'path_start_unit': startUnitId ?? '',
    'path_interests': interests.join(','),
    'path_placement_done': placementDone ? '1' : '0',
    'path_show_romaji': showRomaji ? '1' : '0',
    'path_show_kanji': showKanji ? '1' : '0',
  };

  static const List<String> settingKeys = [
    'home_mode',
    'path_start_unit',
    'path_interests',
    'path_placement_done',
    'path_show_romaji',
    'path_show_kanji',
  ];
}

extension PathPreferencesStore on LocalLearningStore {
  Future<PathPreferences> loadPathPreferences() async =>
      PathPreferences.fromSettings(await getSettings(PathPreferences.settingKeys));

  Future<void> savePathPreferences(PathPreferences preferences) async {
    for (final entry in preferences.toSettings().entries) {
      await setSetting(entry.key, entry.value);
    }
  }
}

/// A single placement answer: the assessed unit and whether the learner wants
/// to start there.
class PathPlacementResult {
  const PathPlacementResult({
    required this.startUnit,
    required this.correct,
    required this.total,
  });

  final PathUnit startUnit;
  final int correct;
  final int total;

  /// Nodes the placement skips. Marked done without stars so the path stays
  /// visible and replayable.
  List<String> skippedNodeIds(PathCurriculum curriculum) =>
      PathProgress.nodesBeforeUnit(curriculum, startUnit.id);
}
