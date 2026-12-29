import 'package:flutter/material.dart';

import '../models/flashcard_model.dart';
import '../utils/theme_helper.dart';

class FlashcardWidget extends StatefulWidget {
  const FlashcardWidget({
    super.key,
    required this.card,
    this.reverseSides = false,
    this.showArticle = true,
    this.showStats = true,
    this.textScale = 1,
    this.onFlipChanged,
    this.onSpeak,
  });

  final Flashcard card;
  final bool reverseSides;
  final bool showArticle;
  final bool showStats;
  final double textScale;
  final ValueChanged<bool>? onFlipChanged;
  final ValueChanged<String>? onSpeak;

  @override
  State<FlashcardWidget> createState() => _FlashcardWidgetState();
}

class _FlashcardWidgetState extends State<FlashcardWidget> {
  bool _showBack = false;

  @override
  void didUpdateWidget(covariant FlashcardWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.card.id != widget.card.id && _showBack) {
      _showBack = false;
      widget.onFlipChanged?.call(false);
    }
  }

  void _flip() {
    setState(() => _showBack = !_showBack);
    widget.onFlipChanged?.call(_showBack);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = widget.card.language == Language.german
        ? ThemeHelper.getArticleColor(widget.card.article)
        : const Color(0xFF5364D8);
    final front = widget.reverseSides
        ? widget.card.definition
        : widget.card.term;
    final back = widget.reverseSides
        ? widget.card.term
        : widget.card.definition;
    final showingTerm = _showBack == widget.reverseSides;

    return Semantics(
      button: true,
      label: _showBack
          ? 'Kartın arka yüzü. Dokununca ön yüze dön.'
          : 'Kartın ön yüzü. Cevabı görmek için dokun.',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _flip,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(color: accent.withValues(alpha: 0.35)),
            boxShadow: [
              BoxShadow(
                color: accent.withValues(alpha: 0.14),
                blurRadius: 28,
                offset: const Offset(0, 14),
              ),
            ],
          ),
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Row(
                children: [
                  if (widget.card.language == Language.german &&
                      widget.showArticle &&
                      widget.card.article != null)
                    _ArticleBadge(article: widget.card.article!, color: accent),
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: 'Kelimeyi seslendir',
                    onPressed: widget.onSpeak == null
                        ? null
                        : () => widget.onSpeak!(widget.card.term),
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                ],
              ),
              Expanded(
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 280),
                    switchInCurve: Curves.easeOutBack,
                    switchOutCurve: Curves.easeIn,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(scale: animation, child: child),
                    ),
                    child: Padding(
                      key: ValueKey(_showBack),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        _showBack ? back : front,
                        textAlign: TextAlign.center,
                        maxLines: 5,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontSize: 34 * widget.textScale,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                          color: showingTerm &&
                                  widget.card.language == Language.german &&
                                  widget.card.article != null
                              ? accent
                              : _showBack
                              ? theme.colorScheme.onSurfaceVariant
                              : theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  Icon(
                    _showBack
                        ? Icons.flip_to_front_rounded
                        : Icons.touch_app_rounded,
                    size: 17,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      _showBack ? 'Ön yüze dön' : 'Cevabı görmek için dokun',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  if (widget.showStats) ...[
                    _MiniStat(
                      icon: Icons.check_rounded,
                      count: widget.card.knownCount,
                      color: const Color(0xFF198754),
                    ),
                    const SizedBox(width: 10),
                    _MiniStat(
                      icon: Icons.refresh_rounded,
                      count: widget.card.unknownCount,
                      color: const Color(0xFFE58B24),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ArticleBadge extends StatelessWidget {
  const _ArticleBadge({required this.article, required this.color});

  final String article;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Text(
          article,
          style: TextStyle(color: color, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({
    required this.icon,
    required this.count,
    required this.color,
  });

  final IconData icon;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 3),
        Text(
          '$count',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: color,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
