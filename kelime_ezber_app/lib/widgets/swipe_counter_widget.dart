import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/game_provider.dart';

class SwipeCounterWidget extends StatelessWidget {
  const SwipeCounterWidget({super.key});

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<GameProvider>();
    final incorrectCount = provider.totalSwiped - provider.correctCount;
    final accuracy = provider.totalSwiped == 0
        ? 0.0
        : provider.correctCount / provider.totalSwiped;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text('Toplam ${provider.totalSwiped}')),
              Expanded(
                child: Text(
                  'Doğru ${provider.correctCount}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Color(0xFF218765)),
                ),
              ),
              Expanded(
                child: Text(
                  'Yanlış $incorrectCount',
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: Color(0xFFD66A36)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${(accuracy * 100).round()}% bildim',
              style: theme.textTheme.labelSmall?.copyWith(
                color: const Color(0xFF218765),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(99),
            child: LinearProgressIndicator(
              value: accuracy,
              minHeight: 7,
              color: const Color(0xFF218765),
              backgroundColor: theme.colorScheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}
