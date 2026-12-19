import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/l10n/generated/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_typography.dart';
import '../../core/theme/radiant_dew_theme.dart';
import '../../core/utils/name_direction.dart';
import '../../domain/entities/master_product.dart';
import '../../domain/entities/product_merge.dart';
import '../../domain/enums/slot.dart';
import '../../shared/providers/root_providers.dart';
import '../../shared/widgets/glow_card.dart';
import '../../shared/widgets/product_thumb.dart';

const _actionStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(48, 48)),
  padding: WidgetStatePropertyAll(
    EdgeInsets.symmetric(horizontal: 16, vertical: 12),
  ),
);
const _startActionStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(48, 48)),
  padding: WidgetStatePropertyAll(EdgeInsets.symmetric(vertical: 12)),
  alignment: AlignmentDirectional.centerStart,
);

final _mergePreviewProvider = FutureProvider.autoDispose
    .family<ProductMergePreview, ({String custom, String master})>((
      ref,
      ids,
    ) async {
      final masterFuture = ref.watch(masterContentProvider.future);
      final service = ref.watch(routineServiceProvider);
      return service.previewProductMerge(
        master: await masterFuture,
        customProductId: ids.custom,
        masterProductId: ids.master,
      );
    });
final _customForMergeProvider = FutureProvider.autoDispose.family(
  (ref, String id) => ref.watch(routineServiceProvider).getCustomProduct(id),
);

// Preserve the origin below a result detail, including Android Back.
void _openMergeResult(GoRouter? router, String productId) {
  if (router == null) return;
  final destination = '/collection/$productId';
  if (router.routerDelegate.currentConfiguration.last.matchedLocation
      .startsWith('/collection/')) {
    if (router.canPop()) {
      router.replace<void>(destination);
    } else {
      router.go('/collection');
      scheduleMicrotask(() => router.push<void>(destination));
    }
  } else {
    router.push<void>(destination);
  }
}

class ProductReplacementButton extends StatelessWidget {
  final String customProductId;
  final bool closeDetailsSheet;
  const ProductReplacementButton({
    super.key,
    required this.customProductId,
    this.closeDetailsSheet = false,
  });

  @override
  Widget build(BuildContext context) => TextButton(
    style: _startActionStyle,
    onPressed: () {
      final detailsRoute = closeDetailsSheet ? ModalRoute.of(context) : null;
      showMasterProductChooser(
        context,
        customProductId: customProductId,
        onMerged: detailsRoute == null
            ? null
            : () {
                if (detailsRoute.isActive) {
                  detailsRoute.navigator?.removeRoute(detailsRoute);
                }
              },
      );
    },
    child: Text(AppLocalizations.of(context)!.uc24ReplaceProduct),
  );
}

Future<void> showProductMerge(
  BuildContext context, {
  required String customProductId,
  required String masterProductId,
  VoidCallback? onMerged,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (_) => FractionallySizedBox(
      heightFactor: .9,
      child: ProductMergeSheet(
        customProductId: customProductId,
        masterProductId: masterProductId,
        onMerged: onMerged,
      ),
    ),
  );
}

class ProductMergeSheet extends ConsumerStatefulWidget {
  final String customProductId;
  final String masterProductId;
  final VoidCallback? onMerged;
  const ProductMergeSheet({
    super.key,
    required this.customProductId,
    required this.masterProductId,
    this.onMerged,
  });
  @override
  ConsumerState<ProductMergeSheet> createState() => _ProductMergeSheetState();
}

class _ProductMergeSheetState extends ConsumerState<ProductMergeSheet> {
  bool _notesCopied = false;
  Timer? _copyTimer;

  @override
  void dispose() {
    _copyTimer?.cancel();
    super.dispose();
  }

  bool _acknowledged = false;
  bool _busy = false;
  bool _failed = false;
  Future<void> _answer({bool? different}) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    final l = AppLocalizations.of(context)!;
    final service = ref.read(routineServiceProvider);
    final customProductId = widget.customProductId;
    try {
      final master = await ref.read(masterContentProvider.future);
      if (different == null) {
        await service.mergeCustomProduct(
          master: master,
          customProductId: widget.customProductId,
          masterProductId: widget.masterProductId,
          confirmRemovedSlots: _acknowledged,
        );
      } else {
        await service.answerProductMatch(
          master: master,
          customProductId: widget.customProductId,
          masterProductId: widget.masterProductId,
          differentProduct: different,
        );
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      final router = GoRouter.maybeOf(context);
      if (different == null) {
        ref.invalidate(_eligibleMasterProductsProvider(widget.customProductId));
      }
      Navigator.of(context).pop();
      if (different == null) {
        widget.onMerged?.call();
        _openMergeResult(router, widget.masterProductId);
        messenger.showSnackBar(
          SnackBar(
            content: Text(l.uc24MergeSuccess),
            // Messages with an action otherwise stay until dismissed and cover
            // the Shelf. The Undo card remains available.
            persist: false,
            duration: const Duration(seconds: 8),
            action: SnackBarAction(
              label: l.uc24UndoMerge,
              onPressed: () async {
                try {
                  await service.undoProductMerge(
                    customProductId: customProductId,
                  );
                  if (!messenger.mounted) return;
                  _openMergeResult(router, customProductId);
                } catch (_) {
                  if (!messenger.mounted) return;
                  messenger.showSnackBar(
                    SnackBar(content: Text(l.uc24OperationFailed)),
                  );
                }
              },
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final customAsync = ref.watch(
      _customForMergeProvider(widget.customProductId),
    );
    final masterAsync = ref.watch(masterContentProvider);
    final previewAsync = ref.watch(
      _mergePreviewProvider((
        custom: widget.customProductId,
        master: widget.masterProductId,
      )),
    );
    if (customAsync.isLoading ||
        masterAsync.isLoading ||
        previewAsync.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    final custom = customAsync.valueOrNull;
    final preview = previewAsync.valueOrNull;
    final master = masterAsync.valueOrNull?.products
        .where((p) => p.id == widget.masterProductId)
        .firstOrNull;
    if (custom == null || master == null || preview == null) {
      return Center(child: Text(l.uc24OperationFailed));
    }
    final notes =
        custom.comment?.values
            .where((s) => s.isNotEmpty)
            .toSet()
            .join('\n\n') ??
        '';
    final slots = preview.removedSlots
        .map((s) => s == Slot.morning ? l.slotMorning : l.slotEvening)
        .join(', ');
    final pair = [
      _ComparisonProduct(
        product: custom.toMasterProduct(),
        label: l.uc24YourProduct,
      ),
      _ComparisonProduct(product: master, label: l.uc24MasterProduct),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                l.uc24MatchTitle,
                style: AppTypography.headlineMd.copyWith(
                  color: AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (MediaQuery.textScalerOf(context).scale(16) > 25) ...[
              pair[0],
              const SizedBox(height: 16),
              pair[1],
            ] else
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: pair[0]),
                    const SizedBox(width: 12),
                    Expanded(child: pair[1]),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            _MergeDisclosure(
              title: l.uc24MasterDetailsTitle,
              body: l.uc24MasterDetailsBody,
            ),
            const SizedBox(height: 12),
            _MergeDisclosure(
              title: l.uc24PersonalDetailsTitle,
              body: l.uc24PersonalDetailsBody,
            ),
            const SizedBox(height: 12),
            _MergeDisclosure(
              title: l.uc24HistoryTitle,
              body: l.uc24HistoryBody,
            ),
            if (notes.isNotEmpty) ...[
              const SizedBox(height: 16),
              GlowCard(
                color: AppColors.surfaceContainerLowest,
                border: Border.all(color: AppColors.outlineVariant),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SelectableText(notes, style: AppTypography.bodyMd),
                    TextButton.icon(
                      style: _startActionStyle,
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: notes));
                        if (!mounted) return;
                        _copyTimer?.cancel();
                        setState(() => _notesCopied = true);
                        _copyTimer = Timer(const Duration(seconds: 2), () {
                          if (mounted) setState(() => _notesCopied = false);
                        });
                      },
                      icon: Icon(
                        _notesCopied ? Icons.check : Icons.copy_outlined,
                      ),
                      label: Semantics(
                        liveRegion: true,
                        child: Text(
                          _notesCopied ? l.uc24NotesCopied : l.uc24CopyNotes,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!preview.canMerge)
              Text(l.uc24NoEligibleProducts, style: AppTypography.bodyMd),
            if (preview.removedSlots.isNotEmpty) ...[
              const SizedBox(height: 16),
              GlowCard(
                color: AppColors.tertiaryFixed,
                border: Border.all(color: AppColors.outlineVariant),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.warning_amber_rounded,
                            color: AppColors.tertiary,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              l.uc24RoutineChange,
                              style: AppTypography.labelMd.copyWith(
                                color: AppColors.onTertiaryContainer,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Material(
                      type: MaterialType.transparency,
                      child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        // Leads the text: right in Hebrew, left in English.
                        controlAffinity: ListTileControlAffinity.leading,
                        value: _acknowledged,
                        onChanged: _busy
                            ? null
                            : (v) => setState(() => _acknowledged = v ?? false),
                        title: Text(
                          l.uc24SlotLossAcknowledge(slots),
                          style: AppTypography.bodyMd.copyWith(
                            color: AppColors.onTertiaryContainer,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_failed)
              Semantics(
                liveRegion: true,
                child: Text(
                  l.uc24OperationFailed,
                  style: AppTypography.bodyMd.copyWith(color: AppColors.error),
                ),
              ),
            const SizedBox(height: 16),
            FilledButton(
              style: _actionStyle,
              onPressed:
                  _busy ||
                      !preview.canMerge ||
                      (preview.removedSlots.isNotEmpty && !_acknowledged)
                  ? null
                  : () => _answer(),
              child: _busy
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(),
                    )
                  : Text(l.uc24SameProduct),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              style: _actionStyle,
              onPressed: _busy ? null : () => _answer(different: true),
              child: Text(l.uc24DifferentProduct),
            ),
            const SizedBox(height: 4),
            Text(
              l.uc24DifferentProductHint,
              textAlign: TextAlign.center,
              style: AppTypography.labelMd.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            TextButton(
              style: _actionStyle,
              onPressed: _busy ? null : () => _answer(different: false),
              child: Text(l.uc24NotNow),
            ),
            const SizedBox(height: 4),
            Text(
              l.uc24NotNowHint,
              textAlign: TextAlign.center,
              style: AppTypography.labelMd.copyWith(
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MergeDisclosure extends StatelessWidget {
  final String title;
  final String body;
  const _MergeDisclosure({required this.title, required this.body});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Semantics(header: true, child: Text(title, style: AppTypography.labelMd)),
      const SizedBox(height: 4),
      Text(body, style: AppTypography.bodyMd),
    ],
  );
}

/// A product or brand name in its own direction, aligned with the layout.
class _NameText extends StatelessWidget {
  final String name;
  final TextStyle style;
  final TextAlign? textAlign;
  const _NameText(this.name, {required this.style, this.textAlign});

  @override
  Widget build(BuildContext context) => Text(
    name,
    style: style,
    textDirection: nameDirection(name),
    textAlign:
        textAlign ??
        (Directionality.of(context) == TextDirection.rtl
            ? TextAlign.right
            : TextAlign.left),
  );
}

class _ComparisonProduct extends StatelessWidget {
  final MasterProduct product;
  final String label;
  const _ComparisonProduct({required this.product, required this.label});
  @override
  Widget build(BuildContext context) => GlowCard(
    color: AppColors.surfaceContainerLowest,
    border: Border.all(color: AppColors.outlineVariant),
    child: Column(
      children: [
        // Image first, so a label that wraps cannot push one image lower. The
        // outline keeps the placeholder visible as a full-size circle.
        Container(
          key: const Key('comparison-image-ring'),
          foregroundDecoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.outlineVariant),
          ),
          child: ProductThumb(imageAsset: product.imageAsset, size: 64),
        ),
        const SizedBox(height: 12),
        Text(label, style: AppTypography.labelMd, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        if (product.brand?.isNotEmpty ?? false)
          _NameText(
            product.brand!,
            style: AppTypography.labelSm,
            textAlign: TextAlign.center,
          ),
        _NameText(
          product.name,
          style: AppTypography.bodyMd,
          textAlign: TextAlign.center,
        ),
      ],
    ),
  );
}

class ProductMatchCards extends ConsumerWidget {
  const ProductMatchCards({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final matches =
        ref.watch(productMatchSuggestionsProvider).valueOrNull ??
        <ProductMatchSuggestion>[];
    final grouped = <String, List<ProductMatchSuggestion>>{};
    for (final match in matches) {
      (grouped[match.customProductId] ??= []).add(match);
    }
    return Column(
      children: [
        for (final group in grouped.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: GlowCard(
              color: AppColors.surfaceContainerLowest,
              border: Border.all(color: AppColors.outlineVariant),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.uc24PossibleMatch,
                    style: AppTypography.headlineMd.copyWith(
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (group.length == 1) ...[
                    _MatchIdentityRow(
                      product: group.first.customProduct.toMasterProduct(),
                      label: l.uc24YourProduct,
                    ),
                    const SizedBox(height: 16),
                    _MatchIdentityRow(
                      product: group.first.masterProduct,
                      label: l.uc24MasterProduct,
                    ),
                  ] else
                    Row(
                      children: [
                        ProductThumb(
                          imageAsset: group.first.customProduct
                              .toMasterProduct()
                              .imageAsset,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _NameText(
                            group.first.customProduct.name,
                            style: AppTypography.bodyMd,
                          ),
                        ),
                      ],
                    ),
                  TextButton(
                    style: _startActionStyle,
                    onPressed: () => group.length == 1
                        ? showProductMerge(
                            context,
                            customProductId: group.first.customProductId,
                            masterProductId: group.first.masterProductId,
                          )
                        : showMasterProductChooser(
                            context,
                            customProductId: group.first.customProductId,
                            candidates: group
                                .map((m) => m.masterProduct)
                                .toList(),
                          ),
                    child: Text(
                      group.length == 1
                          ? l.uc24ReviewMatch
                          : l.uc24ChooseMatch(group.length),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class _MatchIdentityRow extends StatelessWidget {
  const _MatchIdentityRow({required this.product, required this.label});

  final MasterProduct product;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      ProductThumb(imageAsset: product.imageAsset),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: AppTypography.labelMd),
            const SizedBox(height: 4),
            _NameText(product.name, style: AppTypography.bodyMd),
          ],
        ),
      ),
    ],
  );
}

final _eligibleMasterProductsProvider = FutureProvider.autoDispose
    .family<List<MasterProduct>, String>((ref, customId) async {
      final masterFuture = ref.watch(masterContentProvider.future);
      final service = ref.watch(routineServiceProvider);
      final master = await masterFuture;
      return service.eligibleMergeProducts(
        master: master,
        customProductId: customId,
      );
    });

Future<void> showMasterProductChooser(
  BuildContext context, {
  required String customProductId,
  List<MasterProduct>? candidates,
  VoidCallback? onMerged,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  backgroundColor: AppColors.surface,
  shape: const RoundedRectangleBorder(
    borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
  ),
  builder: (_) => FractionallySizedBox(
    heightFactor: .9,
    child: _MasterChooser(
      customProductId: customProductId,
      candidates: candidates,
      onMerged: onMerged,
    ),
  ),
);

class _MasterChooser extends ConsumerStatefulWidget {
  final String customProductId;
  final List<MasterProduct>? candidates;
  final VoidCallback? onMerged;
  const _MasterChooser({
    required this.customProductId,
    this.candidates,
    this.onMerged,
  });
  @override
  ConsumerState<_MasterChooser> createState() => _MasterChooserState();
}

class _MasterChooserState extends ConsumerState<_MasterChooser> {
  final _searchController = TextEditingController();
  String _query = '';
  bool _busy = false;
  bool _failed = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _dismiss(bool different) async {
    setState(() {
      _busy = true;
      _failed = false;
    });
    try {
      final master = await ref.read(masterContentProvider.future);
      for (final candidate in widget.candidates ?? <MasterProduct>[]) {
        await ref
            .read(routineServiceProvider)
            .answerProductMatch(
              master: master,
              customProductId: widget.customProductId,
              masterProductId: candidate.id,
              differentProduct: different,
            );
      }
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final eligible = ref.watch(
      _eligibleMasterProductsProvider(widget.customProductId),
    );
    final candidateIds = widget.candidates?.map((p) => p.id).toSet();
    final products = (eligible.valueOrNull ?? <MasterProduct>[])
        .where((p) => candidateIds == null || candidateIds.contains(p.id))
        .where(
          (p) =>
              !p.isDeprecated &&
              '${p.name} ${p.brand ?? ''}'.toLowerCase().contains(
                _query.toLowerCase(),
              ),
        )
        .toList();
    // Candidate explanations grow with text scaling, so keep them in the
    // same scrollable as the choices. Manual search retains a short footer.
    final actions = DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        border: Border(top: BorderSide(color: AppColors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_failed)
              Semantics(liveRegion: true, child: Text(l.uc24OperationFailed)),
            if (widget.candidates != null) ...[
              OutlinedButton(
                style: _actionStyle,
                onPressed: _busy ? null : () => _dismiss(true),
                child: Text(l.uc24NoneMatch),
              ),
              const SizedBox(height: 4),
              Text(
                l.uc24NoneMatchHint,
                textAlign: TextAlign.center,
                style: AppTypography.labelMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
            ],
            TextButton(
              style: _actionStyle,
              onPressed: _busy ? null : () => _dismiss(false),
              child: Text(
                widget.candidates == null ? l.uc24Close : l.uc24NotNow,
              ),
            ),
            if (widget.candidates != null) ...[
              const SizedBox(height: 4),
              Text(
                l.uc24NotNowHint,
                textAlign: TextAlign.center,
                style: AppTypography.labelMd.copyWith(
                  color: AppColors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      widget.candidates == null
                          ? l.uc24ReplaceProduct
                          : l.uc24ChooseCandidateTitle,
                      style: AppTypography.headlineMd.copyWith(
                        color: AppColors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _searchController,
                    decoration: InputDecoration(
                      labelText: l.uc24SearchMasterProducts,
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onChanged: (s) => setState(() => _query = s),
                  ),
                  if (_query.isNotEmpty)
                    TextButton.icon(
                      style: _startActionStyle,
                      onPressed: () => setState(() {
                        _searchController.clear();
                        _query = '';
                      }),
                      icon: const Icon(Icons.clear),
                      label: Text(l.uc24ClearSearch),
                    ),
                  const SizedBox(height: 16),
                  if (eligible.isLoading)
                    const Center(child: CircularProgressIndicator()),
                  if (eligible.hasError)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        l.uc24OperationFailed,
                        style: AppTypography.bodyMd,
                      ),
                    ),
                  if (!eligible.isLoading &&
                      !eligible.hasError &&
                      products.isEmpty)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _query.isEmpty
                            ? l.uc24NoEligibleProducts
                            : l.uc24NoSearchResults,
                        style: AppTypography.bodyMd,
                      ),
                    ),
                  for (final product in products)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Semantics(
                        button: true,
                        enabled: !_busy,
                        child: GlowCard(
                          color: AppColors.surfaceContainerLowest,
                          border: Border.all(color: AppColors.outlineVariant),
                          padding: EdgeInsets.zero,
                          child: Material(
                            type: MaterialType.transparency,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(
                                RadiantDewTheme.cardRadius,
                              ),
                              onTap: _busy
                                  ? null
                                  : () async {
                                      final parentContext = Navigator.of(
                                        context,
                                      ).context;
                                      Navigator.of(context).pop();
                                      await showProductMerge(
                                        parentContext,
                                        customProductId: widget.customProductId,
                                        masterProductId: product.id,
                                        onMerged: widget.onMerged,
                                      );
                                    },
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Row(
                                  children: [
                                    ProductThumb(
                                      imageAsset: product.imageAsset,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          _NameText(
                                            product.name,
                                            style: AppTypography.bodyMd,
                                          ),
                                          if (product.brand != null)
                                            _NameText(
                                              product.brand!,
                                              style: AppTypography.labelSm,
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  if (widget.candidates != null) actions,
                ],
              ),
            ),
            if (widget.candidates == null) actions,
          ],
        ),
      ),
    );
  }
}

class ProductMergeUndoCards extends ConsumerStatefulWidget {
  final String masterProductId;
  final bool closeDetailsSheet;
  const ProductMergeUndoCards({
    super.key,
    required this.masterProductId,
    this.closeDetailsSheet = false,
  });
  @override
  ConsumerState<ProductMergeUndoCards> createState() =>
      _ProductMergeUndoCardsState();
}

class _ProductMergeUndoCardsState extends ConsumerState<ProductMergeUndoCards> {
  bool _busy = false;
  bool _failed = false;
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final boundary = ref.watch(dayBoundaryServiceProvider);
    final today = boundary.todayEffectiveDate;
    DateTime lastUndoDate(ProductMerge merge) {
      final date = boundary.parseDate(merge.mergeEffectiveDate);
      return DateTime(date.year, date.month, date.day + 29);
    }

    final merges =
        (ref.watch(productMergesProvider).valueOrNull ?? <ProductMerge>[])
            .where(
              (m) =>
                  m.masterProductId == widget.masterProductId &&
                  !today.isAfter(lastUndoDate(m)),
            );
    return Column(
      children: [
        for (final merge in merges)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: GlowCard(
              color: AppColors.surfaceContainerLowest,
              border: Border.all(color: AppColors.outlineVariant),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l.uc24MergedFrom(
                      isolateName(
                        ref
                                .watch(
                                  _customForMergeProvider(
                                    merge.customProductId,
                                  ),
                                )
                                .valueOrNull
                                ?.name ??
                            '',
                      ),
                    ),
                    style: AppTypography.bodyMd,
                  ),
                  Text(
                    l.uc24UndoThrough(
                      MaterialLocalizations.of(
                        context,
                      ).formatMediumDate(lastUndoDate(merge)),
                    ),
                    style: AppTypography.labelMd,
                  ),
                  if (_failed)
                    Semantics(
                      liveRegion: true,
                      child: Text(l.uc24OperationFailed),
                    ),
                  TextButton(
                    style: _startActionStyle,
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() {
                              _busy = true;
                              _failed = false;
                            });
                            try {
                              await ref
                                  .read(routineServiceProvider)
                                  .undoProductMerge(
                                    customProductId: merge.customProductId,
                                  );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context)
                                ..clearSnackBars()
                                ..showSnackBar(
                                  SnackBar(content: Text(l.uc24UndoSuccess)),
                                );
                              final router = GoRouter.maybeOf(context);
                              if (widget.closeDetailsSheet) {
                                Navigator.of(context).pop();
                              }
                              _openMergeResult(router, merge.customProductId);
                            } catch (_) {
                              if (mounted) setState(() => _failed = true);
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    child: Text(l.uc24UndoMerge),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
