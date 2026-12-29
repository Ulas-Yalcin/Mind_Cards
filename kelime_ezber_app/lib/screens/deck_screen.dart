import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_card_swiper/flutter_card_swiper.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:provider/provider.dart';

import '../models/flashcard_model.dart';
import '../providers/game_provider.dart';
import '../services/backup_service.dart';
import '../services/file_service.dart';
import '../utils/theme_helper.dart';
import '../widgets/flashcard_widget.dart';
import '../widgets/swipe_counter_widget.dart';
import 'settings_screen.dart';

enum _CardSort { newest, oldest, term }

class DeckScreen extends StatefulWidget {
  const DeckScreen({super.key, required this.language, this.category});

  final Language language;
  final String? category;

  @override
  State<DeckScreen> createState() => _DeckScreenState();
}

class _DeckScreenState extends State<DeckScreen> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  final _swiperController = CardSwiperController();
  FlutterTts? _speech;
  final _selectedIds = <String>{};
  final _answerHistory = <({Flashcard card, bool known})>[];
  final _missedCards = <Flashcard>[];
  final _cardResetVersion = <String, int>{};

  String _query = '';
  DateTime? _dateCutoff;
  _CardSort _sort = _CardSort.newest;
  bool _favoritesOnly = false;
  bool _isGameMode = false;
  bool _isCardFlipped = false;
  bool _isBusy = false;
  int _roundKey = 0;
  int? _swipePointer;
  Offset? _swipeStartPosition;
  List<Flashcard> _roundCards = [];

  @override
  void dispose() {
    _searchController.dispose();
    _scrollController.dispose();
    unawaited(_swiperController.dispose());
    final speech = _speech;
    if (speech != null) unawaited(speech.stop());
    super.dispose();
  }

  List<Flashcard> _visibleCards(GameProvider provider) {
    final query = _query.trim().toLowerCase();
    final cards = provider.getCards(widget.language, category: widget.category);
    final result = cards.where((card) {
      if (_favoritesOnly && !card.isFavorite) return false;
      if (_dateCutoff != null &&
          (card.createdAt == null ||
              card.createdAt!.isAfter(
                DateTime(
                  _dateCutoff!.year,
                  _dateCutoff!.month,
                  _dateCutoff!.day,
                  23,
                  59,
                  59,
                  999,
                ),
              ))) {
        return false;
      }
      if (query.isEmpty) return true;
      return card.term.toLowerCase().contains(query) ||
          card.definition.toLowerCase().contains(query);
    }).toList();

    switch (_sort) {
      case _CardSort.newest:
        result.sort((a, b) {
          final dateOrder = _compareDatesWithUnknownLast(a, b);
          if (dateOrder != 0 || (a.createdAt != null && b.createdAt != null)) {
            return dateOrder;
          }
          return a.term.toLowerCase().compareTo(b.term.toLowerCase());
        });
      case _CardSort.oldest:
        result.sort((a, b) {
          final dateOrder = _compareDatesWithUnknownLast(a, b, newest: false);
          if (dateOrder != 0 || (a.createdAt != null && b.createdAt != null)) {
            return dateOrder;
          }
          return a.term.toLowerCase().compareTo(b.term.toLowerCase());
        });
      case _CardSort.term:
        result.sort((a, b) {
          if (a.createdAt == null && b.createdAt != null) return 1;
          if (a.createdAt != null && b.createdAt == null) return -1;
          return a.term.toLowerCase().compareTo(b.term.toLowerCase());
        });
    }
    return result;
  }

  int _compareDatesWithUnknownLast(
    Flashcard a,
    Flashcard b, {
    bool newest = true,
  }) {
    if (a.createdAt == null || b.createdAt == null) {
      if (a.createdAt == null && b.createdAt == null) return 0;
      return a.createdAt == null ? 1 : -1;
    }
    return newest
        ? b.createdAt!.compareTo(a.createdAt!)
        : a.createdAt!.compareTo(b.createdAt!);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GameProvider>();
    final cards = _visibleCards(provider);
    final title =
        widget.category ??
        (widget.language == Language.english ? 'İngilizce' : 'Almanca');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selectedIds.isNotEmpty
              ? '${_selectedIds.length} kart seçildi'
              : _isGameMode
              ? '$title • Çalışma'
              : title,
        ),
        actions: [
          if (!_isGameMode) ...[
            IconButton(
              tooltip: 'Tümünü seç / seçimi kaldır',
              onPressed: cards.isEmpty ? null : () => _toggleSelectAll(cards),
              icon: Icon(
                _selectedIds.length == cards.length && cards.isNotEmpty
                    ? Icons.deselect_rounded
                    : Icons.checklist_rounded,
              ),
            ),
            if (_selectedIds.isNotEmpty) ...[
              IconButton(
                tooltip: 'Seçilenlerin favori durumunu değiştir',
                onPressed: () => _toggleSelectedFavorites(provider, cards),
                icon: const Icon(Icons.star_rounded),
              ),
              IconButton(
                tooltip: 'Seçilenleri dışa aktar',
                onPressed: () => _exportSelected(provider),
                icon: const Icon(Icons.ios_share_rounded),
              ),
              IconButton(
                tooltip: 'Seçilenleri sil',
                onPressed: () => _deleteSelected(provider),
                icon: const Icon(Icons.delete_outline_rounded),
              ),
            ] else ...[
              IconButton(
                tooltip: 'Çalışmaya başla',
                onPressed: cards.isEmpty
                    ? null
                    : () => _startGame(provider, cards),
                icon: const Icon(Icons.play_arrow_rounded),
              ),
              PopupMenuButton<String>(
                tooltip: 'Diğer işlemler',
                onSelected: (value) {
                  if (value == 'import') _importFile(provider);
                  if (value == 'export') _exportAll(provider);
                  if (value == 'settings') _openSettings();
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: 'import',
                    child: ListTile(
                      leading: Icon(Icons.upload_file_rounded),
                      title: Text('Dosyadan içe aktar'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'export',
                    child: ListTile(
                      leading: Icon(Icons.ios_share_rounded),
                      title: Text('Desteyi dışa aktar'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'settings',
                    child: ListTile(
                      leading: Icon(Icons.tune_rounded),
                      title: Text('Ayarlar'),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ],
              ),
            ],
          ] else ...[
            IconButton(
              tooltip: 'Son kaydırmayı geri al',
              onPressed: _answerHistory.isEmpty || _isBusy ? null : _undoLast,
              icon: const Icon(Icons.undo_rounded),
            ),
            IconButton(
              tooltip: 'Kartları yeniden karıştır',
              onPressed: _isBusy ? null : _shuffleGame,
              icon: const Icon(Icons.shuffle_rounded),
            ),
            IconButton(
              tooltip: 'Listeye dön',
              onPressed: () => setState(() => _isGameMode = false),
              icon: const Icon(Icons.list_alt_rounded),
            ),
          ],
        ],
      ),
      body: _isGameMode ? _buildGame(provider) : _buildList(provider, cards),
      floatingActionButton: !_isGameMode && _selectedIds.isEmpty
          ? FloatingActionButton.extended(
              onPressed: _addCard,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Kart ekle'),
            )
          : null,
    );
  }

  Widget _buildList(GameProvider provider, List<Flashcard> cards) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Kelime veya anlam ara',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Aramayı temizle',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close_rounded),
                    ),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              DropdownButton<_CardSort>(
                value: _sort,
                underline: const SizedBox.shrink(),
                borderRadius: BorderRadius.circular(16),
                icon: const Icon(Icons.sort_rounded),
                items: const [
                  DropdownMenuItem(
                    value: _CardSort.newest,
                    child: Text('En yeni'),
                  ),
                  DropdownMenuItem(
                    value: _CardSort.oldest,
                    child: Text('En eski'),
                  ),
                  DropdownMenuItem(
                    value: _CardSort.term,
                    child: Text('Kelime A-Z'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _sort = value);
                },
              ),
              FilterChip(
                label: const Text('Favoriler'),
                avatar: const Icon(Icons.star_rounded, size: 18),
                selected: _favoritesOnly,
                onSelected: (value) => setState(() => _favoritesOnly = value),
              ),
              ActionChip(
                avatar: const Icon(Icons.event_rounded, size: 18),
                label: Text(
                  _dateCutoff == null
                      ? 'Tarihe göre'
                      : '${_formatDate(_dateCutoff!)} ve öncesi',
                ),
                onPressed: _chooseDateCutoff,
              ),
              if (_dateCutoff != null)
                IconButton(
                  tooltip: 'Tarih filtresini temizle',
                  onPressed: () => setState(() => _dateCutoff = null),
                  icon: const Icon(Icons.filter_alt_off_rounded),
                ),
            ],
          ),
        ),
        Expanded(
          child: cards.isEmpty
              ? _emptyListState()
              : Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: true,
                  interactive: true,
                  child: ScrollbarTheme(
                    data: ScrollbarThemeData(
                      thumbColor: WidgetStatePropertyAll(
                        Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.82),
                      ),
                      trackColor: WidgetStatePropertyAll(
                        Theme.of(context).colorScheme.surfaceContainerHighest,
                      ),
                      trackBorderColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      thickness: const WidgetStatePropertyAll(8),
                      radius: const Radius.circular(20),
                      minThumbLength: 48,
                    ),
                    child: ListView.builder(
                      controller: _scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: cards.length,
                      itemBuilder: (context, index) =>
                          _buildCardTile(provider, cards[index]),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  Widget _buildCardTile(GameProvider provider, Flashcard card) {
    final selected = _selectedIds.contains(card.id);
    final articleColor = ThemeHelper.getArticleColor(card.article);
    final info = <String>[];
    if (provider.showCardDates) {
      info.add(
        card.createdAt == null
            ? 'Tarih bilinmiyor'
            : _formatDate(card.createdAt!),
      );
    }
    if (provider.showCardStats) {
      info.add('✓ ${card.knownCount}  ·  ↻ ${card.unknownCount}');
    }

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onLongPress: () => _toggleSelection(card.id),
        onTap: () {
          if (_selectedIds.isNotEmpty) {
            _toggleSelection(card.id);
          } else {
            _editCard(card);
          }
        },
        child: Container(
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: selected
                    ? Theme.of(context).colorScheme.primary
                    : articleColor.withValues(alpha: 0.75),
                width: 5,
              ),
            ),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    card.term,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color:
                          card.language == Language.german &&
                              card.article != null
                          ? articleColor
                          : null,
                    ),
                  ),
                ),
                if (provider.showArticles &&
                    card.language == Language.german &&
                    card.article != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _ArticleChip(
                      article: card.article!,
                      color: articleColor,
                    ),
                  ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.definition,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (info.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      info.join('   •   '),
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            trailing: SizedBox(
              width: 88,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  IconButton(
                    tooltip: card.isFavorite
                        ? 'Favorilerden çıkar'
                        : 'Favorilere ekle',
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        _runCardAction(() => provider.toggleFavorite(card.id)),
                    icon: Icon(
                      card.isFavorite
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      color: card.isFavorite ? const Color(0xFFE6A32E) : null,
                    ),
                  ),
                  if (_selectedIds.isNotEmpty)
                    Icon(
                      selected
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: selected
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.outline,
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGame(GameProvider provider) {
    if (_roundCards.isEmpty) return _emptyListState();
    final flipRequired = !_isCardFlipped;

    return Column(
      children: [
        const SwipeCounterWidget(),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Stack(
              children: [
                Listener(
                  onPointerDown: _onSwipePointerDown,
                  onPointerMove: _onSwipePointerMove,
                  onPointerUp: _onSwipePointerFinished,
                  onPointerCancel: _onSwipePointerFinished,
                  child: CardSwiper(
                    key: ValueKey(_roundKey),
                    controller: _swiperController,
                    cardsCount: _roundCards.length,
                    numberOfCardsDisplayed: math.min(2, _roundCards.length),
                    isLoop: false,
                    isDisabled: _isBusy || flipRequired,
                    allowedSwipeDirection:
                        const AllowedSwipeDirection.symmetric(horizontal: true),
                    duration: Duration(
                      milliseconds: provider.animationsEnabled ? 320 : 1,
                    ),
                    maxAngle: 18,
                    threshold: 40,
                    cardBuilder: (context, index, _, _) {
                      final card = _roundCards[index];
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          FlashcardWidget(
                            key: ValueKey(
                              '$_roundKey-${card.id}-'
                              '${_cardResetVersion[card.id] ?? 0}',
                            ),
                            card: card,
                            reverseSides: provider.reverseCards,
                            showArticle: provider.showArticles,
                            showStats: provider.showCardStats,
                            textScale: provider.textScale,
                            onFlipChanged: (flipped) {
                              if (index == _currentCardIndex) {
                                setState(() => _isCardFlipped = flipped);
                                if (flipped && provider.speakOnFlip) {
                                  _speak(card.term, card.language);
                                }
                              }
                            },
                            onSpeak: (text) => _speak(text, card.language),
                          ),
                        ],
                      );
                    },
                    onSwipe: _handleSwipe,
                    onUndo: (previousIndex, currentIndex, direction) => true,
                    onEnd: _showRoundSummary,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 16),
          child: Row(
            children: [
              _SwipeButton(
                tooltip: 'Tekrar et',
                icon: Icons.close_rounded,
                color: const Color(0xFFD66A36),
                onPressed: flipRequired || _isBusy
                    ? null
                    : () => _swiperController.swipe(CardSwiperDirection.left),
              ),
              const Spacer(),
              _SwipeButton(
                tooltip: 'Biliyorum',
                icon: Icons.check_rounded,
                color: const Color(0xFF218765),
                onPressed: flipRequired || _isBusy
                    ? null
                    : () => _swiperController.swipe(CardSwiperDirection.right),
              ),
            ],
          ),
        ),
      ],
    );
  }

  int? get _currentCardIndex {
    if (_roundCards.isEmpty) return null;
    final answered = _answerHistory.length;
    return answered < _roundCards.length ? answered : null;
  }

  Future<bool> _handleSwipe(
    int previousIndex,
    int? currentIndex,
    CardSwiperDirection direction,
  ) async {
    if (!_isCardFlipped) {
      _showMessage('Önce kartı çevir', duration: const Duration(seconds: 2));
      return false;
    }
    final provider = context.read<GameProvider>();
    final card = _roundCards[previousIndex];
    final known = direction.isCloseTo(CardSwiperDirection.right);

    setState(() => _isBusy = true);
    try {
      if (provider.hapticsEnabled) {
        if (known) {
          await HapticFeedback.lightImpact();
        } else {
          await HapticFeedback.mediumImpact();
        }
      }
      await provider.recordAnswer(card.id, known);
      _answerHistory.add((card: card, known: known));
      _cardResetVersion.update(
        card.id,
        (version) => version + 1,
        ifAbsent: () => 1,
      );
      if (!known) _missedCards.add(card);
      if (mounted) {
        setState(() {
          _isCardFlipped = false;
        });
      }
      return true;
    } catch (error) {
      _showMessage('Cevap kaydedilemedi: $error');
      return false;
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _onSwipePointerDown(PointerDownEvent event) {
    if (_isCardFlipped || _isBusy) return;
    _swipePointer = event.pointer;
    _swipeStartPosition = event.position;
  }

  void _onSwipePointerMove(PointerMoveEvent event) {
    if (event.pointer != _swipePointer) return;
    final start = _swipeStartPosition;
    if (start == null) return;
    final delta = event.position - start;
    if (delta.dx.abs() <= 12 || delta.dx.abs() <= delta.dy.abs()) return;

    _swipePointer = null;
    _swipeStartPosition = null;
    _showMessage('Önce kartı çevir', duration: const Duration(seconds: 2));
  }

  void _onSwipePointerFinished(PointerEvent event) {
    if (event.pointer != _swipePointer) return;
    _swipePointer = null;
    _swipeStartPosition = null;
  }

  Future<void> _undoLast() async {
    final answer = _answerHistory.last;
    setState(() => _isBusy = true);
    try {
      await context.read<GameProvider>().undoAnswer(
        answer.card.id,
        answer.known,
      );
      _swiperController.undo();
      _answerHistory.removeLast();
      _missedCards.removeWhere((card) => card.id == answer.card.id);
      _cardResetVersion.update(
        answer.card.id,
        (version) => version + 1,
        ifAbsent: () => 1,
      );
      if (mounted) {
        setState(() {
          _isCardFlipped = false;
        });
      }
    } catch (error) {
      _showMessage('Geri alma başarısız: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _showRoundSummary() async {
    if (!mounted) return;
    final missed = List<Flashcard>.of(_missedCards);
    final known = _answerHistory.where((answer) => answer.known).length;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.emoji_events_outlined, size: 34),
        title: const Text('Tur tamamlandı'),
        content: Text(
          '$known kartı bildin, ${missed.length} kartı tekrar çalışabilirsin.',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              setState(() => _isGameMode = false);
            },
            child: const Text('Listeye dön'),
          ),
          if (missed.isNotEmpty)
            FilledButton(
              onPressed: () {
                Navigator.pop(dialogContext);
                setState(() {
                  _roundCards = List<Flashcard>.of(missed)
                    ..shuffle(math.Random.secure());
                  _missedCards.clear();
                  _answerHistory.clear();
                  _roundKey++;
                  _isCardFlipped = false;
                });
              },
              child: const Text('Bilemediklerimi tekrar et'),
            ),
        ],
      ),
    );
  }

  Future<void> _startGame(GameProvider provider, List<Flashcard> cards) async {
    await provider.resetGame();
    if (!mounted) return;
    setState(() {
      _roundCards = List<Flashcard>.of(cards)..shuffle(math.Random.secure());
      _answerHistory.clear();
      _missedCards.clear();
      _roundKey++;
      _isCardFlipped = false;
      _isGameMode = true;
    });
  }

  Future<void> _shuffleGame() async {
    final provider = context.read<GameProvider>();
    await provider.resetGame();
    if (!mounted) return;
    setState(() {
      _roundCards = List<Flashcard>.of(_roundCards)
        ..shuffle(math.Random.secure());
      _answerHistory.clear();
      _missedCards.clear();
      _roundKey++;
      _isCardFlipped = false;
    });
  }

  Future<void> _speak(String text, Language language) async {
    try {
      final speech = _speech ??= FlutterTts();
      await speech.setLanguage(
        language == Language.english ? 'en-US' : 'de-DE',
      );
      await speech.speak(text);
    } catch (error) {
      _showMessage('Telaffuz oynatılamadı: $error');
    }
  }

  Future<void> _chooseDateCutoff() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _dateCutoff ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: 'Bu tarih ve öncesindeki kartları göster',
    );
    if (selected != null) setState(() => _dateCutoff = selected);
  }

  void _toggleSelection(String id) {
    setState(() {
      if (!_selectedIds.add(id)) _selectedIds.remove(id);
    });
  }

  void _toggleSelectAll(List<Flashcard> cards) {
    setState(() {
      final ids = cards.map((card) => card.id).toSet();
      if (ids.isNotEmpty && ids.every(_selectedIds.contains)) {
        _selectedIds.removeAll(ids);
      } else {
        _selectedIds.addAll(ids);
      }
    });
  }

  Future<void> _toggleSelectedFavorites(
    GameProvider provider,
    List<Flashcard> cards,
  ) async {
    final selected = cards
        .where((card) => _selectedIds.contains(card.id))
        .toList();
    final makeFavorite = !selected.every((card) => card.isFavorite);
    await _runCardAction(
      () => provider.setFavorites(
        selected.map((card) => card.id).toList(),
        makeFavorite,
      ),
    );
  }

  Future<void> _deleteSelected(GameProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Seçilen kartlar silinsin mi?'),
        content: Text('${_selectedIds.length} kart silinecek.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sil'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      final deleted = await provider.deleteFlashcards(_selectedIds.toList());
      if (!mounted) return;
      setState(() => _selectedIds.clear());
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${deleted.length} kart silindi.'),
          action: SnackBarAction(
            label: 'Geri al',
            onPressed: () => _restoreDeleted(provider, deleted),
          ),
        ),
      );
    } catch (error) {
      _showMessage('Kartlar silinemedi: $error');
    }
  }

  Future<void> _restoreDeleted(
    GameProvider provider,
    List<Flashcard> cards,
  ) async {
    try {
      await provider.restoreFlashcards(cards);
    } catch (error) {
      _showMessage('Silme işlemi geri alınamadı: $error');
    }
  }

  Future<void> _addCard() async {
    final draft = await showDialog<_CardDraft>(
      context: context,
      builder: (_) => const _FlashcardFormDialog(),
    );
    if (draft == null || !mounted) return;
    try {
      final added = await context.read<GameProvider>().addCard(
        term: draft.term,
        definition: draft.definition,
        language: widget.language,
        category: widget.category,
      );
      if (!added) {
        _showMessage('Kelime boş veya bu destede zaten var.');
      }
    } catch (error) {
      _showMessage('Kart eklenemedi: $error');
    }
  }

  Future<void> _editCard(Flashcard card) async {
    final draft = await showDialog<_CardDraft>(
      context: context,
      builder: (_) => _FlashcardFormDialog(card: card),
    );
    if (draft == null || !mounted) return;
    await _runCardAction(
      () => context.read<GameProvider>().updateFlashcard(
        card.id,
        draft.term,
        draft.definition,
      ),
    );
  }

  Future<void> _importFile(GameProvider provider) async {
    setState(() => _isBusy = true);
    try {
      final preview = await provider.pickImportPreview(
        language: widget.language,
        category: widget.category,
      );
      if (!mounted || preview == null) return;
      final shouldImport = await _showImportPreview(preview);
      if (shouldImport != true || !mounted) return;
      final imported = await provider.importCards(preview.cards);
      _showMessage('$imported kart içe aktarıldı.');
    } catch (error) {
      _showMessage('Dosya incelenemedi: $error');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<bool?> _showImportPreview(ImportPreview preview) {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('İçe aktarma önizlemesi'),
        content: SizedBox(
          width: 480,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                preview.fileName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Text(
                '${preview.cards.length} yeni · '
                '${preview.duplicates.length} tekrar · '
                '${preview.issues.length} sorun',
              ),
              if (preview.issues.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Sorunlu satırlar içe aktarılmayacak. '
                    'PDF metni boşsa dosya taranmış olabilir.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              const SizedBox(height: 12),
              if (preview.cards.isNotEmpty)
                SizedBox(
                  height: 190,
                  child: ListView.builder(
                    itemCount: preview.cards.length,
                    itemBuilder: (context, index) {
                      final card = preview.cards[index];
                      return ListTile(
                        dense: true,
                        title: Text(card.term),
                        subtitle: Text(
                          card.definition,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      );
                    },
                  ),
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 24),
                  child: Text('İçe aktarılabilecek yeni kart bulunamadı.'),
                ),
              if (preview.issues.isNotEmpty)
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: Text('${preview.issues.length} satır uyarısı'),
                  children: preview.issues
                      .take(8)
                      .map(
                        (issue) => ListTile(
                          dense: true,
                          title: Text('Satır ${issue.lineNumber}'),
                          subtitle: Text(issue.message),
                        ),
                      )
                      .toList(),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: preview.cards.isEmpty
                ? null
                : () => Navigator.pop(context, true),
            child: Text('${preview.cards.length} kartı ekle'),
          ),
        ],
      ),
    );
  }

  Future<void> _exportSelected(GameProvider provider) async {
    await _export(provider, cardIds: _selectedIds.toList());
  }

  Future<void> _exportAll(GameProvider provider) => _export(provider);

  Future<void> _export(GameProvider provider, {List<String>? cardIds}) async {
    try {
      final path = await BackupService.saveBackup(provider, cardIds: cardIds);
      if (path != null && mounted) _showMessage('Yedek dosyası oluşturuldu.');
    } catch (error) {
      _showMessage('Dışa aktarma başarısız: $error');
    }
  }

  Future<void> _runCardAction(Future<void> Function() action) async {
    try {
      await action();
    } catch (error) {
      _showMessage('İşlem tamamlanamadı: $error');
    }
  }

  void _openSettings() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
  }

  Widget _emptyListState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _query.isNotEmpty || _favoritesOnly || _dateCutoff != null
                  ? Icons.search_off_rounded
                  : Icons.style_outlined,
              size: 56,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(height: 12),
            Text(
              _query.isNotEmpty || _favoritesOnly || _dateCutoff != null
                  ? 'Bu filtrelere uygun kart yok.'
                  : 'Bu destede henüz kart yok.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ],
        ),
      ),
    );
  }

  void _showMessage(
    String message, {
    Duration duration = const Duration(seconds: 4),
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: duration));
  }
}

class _SwipeButton extends StatelessWidget {
  const _SwipeButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton.filledTonal(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: Icon(icon, color: color),
      style: IconButton.styleFrom(minimumSize: const Size(64, 56)),
    );
  }
}

class _ArticleChip extends StatelessWidget {
  const _ArticleChip({required this.article, required this.color});

  final String article;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        article,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w800,
          fontSize: 11,
        ),
      ),
    );
  }
}

class _CardDraft {
  const _CardDraft(this.term, this.definition);

  final String term;
  final String definition;
}

class _FlashcardFormDialog extends StatefulWidget {
  const _FlashcardFormDialog({this.card});

  final Flashcard? card;

  @override
  State<_FlashcardFormDialog> createState() => _FlashcardFormDialogState();
}

class _FlashcardFormDialogState extends State<_FlashcardFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _termController;
  late final TextEditingController _definitionController;

  @override
  void initState() {
    super.initState();
    _termController = TextEditingController(text: widget.card?.term);
    _definitionController = TextEditingController(
      text: widget.card?.definition,
    );
  }

  @override
  void dispose() {
    _termController.dispose();
    _definitionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.card != null;
    return AlertDialog(
      title: Text(editing ? 'Kartı düzenle' : 'Yeni kart'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: _termController,
              autofocus: !editing,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Kelime'),
              validator: _validateField,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _definitionController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Anlamı'),
              validator: _validateField,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              _CardDraft(
                _termController.text.trim(),
                _definitionController.text.trim(),
              ),
            );
          },
          child: Text(editing ? 'Kaydet' : 'Ekle'),
        ),
      ],
    );
  }

  String? _validateField(String? value) {
    if (value == null || value.trim().isEmpty) {
      return 'Bu alan boş bırakılamaz.';
    }
    return null;
  }
}

String _formatDate(DateTime date) {
  final day = date.day.toString().padLeft(2, '0');
  final month = date.month.toString().padLeft(2, '0');
  final year = (date.year % 100).toString().padLeft(2, '0');
  return '$day.$month.$year';
}
