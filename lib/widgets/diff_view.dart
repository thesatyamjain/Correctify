import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

enum DiffType { same, added, removed }

class DiffSegment {
  final String text;
  final DiffType type;

  const DiffSegment(this.text, this.type);
}

class DiffView extends StatelessWidget {
  final String original;
  final String corrected;

  const DiffView({
    super.key,
    required this.original,
    required this.corrected,
  });

  List<DiffSegment> _computeDiff() {
    final origWords = original.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
    final corrWords = corrected.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

    final n = origWords.length;
    final m = corrWords.length;
    final dp = List.generate(n + 1, (_) => List.filled(m + 1, 0));

    for (var i = 1; i <= n; i++) {
      for (var j = 1; j <= m; j++) {
        if (origWords[i - 1].toLowerCase() == corrWords[j - 1].toLowerCase()) {
          dp[i][j] = dp[i - 1][j - 1] + 1;
        } else {
          dp[i][j] = dp[i - 1][j] > dp[i][j - 1] ? dp[i - 1][j] : dp[i][j - 1];
        }
      }
    }

    var i = n;
    var j = m;
    final segmentsReversed = <DiffSegment>[];

    while (i > 0 || j > 0) {
      if (i > 0 && j > 0 && origWords[i - 1].toLowerCase() == corrWords[j - 1].toLowerCase()) {
        segmentsReversed.add(DiffSegment(corrWords[j - 1], DiffType.same));
        i--;
        j--;
      } else if (j > 0 && (i == 0 || dp[i][j - 1] >= dp[i - 1][j])) {
        segmentsReversed.add(DiffSegment(corrWords[j - 1], DiffType.added));
        j--;
      } else if (i > 0 && (j == 0 || dp[i][j - 1] < dp[i - 1][j])) {
        segmentsReversed.add(DiffSegment(origWords[i - 1], DiffType.removed));
        i--;
      }
    }

    return segmentsReversed.reversed.toList();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.colorsOf(context);
    final diff = _computeDiff();
    final addedCount = diff.where((s) => s.type == DiffType.added).length;
    final removedCount = diff.where((s) => s.type == DiffType.removed).length;

    return Material(
      color: c.surface,
      shape: AppTheme.squircle(
        AppTheme.radiusCard,
        side: BorderSide(color: c.border, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: c.accent,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'CHANGES',
                      style: TextStyle(
                        color: c.textMuted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.1,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    if (removedCount > 0)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Text(
                          '-$removedCount',
                          style: AppTheme.tabular.copyWith(
                            color: c.diffRemovedText,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    if (addedCount > 0)
                      Text(
                        '+$addedCount',
                        style: AppTheme.tabular.copyWith(
                          color: c.diffAddedText,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 5,
              runSpacing: 6,
              children: diff.map((seg) {
                switch (seg.type) {
                  case DiffType.removed:
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: c.diffRemovedBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        seg.text,
                        style: TextStyle(
                          color: c.diffRemovedText,
                          fontSize: 14,
                          decoration: TextDecoration.lineThrough,
                          decorationColor: c.diffRemovedText,
                          height: 1.45,
                        ),
                      ),
                    );
                  case DiffType.added:
                    return Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: c.diffAddedBg,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        seg.text,
                        style: TextStyle(
                          color: c.diffAddedText,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          height: 1.45,
                        ),
                      ),
                    );
                  case DiffType.same:
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        seg.text,
                        style: TextStyle(
                          color: c.textSecondary,
                          fontSize: 14,
                          height: 1.45,
                        ),
                      ),
                    );
                }
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
