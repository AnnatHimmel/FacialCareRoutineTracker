import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/scheduler.dart';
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
// Every data change that can alter the losses also refreshes the suggestions.
final _mergeLossesProvider = FutureProvider.autoDispose
    .family<ProductMergeLosses, ({String custom, String master})>((
      ref,
      ids,
    ) async {
      ref.watch(productMatchSuggestionsProvider);
      final masterFuture = ref.watch(masterContentProvider.future);
      final service = ref.watch(routineServiceProvider);
      return service.productMergeLosses(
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
  final ScaffoldMessengerState? messageHost;
  const ProductReplacementButton({
    super.key,
    required this.customProductId,
    this.closeDetailsSheet = false,
    this.messageHost,
  });

  @override
  Widget build(BuildContext context) => TextButton(
    style: _startActionStyle,
    onPressed: () {
      final detailsRoute = closeDetailsSheet ? ModalRoute.of(context) : null;
      showMasterProductChooser(
        context,
        messageHost: messageHost,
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
  bool navigateToResult = true,
  void Function(String, String, bool)? onAnswered,
  ValueChanged<bool>? onAnswerPending,
  VoidCallback? onUndo,
  ScaffoldMessengerState? messageHost,
}) async {
  final router = GoRouter.maybeOf(context);
  final origin = router?.routeInformationProvider.value.uri;
  messageHost ??= ScaffoldMessenger.of(context);
  ModalRoute<void>? sheetRoute;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (sheetContext) {
      sheetRoute = ModalRoute.of<void>(sheetContext);
      return _DismissOnNavigation(
        router: router,
        origin: origin,
        child: FractionallySizedBox(
          heightFactor: .9,
          child: ProductMergeSheet(
            messageHost: messageHost,
            customProductId: customProductId,
            masterProductId: masterProductId,
            onMerged: onMerged,
            navigateToResult: navigateToResult,
            onAnswered: onAnswered,
            onAnswerPending: onAnswerPending,
            onUndo: onUndo,
          ),
        ),
      );
    },
  );
  await sheetRoute?.completed;
}

class ProductMergeSheet extends ConsumerStatefulWidget {
  final ScaffoldMessengerState? messageHost;
  final String customProductId;
  final String masterProductId;
  final VoidCallback? onMerged;
  final bool navigateToResult;
  final void Function(String, String, bool)? onAnswered;
  final ValueChanged<bool>? onAnswerPending;
  final VoidCallback? onUndo;
  const ProductMergeSheet({
    super.key,
    required this.customProductId,
    required this.masterProductId,
    this.onMerged,
    this.navigateToResult = true,
    this.onAnswered,
    this.onAnswerPending,
    this.onUndo,
    this.messageHost,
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
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final l = AppLocalizations.of(context)!;
    final service = ref.read(routineServiceProvider);
    final customProductId = widget.customProductId;
    final masterProductId = widget.masterProductId;
    final onAnswered = widget.onAnswered;
    final onAnswerPending = widget.onAnswerPending;
    final onUndo = widget.onUndo;
    final navigateToResult = widget.navigateToResult;
    final messenger = widget.messageHost ?? ScaffoldMessenger.of(context);
    final resultMessenger = ScaffoldMessenger.of(context);
    final onMerged = widget.onMerged;
    final router = GoRouter.maybeOf(context);
    final route = ModalRoute.of(context);
    onAnswerPending?.call(true);
    ProductMatchAnswerUndo? receipt;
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
        receipt = await service.answerProductMatches(
          customProductId: customProductId,
          masterProductIds: [masterProductId],
        );
      }
      onAnswered?.call(customProductId, masterProductId, different == null);
      if (different == null && mounted) {
        ref.invalidate(_manualMergeProductsProvider(widget.customProductId));
      }
      if (mounted && route?.isCurrent == true) Navigator.of(context).pop();
      if (different == null) {
        onMerged?.call();
        final navigated = mounted && navigateToResult && router != null;
        if (navigated) {
          _openMergeResult(router, masterProductId);
          // The destination registers its Scaffold with the root messenger
          // on this frame; the origin's Shelf messenger stays underneath it.
          await WidgetsBinding.instance.endOfFrame;
        }
        final host = navigated ? resultMessenger : messenger;
        _showAnswerMessage(
          host,
          l,
          merged: true,
          undo: () async {
            await service.undoProductMerge(customProductId: customProductId);
            onUndo?.call();
            if (navigateToResult && host.mounted) {
              _openMergeResult(router, customProductId);
            }
          },
        );
      } else {
        final saved = receipt!;
        _showAnswerMessage(
          messenger,
          l,
          merged: false,
          undo: () async {
            await service.undoProductMatchAnswer(saved);
            onUndo?.call();
          },
        );
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      onAnswerPending?.call(false);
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
      return SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: _SheetHeader(title: l.uc24MatchTitle),
            ),
            const Expanded(child: Center(child: CircularProgressIndicator())),
          ],
        ),
      );
    }
    final custom = customAsync.valueOrNull;
    final preview = previewAsync.valueOrNull;
    final master = masterAsync.valueOrNull?.products
        .where((p) => p.id == widget.masterProductId)
        .firstOrNull;
    if (custom == null || master == null || preview == null) {
      return SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(20),
              child: _SheetHeader(title: l.uc24MatchTitle),
            ),
            Expanded(child: Center(child: Text(l.uc24OperationFailed))),
          ],
        ),
      );
    }
    final notes =
        custom.comment?.values
            .where((s) => s.isNotEmpty)
            .toSet()
            .join('\n\n') ??
        '';
    final slots = _slotNames(l, preview.removedSlots);
    final pair = [
      _ComparisonProduct(
        product: custom.toMasterProduct(),
        label: l.uc24YourProduct,
      ),
      _ComparisonProduct(product: master, label: l.uc24MasterProduct),
    ];
    return _PinnedSheet(
      title: l.uc24MatchTitle,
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
            _ScrollableSheetTitle(l.uc24MatchTitle),
            if (MediaQuery.textScalerOf(context).scale(16) > 25) ...[
              pair[0],
              const SizedBox(height: 16),
              pair[1],
            ] else
              _ComparisonPair(custom: custom.toMasterProduct(), master: master),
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
          ],
        ),
      ),
    );
  }
}

/// A tab change is an escape from this review, not an answer. Pageless modal
/// routes otherwise survive a GoRouter change on the same shell Navigator.
class _DismissOnNavigation extends StatefulWidget {
  const _DismissOnNavigation({
    required this.router,
    required this.origin,
    required this.child,
  });
  final GoRouter? router;
  final Uri? origin;
  final Widget child;
  @override
  State<_DismissOnNavigation> createState() => _DismissOnNavigationState();
}

class _DismissOnNavigationState extends State<_DismissOnNavigation> {
  ModalRoute<dynamic>? _route;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    widget.router?.routeInformationProvider.addListener(_navigationChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  void _navigationChanged() {
    if (_closing ||
        widget.router?.routeInformationProvider.value.uri == widget.origin) {
      return;
    }
    _closing = true;
    void close() {
      if (!mounted) return;
      final route = _route;
      if (route != null && route.isActive) route.navigator?.removeRoute(route);
    }

    // Navigation intent arrives before Router retires the old page. Remove
    // its pageless sheet now; waiting a frame can leave an inactive overlay.
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => close());
    } else {
      close();
    }
  }

  @override
  void dispose() {
    widget.router?.routeInformationProvider.removeListener(_navigationChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _PinnedSheet extends StatelessWidget {
  const _PinnedSheet({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: LayoutBuilder(
      builder: (context, constraints) {
        // Keyboard and landscape must leave room for actual content. The full
        // title scrolls in these layouts; the escape control is always fixed.
        final largeText = MediaQuery.textScalerOf(context).scale(16) > 21;
        final scrollTitle = constraints.maxHeight < (largeText ? 500 : 260);
        return _SheetTitlePlacement(
          scrollTitle: scrollTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: scrollTitle
                    ? Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: _SheetCloseButton(),
                      )
                    : _SheetHeader(title: title),
              ),
              Expanded(child: child),
            ],
          ),
        );
      },
    ),
  );
}

class _SheetTitlePlacement extends InheritedWidget {
  const _SheetTitlePlacement({required this.scrollTitle, required super.child});
  final bool scrollTitle;
  @override
  bool updateShouldNotify(_SheetTitlePlacement oldWidget) =>
      scrollTitle != oldWidget.scrollTitle;
}

class _ScrollableSheetTitle extends StatelessWidget {
  const _ScrollableSheetTitle(this.title);
  final String title;
  @override
  Widget build(BuildContext context) {
    if (!(context
            .dependOnInheritedWidgetOfExactType<_SheetTitlePlacement>()
            ?.scrollTitle ??
        false)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Semantics(
        header: true,
        child: Text(
          title,
          style: AppTypography.headlineMd.copyWith(color: AppColors.primary),
        ),
      ),
    );
  }
}

class _SheetCloseButton extends StatelessWidget {
  @override
  Widget build(BuildContext context) => IconButton(
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    tooltip: AppLocalizations.of(context)!.uc24Close,
    onPressed: () => Navigator.of(context).pop(),
    icon: const Icon(Icons.close),
  );
}

class _SheetHeader extends StatelessWidget {
  const _SheetHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: Text(
            title,
            style: AppTypography.headlineMd.copyWith(color: AppColors.primary),
          ),
        ),
      ),
      _SheetCloseButton(),
    ],
  );
}

/// Both columns share the image, label, name and brand rows. A wrapped label
/// can therefore never move just one product name down.
class _ComparisonPair extends StatelessWidget {
  const _ComparisonPair({required this.custom, required this.master});
  final MasterProduct custom;
  final MasterProduct master;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    Widget image(MasterProduct product) => Center(
      child: Container(
        key: const Key('comparison-image-ring'),
        foregroundDecoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.outlineVariant),
        ),
        child: ProductThumb(imageAsset: product.imageAsset, size: 64),
      ),
    );
    Widget cell(Widget child, {double top = 0, double bottom = 0}) => Padding(
      padding: EdgeInsets.fromLTRB(20, top, 20, bottom),
      child: child,
    );
    TableRow row(Widget own, Widget app) =>
        TableRow(children: [own, const SizedBox(width: 12), app]);
    Widget name(MasterProduct p) => _NameText(
      p.name,
      style: AppTypography.bodyMd,
      textAlign: TextAlign.center,
    );
    Widget brand(MasterProduct p) => p.brand?.isNotEmpty ?? false
        ? _NameText(
            p.brand!,
            style: AppTypography.labelSm,
            textAlign: TextAlign.center,
          )
        : const SizedBox.shrink();
    return Stack(
      children: [
        Positioned.fill(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < 2; i++) ...[
                if (i != 0) const SizedBox(width: 12),
                Expanded(
                  child: GlowCard(
                    key: Key(
                      i == 0
                          ? 'comparison-card-custom'
                          : 'comparison-card-master',
                    ),
                    color: AppColors.surfaceContainerLowest,
                    border: Border.all(color: AppColors.outlineVariant),
                    child: const SizedBox.shrink(),
                  ),
                ),
              ],
            ],
          ),
        ),
        Table(
          columnWidths: const {
            0: FlexColumnWidth(),
            1: FixedColumnWidth(12),
            2: FlexColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.top,
          children: [
            row(
              cell(image(custom), top: 20, bottom: 12),
              cell(image(master), top: 20, bottom: 12),
            ),
            row(
              cell(
                Text(
                  l.uc24YourProduct,
                  style: AppTypography.labelMd,
                  textAlign: TextAlign.center,
                ),
                bottom: 4,
              ),
              cell(
                Text(
                  l.uc24MasterProduct,
                  style: AppTypography.labelMd,
                  textAlign: TextAlign.center,
                ),
                bottom: 4,
              ),
            ),
            row(cell(name(custom)), cell(name(master))),
            row(
              cell(brand(custom), bottom: 20),
              cell(brand(master), bottom: 20),
            ),
          ],
        ),
      ],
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
        _NameText(
          product.name,
          style: AppTypography.bodyMd,
          textAlign: TextAlign.center,
        ),
        if (product.brand?.isNotEmpty ?? false)
          _NameText(
            product.brand!,
            style: AppTypography.labelSm,
            textAlign: TextAlign.center,
          ),
      ],
    ),
  );
}

class ProductMatchCards extends ConsumerStatefulWidget {
  const ProductMatchCards({super.key});
  @override
  ConsumerState<ProductMatchCards> createState() => _ProductMatchCardsState();
}

class _ProductMatchCardsState extends ConsumerState<ProductMatchCards>
    with SingleTickerProviderStateMixin {
  late final AnimationController _motion;

  @override
  void initState() {
    super.initState();
    _motion =
        AnimationController(
          vsync: this,
          duration: const Duration(milliseconds: 200),
        )..addStatusListener((status) {
          if (status == AnimationStatus.completed && mounted) {
            setState(() {
              _outgoing = null;
              _busy = false;
            });
            _advance();
          }
        });
  }

  List<ProductMatchSuggestion> _latest = [];
  List<ProductMatchSuggestion>? _current;
  List<ProductMatchSuggestion>? _outgoing;
  final Set<String> _answered = {};
  bool _busy = false;
  bool _sheetOpen = false;
  bool _pendingSave = false;
  bool _saved = false;
  bool _failed = false;
  bool _refreshFailed = false;
  int _count = 0;
  bool _readInitialValue = false;
  Object? _detailsGeometry;
  double _detailsHeight = 0;

  String _key(ProductMatchSuggestion p) =>
      '${p.customProductId}/${p.masterProductId}';
  @override
  void dispose() {
    _motion.dispose();
    super.dispose();
  }

  void _receive(AsyncValue<List<ProductMatchSuggestion>> value) {
    if (value.hasError) {
      _refreshFailed = true;
    } else if (value.hasValue) {
      _latest = value.requireValue;
      _refreshFailed = false;
    }
    _advance();
  }

  void _advance() {
    if (!mounted || _sheetOpen || _pendingSave || _motion.isAnimating) return;
    if (_busy && !_saved) return;
    if (_saved &&
        !_refreshFailed &&
        _latest.any((p) => _answered.contains(_key(p)))) {
      return;
    }
    final available = _latest
        .where((p) => !_answered.contains(_key(p)))
        .toList();
    final ids = available.map((p) => p.customProductId).toSet().toList()
      ..sort();
    final next = ids.isEmpty
        ? null
        : available.where((p) => p.customProductId == ids.first).toList();
    final changed =
        _current?.first.customProductId != next?.first.customProductId;
    final reduced = MediaQuery.disableAnimationsOf(context);
    setState(() {
      // The last card keeps its title while it closes.
      if (ids.isNotEmpty) _count = ids.length;
      _saved = false;
      if (changed && _current != null && !reduced) {
        _outgoing = _current;
      }
      _current = next;
      _busy = _outgoing != null;
    });
    if (_outgoing != null) _motion.forward(from: 0);
  }

  void _record(String custom, String master, bool merged) {
    if (!mounted) return;
    setState(() {
      _saved = true;
      _answered.add('$custom/$master');
      for (final p in [..._latest, ...?_current]) {
        if (p.customProductId == custom &&
            (merged || p.masterProductId == master)) {
          _answered.add(_key(p));
        }
      }
    });
  }

  void _undo(Set<String> keys) {
    if (!mounted) return;
    // The stream supplies the restored pairs; receipts are scoped by service.
    setState(() {
      _answered.removeAll(keys);
    });
    _advance();
  }

  void _answerPending(bool pending) {
    if (!mounted) return;
    setState(() {
      _pendingSave = pending;
      if (!pending && !_saved) {
        _failed = true;
        if (!_sheetOpen) _busy = false;
      }
    });
    if (!pending) _advance();
  }

  Future<void> _run(
    List<ProductMatchSuggestion> group, {
    bool different = false,
    bool compare = false,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    final service = ref.read(routineServiceProvider);
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final customId = group.first.customProductId;
    final ownedKeys = <String>{};
    void record(String custom, String master, bool merged) {
      final previous = Set<String>.of(_answered);
      _record(custom, master, merged);
      ownedKeys.addAll(_answered.difference(previous));
    }

    void undo() => _undo(ownedKeys);
    try {
      if (different) {
        final receipt = await service.answerProductMatches(
          customProductId: customId,
          masterProductIds: group.map((p) => p.masterProductId),
        );
        for (final p in group) {
          record(customId, p.masterProductId, false);
        }
        if (mounted) {
          _showAnswerMessage(
            messenger,
            l,
            merged: false,
            undo: () async {
              await service.undoProductMatchAnswer(receipt);
              undo();
            },
          );
        }
      } else if (group.length > 1) {
        _sheetOpen = true;
        await showMasterProductChooser(
          context,
          customProductId: customId,
          candidates: group.map((p) => p.masterProduct).toList(),
          navigateToResult: false,
          onAnswered: record,
          onUndo: undo,
          onAnswerPending: _answerPending,
          onSelected: (product) => _mergeOrCompare(
            group.firstWhere((p) => p.masterProductId == product.id),
            compare: false,
            record: record,
            undo: undo,
          ),
        );
      } else {
        await _mergeOrCompare(
          group.first,
          compare: compare,
          record: record,
          undo: undo,
        );
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _busy = false;
        });
      }
    } finally {
      _sheetOpen = false;
      if (mounted) {
        if (!_saved && !_pendingSave) setState(() => _busy = false);
        _advance();
      }
    }
  }

  Future<void> _mergeOrCompare(
    ProductMatchSuggestion pair, {
    required bool compare,
    required void Function(String, String, bool) record,
    required VoidCallback undo,
  }) async {
    final service = ref.read(routineServiceProvider);
    final master = await ref.read(masterContentProvider.future);
    // One tap is the whole answer: the card states any loss beforehand, the
    // message repeats it, and Undo restores it.
    final losses = compare
        ? null
        : await service.productMergeLosses(
            master: master,
            customProductId: pair.customProductId,
            masterProductId: pair.masterProductId,
          );
    if (!mounted) return;
    if (losses == null || !losses.canMerge) {
      _sheetOpen = true;
      await showProductMerge(
        context,
        customProductId: pair.customProductId,
        masterProductId: pair.masterProductId,
        navigateToResult: false,
        onAnswered: record,
        onUndo: undo,
        onAnswerPending: _answerPending,
      );
    } else {
      await service.mergeCustomProduct(
        master: master,
        customProductId: pair.customProductId,
        masterProductId: pair.masterProductId,
        confirmRemovedSlots: losses.removedSlots.isNotEmpty,
      );
      record(pair.customProductId, pair.masterProductId, true);
      if (!mounted) return;
      _showAnswerMessage(
        ScaffoldMessenger.of(context),
        AppLocalizations.of(context)!,
        merged: true,
        losses: losses,
        undo: () async {
          await service.undoProductMerge(customProductId: pair.customProductId);
          undo();
        },
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(productMatchSuggestionsProvider, (_, next) => _receive(next));
    ref.watch(productMatchSuggestionsProvider);
    if (!_readInitialValue) {
      _readInitialValue = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _receive(ref.read(productMatchSuggestionsProvider));
      });
    }
    final l = AppLocalizations.of(context)!;
    final group = _current ?? _outgoing;
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (group == null) return const SizedBox.shrink();
    final direction = Directionality.of(context) == TextDirection.rtl
        ? -1.0
        : 1.0;
    Widget identities(List<ProductMatchSuggestion> value) =>
        _CardIdentities(group: value);
    final movingDetails = AnimatedBuilder(
      animation: _motion,
      builder: (context, _) {
        return ClipRect(
          child: Stack(
            alignment: AlignmentDirectional.topStart,
            children: [
              if (_outgoing != null)
                ExcludeSemantics(
                  child: IgnorePointer(
                    child: FractionalTranslation(
                      translation: Offset(
                        -direction * Curves.easeInOut.transform(_motion.value),
                        0,
                      ),
                      child: identities(_outgoing!),
                    ),
                  ),
                ),
              if (_current != null)
                FractionalTranslation(
                  translation: Offset(
                    _outgoing == null
                        ? 0
                        : direction *
                              (1 - Curves.easeInOut.transform(_motion.value)),
                    0,
                  ),
                  child: identities(_current!),
                ),
            ],
          ),
        );
      },
    );
    final details = LayoutBuilder(
      builder: (context, constraints) {
        final geometry = (
          constraints.maxWidth,
          MediaQuery.textScalerOf(context),
          Localizations.localeOf(context),
        );
        if (_detailsGeometry != geometry) {
          _detailsGeometry = geometry;
          _detailsHeight = 0;
        }
        final groups = <String, List<ProductMatchSuggestion>>{};
        for (final item in [..._latest, ...?_current, ...?_outgoing]) {
          final items = groups.putIfAbsent(item.customProductId, () => []);
          if (!items.any((p) => p.masterProductId == item.masterProductId)) {
            items.add(item);
          }
        }
        for (final items in groups.values) {
          _detailsHeight = math.max(
            _detailsHeight,
            _CardIdentities.heightFor(context, constraints.maxWidth, items),
          );
        }
        return SizedBox(height: _detailsHeight, child: movingDetails);
      },
    );
    final buttons = _CardAnswerButtons(
      first: group.length == 1
          ? l.uc24SameProduct
          : l.uc24ChooseMatchingProduct,
      second: group.length == 1 ? l.uc24DifferentProduct : l.uc24NoneMatch,
      onFirst: _busy ? null : () => _run(group),
      onSecond: _busy ? null : () => _run(group, different: true),
    );
    final card = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlowCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: AppColors.surfaceContainerLowest,
        border: Border.all(color: AppColors.outlineVariant),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              container: true,
              header: true,
              liveRegion: true,
              child: Text(
                l.uc24MatchCount(_count),
                style: AppTypography.bodyLg.copyWith(color: AppColors.primary),
              ),
            ),
            const SizedBox(height: 8),
            Semantics(
              container: true,
              explicitChildNodes: true,
              button: true,
              label: l.uc24CompareDetails,
              enabled: !_busy,
              onTap: _busy ? null : () => _run(group, compare: true),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: _busy ? null : () => _run(group, compare: true),
                child: details,
              ),
            ),
            const SizedBox(height: 8),
            _CardDisclosure(pair: group.length == 1 ? group.first : null),
            if (_failed)
              Text(
                l.uc24OperationFailed,
                style: AppTypography.labelMd.copyWith(color: AppColors.error),
              ),
            const SizedBox(height: 8),
            buttons,
          ],
        ),
      ),
    );
    if (reduced) return card;
    return AnimatedBuilder(
      animation: _motion,
      child: card,
      builder: (context, child) => _current == null
          ? ClipRect(
              child: Align(heightFactor: 1 - _motion.value, child: child),
            )
          : child!,
    );
  }
}

String _slotNames(AppLocalizations l, Set<Slot> slots) => slots
    .map((s) => s == Slot.morning ? l.slotMorning : l.slotEvening)
    .join(', ');

String? _notCarriedOver(AppLocalizations l, ProductMergeLosses losses) {
  final items = [
    if (losses.notes) l.uc24LossNotes,
    if (losses.ownPhoto) l.uc24LossPhoto,
    if (losses.categoryCorrection) l.uc24LossCategory,
  ];
  return items.isEmpty ? null : l.uc24NotCarriedOver(items.join(', '));
}

String _mergedMessage(AppLocalizations l, ProductMergeLosses? losses) {
  if (losses == null || losses.isEmpty) return l.uc24MergeSuccess;
  return [
    losses.removedSlots.isEmpty
        ? l.uc24Merged
        : l.uc24MergedRemovedSlot(_slotNames(l, losses.removedSlots)),
    ?_notCarriedOver(l, losses),
  ].join(' ');
}

/// Says what Same will do before it is tapped, including anything it drops.
class _CardDisclosure extends ConsumerWidget {
  const _CardDisclosure({required this.pair});
  final ProductMatchSuggestion? pair;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final style = AppTypography.labelSm.copyWith(
      color: AppColors.onSurfaceVariant,
    );
    final pair = this.pair;
    final losses = pair == null
        ? null
        : ref
              .watch(
                _mergeLossesProvider((
                  custom: pair.customProductId,
                  master: pair.masterProductId,
                )),
              )
              .valueOrNull;
    if (losses == null || losses.isEmpty) {
      return Text(l.uc24CardDisclosure, style: style);
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.warning_amber_rounded,
          size: 16,
          color: AppColors.tertiary,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            [
              if (losses.removedSlots.isNotEmpty)
                l.uc24CardRemovedSlot(_slotNames(l, losses.removedSlots)),
              ?_notCarriedOver(l, losses),
              l.uc24UndoWindow,
            ].join(' '),
            style: style,
          ),
        ),
      ],
    );
  }
}

void _showAnswerMessage(
  ScaffoldMessengerState messenger,
  AppLocalizations l, {
  required bool merged,
  ProductMergeLosses? losses,
  required Future<void> Function() undo,
}) {
  if (!messenger.mounted) return;
  messenger.removeCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(merged ? _mergedMessage(l, losses) : l.uc24DifferentSaved),
      persist: false,
      duration: const Duration(seconds: 8),
      action: SnackBarAction(
        label: merged ? l.uc24UndoMerge : l.uc24UndoAnswer,
        onPressed: () async {
          try {
            await undo();
          } catch (_) {
            if (messenger.mounted) {
              messenger.showSnackBar(
                SnackBar(content: Text(l.uc24OperationFailed)),
              );
            }
          }
        },
      ),
    ),
  );
}

class _CardAnswerButtons extends StatelessWidget {
  const _CardAnswerButtons({
    required this.first,
    required this.second,
    this.onFirst,
    this.onSecond,
  });
  final String first, second;
  final VoidCallback? onFirst, onSecond;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      double width(String value) {
        final painter = TextPainter(
          text: TextSpan(text: value, style: AppTypography.labelMd),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
        )..layout();
        return painter.width + 16;
      }

      final style = _actionStyle.copyWith(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 8, vertical: 12),
        ),
        textStyle: WidgetStatePropertyAll(AppTypography.labelMd),
      );
      final firstButton = FilledButton(
        style: style,
        onPressed: onFirst,
        child: Text(first),
      );
      final secondButton = OutlinedButton(
        style: style,
        onPressed: onSecond,
        child: Text(second),
      );
      final firstWidth = math.max(48, width(first)).ceil();
      final secondWidth = math.max(48, width(second)).ceil();
      if (firstWidth + secondWidth + 8 <= constraints.maxWidth) {
        return Row(
          children: [
            Expanded(flex: firstWidth, child: firstButton),
            const SizedBox(width: 8),
            Expanded(flex: secondWidth, child: secondButton),
          ],
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [firstButton, const SizedBox(height: 8), secondButton],
      );
    },
  );
}

class _CardIdentities extends StatelessWidget {
  const _CardIdentities({required this.group});
  final List<ProductMatchSuggestion> group;
  // Measure the same shared rows used below, without creating hidden products
  // in the widget or accessibility trees. Reserve the queue's largest identity.
  static double heightFor(
    BuildContext context,
    double width,
    List<ProductMatchSuggestion> group,
  ) {
    final l = AppLocalizations.of(context)!;
    final products = [
      group.first.customProduct.toMasterProduct(),
      if (group.length == 1) group.first.masterProduct,
    ];
    final labels = [l.uc24YourProduct, l.uc24MasterProduct];
    double textHeight(
      String text,
      TextStyle style,
      double available, {
      bool name = false,
    }) {
      if (text.isEmpty) return 0;
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: name ? nameDirection(text) : Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: available);
      return painter.height;
    }

    if (MediaQuery.textScalerOf(context).scale(16) > 25 ||
        products.length == 1) {
      var height = 0.0;
      for (var i = 0; i < products.length; i++) {
        final p = products[i];
        height +=
            8 +
            math.max(
              48,
              textHeight(labels[i], AppTypography.labelSm, width - 56) +
                  textHeight(
                    p.name,
                    AppTypography.bodyMd,
                    width - 56,
                    name: true,
                  ) +
                  textHeight(
                    p.brand ?? '',
                    AppTypography.labelSm,
                    width - 56,
                    name: true,
                  ),
            );
      }
      if (products.length == 1) {
        height += textHeight(
          l.uc24ChooseMatch(group.length),
          AppTypography.labelMd,
          width,
        );
      }
      return height;
    }
    final column = (width - 8) / 2;
    return 48 +
        math.max(
          textHeight(labels[0], AppTypography.labelSm, column),
          textHeight(labels[1], AppTypography.labelSm, column),
        ) +
        products
            .map(
              (p) =>
                  textHeight(p.name, AppTypography.bodyMd, column, name: true),
            )
            .reduce(math.max) +
        products
            .map(
              (p) => textHeight(
                p.brand ?? '',
                AppTypography.labelSm,
                column,
                name: true,
              ),
            )
            .reduce(math.max);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final products = [
      group.first.customProduct.toMasterProduct(),
      if (group.length == 1) group.first.masterProduct,
    ];
    final labels = [l.uc24YourProduct, l.uc24MasterProduct];
    Widget name(MasterProduct p) => _NameText(
      p.name,
      style: AppTypography.bodyMd,
      textAlign: TextAlign.center,
    );
    Widget brand(MasterProduct p) => p.brand?.isNotEmpty == true
        ? _NameText(
            p.brand!,
            style: AppTypography.labelSm,
            textAlign: TextAlign.center,
          )
        : const SizedBox.shrink();
    if (MediaQuery.textScalerOf(context).scale(16) > 25 ||
        products.length == 1) {
      return Column(
        children: [
          for (var i = 0; i < products.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  ProductThumb(imageAsset: products[i].imageAsset, size: 48),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      children: [
                        Text(labels[i], style: AppTypography.labelSm),
                        name(products[i]),
                        brand(products[i]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          if (products.length == 1)
            Text(l.uc24ChooseMatch(group.length), style: AppTypography.labelMd),
        ],
      );
    }
    TableRow row(Widget a, Widget b) =>
        TableRow(children: [a, const SizedBox(width: 8), b]);
    return Table(
      columnWidths: const {
        0: FlexColumnWidth(),
        1: FixedColumnWidth(8),
        2: FlexColumnWidth(),
      },
      children: [
        row(
          Center(
            child: ProductThumb(imageAsset: products[0].imageAsset, size: 48),
          ),
          Center(
            child: ProductThumb(imageAsset: products[1].imageAsset, size: 48),
          ),
        ),
        row(
          Text(
            labels[0],
            style: AppTypography.labelSm,
            textAlign: TextAlign.center,
          ),
          Text(
            labels[1],
            style: AppTypography.labelSm,
            textAlign: TextAlign.center,
          ),
        ),
        row(name(products[0]), name(products[1])),
        row(brand(products[0]), brand(products[1])),
      ],
    );
  }
}

final _manualMergeProductsProvider = FutureProvider.autoDispose
    .family<List<ManualMergeProduct>, String>((ref, customId) async {
      final masterFuture = ref.watch(masterContentProvider.future);
      final service = ref.watch(routineServiceProvider);
      final master = await masterFuture;
      return service.manualMergeProducts(
        master: master,
        customProductId: customId,
      );
    });

Future<void> showMasterProductChooser(
  BuildContext context, {
  required String customProductId,
  List<MasterProduct>? candidates,
  VoidCallback? onMerged,
  bool navigateToResult = true,
  void Function(String, String, bool)? onAnswered,
  ValueChanged<bool>? onAnswerPending,
  VoidCallback? onUndo,
  Future<void> Function(MasterProduct)? onSelected,
  ScaffoldMessengerState? messageHost,
}) async {
  final router = GoRouter.maybeOf(context);
  final origin = router?.routeInformationProvider.value.uri;
  final host = messageHost ?? ScaffoldMessenger.of(context);
  ModalRoute<MasterProduct>? sheetRoute;
  final selected = await showModalBottomSheet<MasterProduct>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
    builder: (sheetContext) {
      sheetRoute = ModalRoute.of<MasterProduct>(sheetContext);
      return _DismissOnNavigation(
        router: router,
        origin: origin,
        child: FractionallySizedBox(
          heightFactor: .9,
          child: _MasterChooser(
            messageHost: host,
            customProductId: customProductId,
            candidates: candidates,
            onAnswered: onAnswered,
            onAnswerPending: onAnswerPending,
            onUndo: onUndo,
          ),
        ),
      );
    },
  );
  await sheetRoute?.completed;
  if (selected != null && context.mounted) {
    if (onSelected != null) {
      await onSelected(selected);
      return;
    }
    await showProductMerge(
      context,
      messageHost: host,
      customProductId: customProductId,
      masterProductId: selected.id,
      onMerged: onMerged,
      navigateToResult: navigateToResult,
      onAnswered: onAnswered,
      onAnswerPending: onAnswerPending,
      onUndo: onUndo,
    );
  }
}

class _MasterChooser extends ConsumerStatefulWidget {
  final ScaffoldMessengerState messageHost;
  final String customProductId;
  final List<MasterProduct>? candidates;
  final void Function(String, String, bool)? onAnswered;
  final ValueChanged<bool>? onAnswerPending;
  final VoidCallback? onUndo;
  const _MasterChooser({
    required this.messageHost,
    required this.customProductId,
    this.candidates,
    this.onAnswered,
    this.onAnswerPending,
    this.onUndo,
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

  Future<void> _dismiss() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
    });
    // This answer covers the choices the user saw. Completing it must not
    // depend on the sheet staying mounted while repository writes finish.
    final service = ref.read(routineServiceProvider);
    final customProductId = widget.customProductId;
    final onAnswered = widget.onAnswered;
    final onAnswerPending = widget.onAnswerPending;
    final candidateIds = List<String>.unmodifiable(
      (widget.candidates ?? <MasterProduct>[]).map((candidate) => candidate.id),
    );
    final messenger = widget.messageHost;
    final l = AppLocalizations.of(context)!;
    final onUndo = widget.onUndo;
    final route = ModalRoute.of(context);
    onAnswerPending?.call(true);
    try {
      final receipt = await service.answerProductMatches(
        customProductId: customProductId,
        masterProductIds: candidateIds,
      );
      for (final candidateId in candidateIds) {
        onAnswered?.call(customProductId, candidateId, false);
      }
      if (mounted && route?.isCurrent == true) Navigator.pop(context);
      _showAnswerMessage(
        messenger,
        l,
        merged: false,
        undo: () async {
          await service.undoProductMatchAnswer(receipt);
          onUndo?.call();
        },
      );
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      onAnswerPending?.call(false);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final eligible = widget.candidates == null
        ? ref.watch(_manualMergeProductsProvider(widget.customProductId))
        : AsyncData(
            widget.candidates!
                .map(
                  (product) => ManualMergeProduct(
                    product: product,
                    isBestMatch: false,
                    canMerge: true,
                  ),
                )
                .toList(),
          );
    final candidateIds = widget.candidates?.map((p) => p.id).toSet();
    final products = (eligible.valueOrNull ?? <ManualMergeProduct>[])
        .where(
          (entry) =>
              candidateIds == null ||
              (candidateIds.contains(entry.product.id) && entry.canMerge),
        )
        .where(
          (entry) => '${entry.product.name} ${entry.product.brand ?? ''}'
              .toLowerCase()
              .contains(_query.toLowerCase()),
        )
        .toList();
    // Candidate explanations grow with text scaling, so keep them in the
    // same scrollable as the choices. The header provides the escape route.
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
                onPressed: _busy ? null : _dismiss,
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
          ],
        ),
      ),
    );
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: _PinnedSheet(
        title: widget.candidates == null
            ? l.uc24ReplaceProduct
            : l.uc24ChooseCandidateTitle,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            _ScrollableSheetTitle(
              widget.candidates == null
                  ? l.uc24ReplaceProduct
                  : l.uc24ChooseCandidateTitle,
            ),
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
                child: Text(l.uc24OperationFailed, style: AppTypography.bodyMd),
              ),
            if (!eligible.isLoading && !eligible.hasError && products.isEmpty)
              Semantics(
                liveRegion: true,
                child: Text(
                  _query.isEmpty
                      ? l.uc24NoEligibleProducts
                      : l.uc24NoSearchResults,
                  style: AppTypography.bodyMd,
                ),
              ),
            for (var index = 0; index < products.length; index++) ...[
              if (widget.candidates == null &&
                  (index == 0 ||
                      products[index - 1].isBestMatch !=
                          products[index].isBestMatch))
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Semantics(
                    header: true,
                    child: Text(
                      products[index].isBestMatch
                          ? l.uc24BestMatches
                          : l.uc24AllAppProducts,
                      style: AppTypography.labelMd,
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Semantics(
                  button: true,
                  enabled: !_busy && products[index].canMerge,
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
                        onTap: _busy || !products[index].canMerge
                            ? null
                            : () => Navigator.of(
                                context,
                              ).pop(products[index].product),
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              ProductThumb(
                                imageAsset: products[index].product.imageAsset,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _NameText(
                                      products[index].product.name,
                                      style: AppTypography.bodyMd,
                                    ),
                                    if (products[index].product.brand != null)
                                      _NameText(
                                        products[index].product.brand!,
                                        style: AppTypography.labelSm,
                                      ),
                                    if (!products[index].canMerge) ...[
                                      const SizedBox(height: 4),
                                      Text(
                                        l.uc24UnavailableSlots,
                                        style: AppTypography.labelMd.copyWith(
                                          color: AppColors.onSurfaceVariant,
                                        ),
                                      ),
                                    ],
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
            ],
            if (widget.candidates != null) actions,
          ],
        ),
      ),
    );
  }
}

class ProductMergeUndoCards extends ConsumerStatefulWidget {
  final String masterProductId;
  final bool closeDetailsSheet;
  final ScaffoldMessengerState? messageHost;
  const ProductMergeUndoCards({
    super.key,
    required this.masterProductId,
    this.closeDetailsSheet = false,
    this.messageHost,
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
                            final resultMessenger = ScaffoldMessenger.of(
                              context,
                            );
                            final originMessenger =
                                widget.messageHost ?? resultMessenger;
                            final router = GoRouter.maybeOf(context);
                            final navigator = Navigator.of(context);
                            final route = ModalRoute.of(context);
                            final closeDetails = widget.closeDetailsSheet;
                            try {
                              await ref
                                  .read(routineServiceProvider)
                                  .undoProductMerge(
                                    customProductId: merge.customProductId,
                                  );
                              if (!context.mounted) return;
                              if (closeDetails && route?.isCurrent == true) {
                                navigator.pop();
                              }
                              final navigated = router != null;
                              if (navigated) {
                                _openMergeResult(router, merge.customProductId);
                                await WidgetsBinding.instance.endOfFrame;
                              }
                              final host = navigated
                                  ? resultMessenger
                                  : originMessenger;
                              if (!host.mounted) return;
                              host
                                ..clearSnackBars()
                                ..showSnackBar(
                                  SnackBar(content: Text(l.uc24UndoSuccess)),
                                );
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
