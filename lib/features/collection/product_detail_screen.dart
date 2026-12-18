import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/l10n/generated/app_localizations.dart';
import '../../core/theme/app_colors.dart';
import '../../domain/entities/category.dart';
import '../../domain/entities/master_product.dart';
import '../../shared/providers/root_providers.dart';
import '../../shared/widgets/glow_app_bar.dart';
import '../../shared/widgets/product_thumb.dart' show userPhotoProvider;
import '../setup/add_custom_product_sheet.dart';
import 'product_merge_sheet.dart';

// Read-only product detail view. The former draft/save machinery (opened
// date, PAO, status editing) was removed with the Pro tier; what remained
// here was unreachable dead code (nothing mutated the draft, so the Save
// action could never appear) — stripped in the 2026-07 audit.
class ProductDetailScreen extends ConsumerWidget {
  final String productId;
  const ProductDetailScreen({super.key, required this.productId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final masterAsync = ref.watch(masterContentProvider);
    final allProductsAsync = ref.watch(allProductsProvider);
    // Show loading until both master content and the merged product list are ready.
    if (masterAsync.isLoading || allProductsAsync.isLoading) {
      return const Scaffold(
        backgroundColor: AppColors.surface,
        appBar: GlowAppBar(showBack: true),
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (masterAsync.hasError) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: const GlowAppBar(showBack: true),
        body: Center(child: Text(masterAsync.error.toString())),
      );
    }
    if (allProductsAsync.hasError) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: const GlowAppBar(showBack: true),
        body: Center(child: Text(allProductsAsync.error.toString())),
      );
    }

    final master = masterAsync.value!;
    final allProducts = allProductsAsync.value!;

    // Look up product from the merged list (master + custom).
    final MasterProduct? product = allProducts
        .cast<MasterProduct?>()
        .firstWhere((p) => p?.id == productId, orElse: () => null);

    if (product == null) {
      return Scaffold(
        backgroundColor: AppColors.surface,
        appBar: const GlowAppBar(showBack: true),
        body: Center(child: Text(l.genericError('Product not found'))),
      );
    }

    // Resolve category name — requires master categories.
    Category? category;
    try {
      category = master.categories.firstWhere(
        (c) => c.id == product.categoryId,
      );
    } catch (_) {
      category = null;
    }
    final categoryName = category?.name ?? '';

    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: const GlowAppBar(showBack: true),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _DetailHero(product: product, categoryName: categoryName, ref: ref),

            Transform.translate(
              offset: const Offset(0, -8),
              child: Container(
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(44),
                    topRight: Radius.circular(44),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _HeaderBlock(
                      categoryName: categoryName,
                      productName: product.name,
                      brand: product.brand,
                    ),

                    // Product description / usage comment
                    if (product.localizedComment(l.localeName).isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Text(
                        product.localizedComment(l.localeName),
                        textAlign: TextAlign.center,
                        style: GoogleFonts.quicksand(
                          fontSize: 13.5,
                          color: AppColors.onSurfaceVariant,
                          height: 1.65,
                        ),
                      ),
                    ],

                    // Custom product edit shortcut
                    if (product.editable) ...[
                      const SizedBox(height: 12),
                      _EditCustomProductButton(productId: productId),
                      TextButton(
                        onPressed: () => showMasterProductChooser(
                          context,
                          customProductId: productId,
                        ),
                        child: Text(l.uc24ReplaceProduct),
                      ),
                    ],

                    if (!product.editable)
                      ProductMergeUndoCards(masterProductId: productId),
                    const SizedBox(height: 20),

                    _RoutineInfoGrid(product: product),

                    if (product.ingredients.isNotEmpty) ...[
                      const SizedBox(height: 20),
                      _IngredientsSection(ingredients: product.ingredients),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Edit custom product shortcut ───────────────────────────────────────────────

class _EditCustomProductButton extends ConsumerWidget {
  final String productId;
  const _EditCustomProductButton({required this.productId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    return Semantics(
      button: true,
      child: GestureDetector(
        onTap: () async {
          final customProduct = await ref
              .read(routineServiceProvider)
              .getCustomProduct(productId);
          if (customProduct == null) return;
          if (!context.mounted) return;
          showModalBottomSheet<void>(
            context: context,
            isScrollControlled: true,
            backgroundColor: Colors.transparent,
            builder: (_) =>
                AddCustomProductSheet(initialProduct: customProduct),
          );
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primaryFixed.withAlpha(102),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.edit_outlined,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Text(
                l.customProductEditButton,
                style: GoogleFonts.quicksand(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Detail hero ────────────────────────────────────────────────────────────────

class _DetailHero extends StatelessWidget {
  final MasterProduct product;
  final String categoryName;
  final WidgetRef ref;

  const _DetailHero({
    required this.product,
    required this.categoryName,
    required this.ref,
  });

  static const _heroFallback = Icon(
    Icons.spa_rounded,
    size: 80,
    color: AppColors.productFallbackIcon,
  );

  static const _heroGradient = BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [
        AppColors.productHeroGradientStart,
        AppColors.productHeroGradientEnd,
      ],
    ),
  );

  Widget _buildImage(String? imageAsset) {
    final asset = imageAsset;
    if (asset == null) {
      return const Center(child: _heroFallback);
    }

    if (asset.startsWith('user_photo:')) {
      final key = asset.substring('user_photo:'.length);
      final photoAsync = ref.watch(userPhotoProvider(key));
      return photoAsync.when(
        data: (bytes) => bytes != null
            ? Image.memory(
                bytes,
                width: double.infinity,
                height: 210,
                fit: BoxFit.contain,
              )
            : const Center(child: _heroFallback),
        loading: () => const Center(child: _heroFallback),
        error: (err, st) => const Center(child: _heroFallback),
      );
    }

    if (asset.startsWith('https://') || asset.startsWith('http://')) {
      final localFilename = asset.split('/').last;
      final localAsset = 'assets/images/products/$localFilename';
      return CachedNetworkImage(
        imageUrl: asset,
        width: double.infinity,
        height: 210,
        fit: BoxFit.contain,
        placeholder: (ctx, url) => Image.asset(
          localAsset,
          width: double.infinity,
          height: 210,
          fit: BoxFit.contain,
          errorBuilder: (ctx2, err, st) => const Center(child: _heroFallback),
        ),
        errorWidget: (ctx, url, err) => const Center(child: _heroFallback),
      );
    }

    return Image.asset(
      asset,
      width: double.infinity,
      height: 210,
      fit: BoxFit.contain,
      errorBuilder: (ctx, err, st) => const Center(child: _heroFallback),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 210,
      child: Stack(
        children: [
          Positioned.fill(child: Container(decoration: _heroGradient)),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: _buildImage(product.imageAsset),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Header block ───────────────────────────────────────────────────────────────

class _HeaderBlock extends StatelessWidget {
  final String categoryName;
  final String productName;
  final String? brand;

  const _HeaderBlock({
    required this.categoryName,
    required this.productName,
    this.brand,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (categoryName.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            height: 28,
            decoration: BoxDecoration(
              color: AppColors.secondaryFixed,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Center(
              child: Text(
                categoryName,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.onSecondaryContainer,
                ),
              ),
            ),
          ),

        const SizedBox(height: 8),

        Directionality(
          textDirection: TextDirection.ltr,
          child: Text(
            productName,
            textAlign: TextAlign.center,
            style: GoogleFonts.quicksand(
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppColors.onSurface,
            ),
          ),
        ),

        if (brand != null && brand!.isNotEmpty) ...[
          const SizedBox(height: 4),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              brand!,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: AppColors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

// ── Ingredients section ────────────────────────────────────────────────────────

class _IngredientsSection extends StatelessWidget {
  final List<String> ingredients;
  const _IngredientsSection({required this.ingredients});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l.detailIngredients,
          style: GoogleFonts.quicksand(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: AppColors.onSurface,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: ingredients
              .map(
                (ingredient) => Directionality(
                  textDirection: TextDirection.ltr,
                  child: Container(
                    height: 32,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.outlineVariant,
                        width: 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      ingredient,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: AppColors.onSurface,
                      ),
                    ),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

// ── Routine info grid ──────────────────────────────────────────────────────────

class _RoutineInfoGrid extends StatelessWidget {
  final MasterProduct product;
  const _RoutineInfoGrid({required this.product});

  bool get _hasMorning => product.morningConfig != null;
  bool get _hasEvening => product.eveningConfig != null;

  String _slotName(AppLocalizations l) {
    if (_hasMorning && _hasEvening) {
      return '${l.slotMorning} + ${l.slotEvening}';
    }
    if (_hasMorning) return l.slotMorning;
    if (_hasEvening) return l.slotEvening;
    return '';
  }

  IconData get _slotIcon {
    if (_hasMorning && _hasEvening) return Icons.wb_sunny;
    if (_hasMorning) return Icons.wb_sunny;
    return Icons.dark_mode;
  }

  String _freqValue(AppLocalizations l) {
    final config = product.morningConfig ?? product.eveningConfig;
    if (config == null) return '';
    final rule = config.frequencyRule;
    if (rule is DailyRule) return l.onboardingFrequencyDaily;
    if (rule is WeeklyMaxRule) {
      return l.onboardingFrequencyWeekly(rule.maxPerWeek);
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Row(
      children: [
        Expanded(
          child: _InfoCard(
            icon: _slotIcon,
            label: l.detailRoutineLabel,
            value: _slotName(l),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _InfoCard(
            icon: Icons.event,
            label: l.detailFrequencyLabel,
            value: _freqValue(l),
          ),
        ),
      ],
    );
  }
}

class _InfoCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoCard({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primaryFixed.withAlpha(102),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(height: 4),
          Text(
            label,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: AppColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            textAlign: TextAlign.center,
            style: GoogleFonts.quicksand(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: AppColors.primary,
            ),
          ),
        ],
      ),
    );
  }
}
