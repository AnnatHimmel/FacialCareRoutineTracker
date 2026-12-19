import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/l10n/generated/app_localizations.dart';
import 'core/routing/app_router.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_layout.dart';
import 'core/theme/radiant_dew_theme.dart';
import 'shared/providers/root_providers.dart';

class SkincareApp extends ConsumerWidget {
  const SkincareApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Sync locale from saved gender on first build; ignored once resolved.
    ref.watch(localeSyncProvider);
    // Run one-time user-data migrations (fire-and-forget; non-blocking).
    ref.watch(startupMigrationProvider);
    ref.watch(mergedProductCleanupProvider);
    final locale = ref.watch(appLocaleProvider);

    final isRtl = locale.languageCode != 'en';

    return MaterialApp.router(
      routerConfig: appRouter,
      theme: RadiantDewTheme.light(),
      locale: locale,
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => buildAppViewport(
        context,
        Directionality(
          textDirection: isRtl ? TextDirection.rtl : TextDirection.ltr,
          child: child!,
        ),
      ),
    );
  }
}

Widget buildAppViewport(BuildContext context, Widget child) {
  final mq = MediaQuery.of(context);
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    child = ColoredBox(
      color: AppColors.surface,
      child: SafeArea(top: false, bottom: false, child: child),
    );
  }
  return MediaQuery(
    data: mq.copyWith(
      padding: mq.padding.copyWith(
        top: mq.padding.top < AppLayout.safeTop
            ? AppLayout.safeTop
            : mq.padding.top,
        bottom: mq.padding.bottom < AppLayout.safeBottom
            ? AppLayout.safeBottom
            : mq.padding.bottom,
      ),
    ),
    child: child,
  );
}
