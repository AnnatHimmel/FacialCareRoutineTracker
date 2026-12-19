import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/l10n/generated/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/radiant_dew_theme.dart';
import '../../core/utils/name_direction.dart';
import '../../domain/services/export_import_service.dart';
import '../../domain/entities/master_product.dart';
import '../../shared/providers/root_providers.dart';
import '../../shared/widgets/glow_app_bar.dart';
import '../../shared/widgets/glow_card.dart';

final pendingMergeSessionProvider = StateProvider<MergeSession?>((ref) => null);

class MergeConflictScreen extends ConsumerStatefulWidget {
  const MergeConflictScreen({super.key});

  @override
  ConsumerState<MergeConflictScreen> createState() =>
      _MergeConflictScreenState();
}

class _MergeConflictScreenState extends ConsumerState<MergeConflictScreen> {
  int _currentIndex = 0;
  bool _completing = false;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final session = ref.watch(pendingMergeSessionProvider);

    if (session == null) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: const GlowAppBar(showBack: true),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: GlowCard(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 48,
                    color: AppColors.onSurfaceVariant,
                  ),
                  const SizedBox(height: 16),
                  Text(l.mergeNoData, style: AppTypography.bodyMd),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => context.pop(),
                    child: Text(l.backAction),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final conflicts = session.conflicts;
    final isDone = _currentIndex >= conflicts.length;

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: GlowAppBar(
        showBack: true,
        action: isDone
            ? Padding(
                padding: const EdgeInsets.only(left: 8),
                child: FilledButton(
                  onPressed: _completing ? null : () => _complete(session, l),
                  child: Text(_completing ? l.mergeCompleting : l.mergeFinish),
                ),
              )
            : null,
      ),
      body: isDone
          ? _buildDoneState(l)
          : _buildConflictCard(conflicts[_currentIndex], session, l),
    );
  }

  String _recordDescription(
    MergeConflict conflict,
    MergeSession session,
    AppLocalizations l,
  ) {
    final label = switch (conflict.recordType) {
      'customProducts' => l.uc24BackupCustomProduct,
      'productMerges' => l.uc24BackupProductMerge,
      'productMatchDecisions' => l.uc24BackupMatchAnswer,
      _ => null,
    };
    if (label == null) {
      return l.mergeRecordInfo(conflict.recordType, conflict.recordId);
    }
    final records = [
      conflict.localRecord,
      conflict.archiveRecord,
    ].whereType<Map<String, dynamic>>();
    String? name;
    String? productId;
    for (final record in records) {
      name ??= record['name'] as String?;
      productId ??= (record['customProductId'] ?? record['id']) as String?;
    }
    for (final product in session.archiveData.customProducts) {
      if (product.id == productId) name ??= product.name;
    }
    if (name == null) {
      for (final product
          in ref.watch(allProductsProvider).valueOrNull ??
              const <MasterProduct>[]) {
        if (product.id == productId) name = product.name;
      }
    }
    return name == null ? label : l.mergeNamedRecordInfo(label, isolateName(name));
  }

  Widget _buildConflictCard(
    MergeConflict conflict,
    MergeSession session,
    AppLocalizations l,
  ) {
    final total = session.conflicts.length;
    final current = _currentIndex + 1;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      children: [
        GlowCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: current / total,
                  backgroundColor: AppColors.surfaceContainer,
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    AppColors.primary,
                  ),
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                l.mergeProgressCounter(current, total),
                style: AppTypography.labelMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                _recordDescription(conflict, session, l),
                style: AppTypography.labelSm.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
                textAlign: TextAlign.start,
              ),
            ],
          ),
        ),

        const SizedBox(height: 20),

        GlowCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l.mergeChooseVersion,
                style: AppTypography.headlineMd.copyWith(
                  color: AppColors.primary,
                ),
                textAlign: TextAlign.start,
              ),
              const SizedBox(height: 16),

              _ConflictOption(
                label: l.mergeKeepLocal,
                description: l.mergeKeepLocalDesc,
                icon: Icons.phone_android,
                color: AppColors.secondary,
                onTap: () {
                  session.resolveConflict(
                    index: _currentIndex,
                    useArchive: false,
                  );
                  setState(() => _currentIndex++);
                },
              ),
              const SizedBox(height: 12),

              _ConflictOption(
                label: l.mergeUseArchive,
                description: l.mergeUseArchiveDesc,
                icon: Icons.backup,
                color: AppColors.primary,
                onTap: () {
                  session.resolveConflict(
                    index: _currentIndex,
                    useArchive: true,
                  );
                  setState(() => _currentIndex++);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDoneState(AppLocalizations l) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: GlowCard(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.check_circle,
                size: 64,
                color: AppColors.primary,
              ),
              const SizedBox(height: 16),
              Text(
                l.mergeAllResolved,
                style: AppTypography.headlineMd,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                l.mergeClickFinish,
                style: AppTypography.bodyMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _complete(MergeSession session, AppLocalizations l) async {
    setState(() => _completing = true);
    try {
      await session.complete();
      ref.read(pendingMergeSessionProvider.notifier).state = null;
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l.mergeSuccess)));
      context.go('/settings');
    } finally {
      if (mounted) setState(() => _completing = false);
    }
  }
}

class _ConflictOption extends StatelessWidget {
  final String label;
  final String description;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _ConflictOption({
    required this.label,
    required this.description,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      child: GlowCard(
        padding: EdgeInsets.zero,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(RadiantDewTheme.cardRadius),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(icon, color: color, size: 28),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          textAlign: TextAlign.start,
                          style: AppTypography.bodyMd.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          description,
                          textAlign: TextAlign.start,
                          style: AppTypography.labelSm.copyWith(
                            color: AppColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Directionality.of(context) == TextDirection.rtl
                        ? Icons.chevron_left
                        : Icons.chevron_right,
                    textDirection: TextDirection.ltr,
                    color: color,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
