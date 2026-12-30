// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../data/local_learning_store.dart';
import '../dictionary/dictionary_card.dart';
import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';

/// A deck shown in the "Add to deck" sheet.
class DeckChoice {
  const DeckChoice({
    required this.id,
    required this.title,
    required this.cardCount,
  });

  final String id;
  final String title;
  final int cardCount;
}

/// What the user chose in the sheet: an existing deck or a new deck name.
class DeckPickerResult {
  const DeckPickerResult.pick(DeckChoice this.deck) : newTitle = null;

  const DeckPickerResult.create(String this.newTitle) : deck = null;

  final DeckChoice? deck;
  final String? newTitle;
}

/// Bottom sheet that saves a dictionary word into a flashcard deck.
///
/// It only chooses a destination; the caller creates the deck and the card so
/// this widget stays independent of storage and easy to test.
/// Asks for a deck and adds [card] to it. `null` when the learner backed out.
Future<({String setId, String title, bool added})?> pickDeckAndAdd(
  BuildContext context,
  LocalLearningStore store,
  DictionaryCardDraft card,
) async {
  final sets = await store.getFlashcardSets();
  if (!context.mounted) return null;
  final result = await showModalBottomSheet<DeckPickerResult>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.scheme.surfaceContainerLow,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
    builder: (_) => DeckPickerSheet(
      decks: [
        for (final set in sets)
          DeckChoice(
            id: '${set['id']}',
            title: '${set['title']}',
            cardCount: (set['card_count'] as num?)?.toInt() ?? 0,
          ),
      ],
    ),
  );
  if (result == null) return null;
  final title = result.deck?.title ?? result.newTitle!.trim();
  final setId =
      result.deck?.id ?? await store.createFlashcardDeck(title: title);
  final added = await store.addFlashcardToSet(
    setId: setId,
    front: card.front,
    back: card.back,
  );
  return (setId: setId, title: title, added: added);
}

/// [pickDeckAndAdd] that also says what happened and offers to open the deck.
Future<void> addToDeck(
  BuildContext context,
  LocalLearningStore store,
  DictionaryCardDraft card, {
  ValueChanged<String>? onOpenDeck,
  EdgeInsets? margin,
}) async {
  final l10n = context.l10n;
  final messenger = ScaffoldMessenger.of(context);
  String message;
  String? setId;
  try {
    final result = await pickDeckAndAdd(context, store, card);
    if (result == null) return;
    setId = result.setId;
    message = l10n.t(
      result.added
          ? 'Added {front} to {deck}'
          : '{front} is already in {deck}',
      {'front': card.front, 'deck': result.title},
    );
  } catch (error) {
    message = l10n.t('Could not add that word: {error}', {'error': error});
  }
  if (!context.mounted) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: margin,
        content: Text(message),
        action: onOpenDeck == null || setId == null
            ? null
            : SnackBarAction(
                label: l10n.t('Open deck'),
                // The default is too dark to read on the snack bar.
                textColor: context.scheme.onInverseSurface,
                onPressed: () => onOpenDeck(setId!),
              ),
      ),
    );
}

class DeckPickerSheet extends StatefulWidget {
  const DeckPickerSheet({required this.decks, super.key});

  final List<DeckChoice> decks;

  @override
  State<DeckPickerSheet> createState() => _DeckPickerSheetState();
}

class _DeckPickerSheetState extends State<DeckPickerSheet> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  void _create() {
    final title = _name.text.trim();
    if (title.isEmpty) {
      _nameFocus.requestFocus();
      return;
    }
    Navigator.of(context).pop(DeckPickerResult.create(title));
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final x = ExpressiveColors.of(context);
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SafeArea(
        top: false,
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            20,
            10,
            20,
            18 + MediaQuery.paddingOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                context.l10n.t('Add to deck'),
                style: TextStyle(
                  color: scheme.onSurface,
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                widget.decks.isEmpty
                    ? context.l10n.t(
                        'Create your first deck and this word becomes its first card.',
                      )
                    : context.l10n.t('Choose a deck, or create a new one.'),
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 14,
                  height: 1.3,
                ),
              ),
              if (widget.decks.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(
                  context.l10n.t('YOUR DECKS'),
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                for (final deck in widget.decks)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: x.tile,
                      borderRadius: BorderRadius.circular(18),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.of(
                          context,
                        ).pop(DeckPickerResult.pick(deck)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: Icon(
                                  Icons.style_rounded,
                                  color: scheme.primary,
                                  size: 21,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      deck.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: x.ink,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      context.l10n.count(
                                        '{count} card',
                                        '{count} cards',
                                        deck.cardCount,
                                      ),
                                      style: TextStyle(
                                        color: scheme.onSurfaceVariant,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                Icons.add_circle_outline_rounded,
                                color: scheme.primary,
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 14),
              Text(
                context.l10n.t('NEW DECK'),
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.1,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _name,
                      focusNode: _nameFocus,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _create(),
                      style: TextStyle(color: scheme.onSurface, fontSize: 16),
                      decoration: InputDecoration(
                        hintText: context.l10n.t('Deck name'),
                        filled: true,
                        fillColor: scheme.surfaceContainerHighest,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 15,
                          vertical: 13,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(
                    onPressed: _create,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(92, 50),
                      shape: const StadiumBorder(),
                      textStyle: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: Text(context.l10n.t('Create')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
