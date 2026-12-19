import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/core/l10n/generated/app_localizations.dart';
import 'package:skincare_tracker/domain/entities/user_custom_product.dart';
import 'package:skincare_tracker/domain/entities/user_data_export.dart';
import 'package:skincare_tracker/domain/repositories/user_data_repository.dart';
import 'package:skincare_tracker/domain/repositories/photo_repository.dart';
import 'package:skincare_tracker/domain/services/export_import_service.dart';
import 'package:skincare_tracker/features/settings/merge_conflict_screen.dart';

class _UnusedUserRepo implements UserDataRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedPhotoRepo implements PhotoRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  for (final locale in ['en', 'he']) {
    for (final type in [
      'customProducts',
      'productMerges',
      'productMatchDecisions',
    ]) {
      testWidgets('$locale $type conflict uses name and translated label', (
        tester,
      ) async {
        final product = UserCustomProduct(
          id: 'custom-secret-id',
          name: 'My named serum',
          categoryId: 'serum',
          inMorning: true,
          inEvening: true,
          isDaily: true,
          lastModified: DateTime(2026),
        );
        final record = type == 'customProducts'
            ? product.toJson()
            : <String, dynamic>{
                'customProductId': product.id,
                'masterProductId': 'master',
              };
        final session = MergeSession(
          conflicts: [
            MergeConflict(
              recordId: product.id,
              recordType: type,
              archiveRecord: record,
              localRecord: record,
            ),
          ],
          archiveData: UserDataExport(
            customProducts: [product],
            schemaVersion: '18',
            exportDate: '',
            appVersion: '',
            masterContentVersion: '',
            selections: [],
            schedules: [],
            overrides: [],
            dayRecords: [],
            skinLogs: [],
            mutedConflicts: [],
          ),
          photos: {},
          userRepo: _UnusedUserRepo(),
          photoRepo: _UnusedPhotoRepo(),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              pendingMergeSessionProvider.overrideWith((ref) => session),
            ],
            child: MaterialApp(
              locale: Locale(locale),
              localizationsDelegates: AppLocalizations.localizationsDelegates,
              supportedLocales: AppLocalizations.supportedLocales,
              home: const MergeConflictScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.textContaining('My named serum'), findsOneWidget);
        expect(find.textContaining(type), findsNothing);
        expect(find.textContaining('custom-secret-id'), findsNothing);
        expect(
          find.textContaining(
            locale == 'en' ? 'ID:' : '\u05de\u05d6\u05d4\u05d4:',
          ),
          findsNothing,
          reason: 'A product name must never be labelled as a record ID',
        );
        expect(
          find.textContaining(locale == 'en' ? 'Name:' : '\u05e9\u05dd:'),
          findsOneWidget,
        );
        final label = locale == 'en'
            ? {
                'customProducts': 'Custom product',
                'productMerges': 'Product merge and Undo',
                'productMatchDecisions': 'Product match answer',
              }[type]!
            : {
                'customProducts': 'מוצר אישי',
                'productMerges': 'מיזוג מוצר וביטולו',
                'productMatchDecisions': 'תשובה להתאמת מוצר',
              }[type]!;
        expect(find.textContaining(label), findsOneWidget);
      });
    }
  }
}
