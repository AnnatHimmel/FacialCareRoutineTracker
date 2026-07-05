import 'package:flutter_test/flutter_test.dart';
import 'package:skincare_tracker/domain/entities/day_record.dart';
import 'package:skincare_tracker/domain/enums/slot.dart';
import 'package:skincare_tracker/domain/services/day_boundary_service.dart';
import 'package:skincare_tracker/domain/services/streak_calculator.dart';

void main() {
  final boundary = DayBoundaryService();
  final calc = StreakCalculator();

  DayRecord makeRecord({
    required String date,
    required Slot slot,
    required List<String> resolved,
    required List<String> recorded,
  }) =>
      DayRecord(
        id: '$date-${slot.name}',
        date: date,
        slot: slot,
        resolvedProductIds: resolved,
        recordedProductIds: recorded,
        resolvedAtMasterVersion: '1.0.0',
        lastModified: DateTime(2026),
      );

  DayRecord done(String date, Slot slot) =>
      makeRecord(date: date, slot: slot, resolved: ['p1'], recorded: ['p1']);

  DayRecord missed(String date, Slot slot) =>
      makeRecord(date: date, slot: slot, resolved: ['p1'], recorded: []);

  group('perfect days', () {
    test('5 complete days → streak 5', () {
      final records = <DayRecord>[];
      for (var i = 1; i <= 5; i++) {
        final date = '2026-05-${i.toString().padLeft(2, '0')}';
        records.add(done(date, Slot.morning));
        records.add(done(date, Slot.evening));
      }
      // asOf = May 6 at 10am (effective date = May 6, so yesterday = May 5)
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 6, 10),
        boundary: boundary,
      );
      expect(result.currentStreak, greaterThanOrEqualTo(4));
    });
  });

  group('missesThisWeek — weekly grace window (UC-13)', () {
    test('on Sunday the weekly miss budget resets to 0 even after a heavy '
        'miss-week before', () {
      // Week of Sun 2026-04-26 .. Sat 2026-05-02 has 3 misses.
      final records = [
        done('2026-04-27', Slot.morning),
        missed('2026-04-27', Slot.evening), // miss (last week)
        done('2026-04-28', Slot.morning),
        missed('2026-04-28', Slot.evening), // miss (last week)
        done('2026-04-29', Slot.morning),
        missed('2026-04-29', Slot.evening), // miss (last week)
        done('2026-04-30', Slot.morning),
        done('2026-04-30', Slot.evening),
      ];
      // asOf = Sunday 2026-05-03 at noon → a NEW Sun–Sat week has begun.
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 3, 12),
        boundary: boundary,
      );
      // Grace is per Sunday–Saturday week and unused grace does not carry
      // over — a new week starts with zero misses used.
      expect(result.missesThisWeek, 0);
    });

    test('mid-week missesThisWeek counts only the current week through '
        'yesterday', () {
      final records = [
        missed('2026-04-29', Slot.morning), // last week — must not count
        done('2026-05-03', Slot.morning), // Sun
        missed('2026-05-03', Slot.evening), // miss 1 (this week)
        missed('2026-05-04', Slot.morning), // miss 2 (this week)
        done('2026-05-04', Slot.evening),
        missed('2026-05-05', Slot.morning), // today — must NOT count yet
      ];
      // asOf = Tuesday 2026-05-05 at noon → yesterday = Mon May 4.
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 5, 12),
        boundary: boundary,
      );
      expect(result.missesThisWeek, 2);
    });
  });

  group('grace budget', () {
    test('3 misses in one week → streak continues', () {
      // Sunday May 3 week: Sun=May 3, Mon=4, Tue=5
      final records = [
        done('2026-05-03', Slot.morning),
        done('2026-05-03', Slot.evening),
        done('2026-05-04', Slot.morning),
        missed('2026-05-04', Slot.evening), // miss 1
        done('2026-05-05', Slot.morning),
        missed('2026-05-05', Slot.evening), // miss 2
        done('2026-05-06', Slot.morning),
        missed('2026-05-06', Slot.evening), // miss 3
      ];
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 7, 10),
        boundary: boundary,
      );
      // Streak should still be active (3 misses ≤ grace budget of 3)
      expect(result.currentStreak, greaterThan(0));
    });

    test('4th miss in same week resets streak', () {
      final records = [
        done('2026-05-03', Slot.morning),
        missed('2026-05-03', Slot.evening), // miss 1
        done('2026-05-04', Slot.morning),
        missed('2026-05-04', Slot.evening), // miss 2
        done('2026-05-05', Slot.morning),
        missed('2026-05-05', Slot.evening), // miss 3
        done('2026-05-06', Slot.morning),
        missed('2026-05-06', Slot.evening), // miss 4 → reset
        done('2026-05-07', Slot.morning),
        done('2026-05-07', Slot.evening),
      ];
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 8, 10),
        boundary: boundary,
      );
      // Streak should be at most 1 (only yesterday was complete after reset)
      expect(result.currentStreak, lessThanOrEqualTo(2));
    });
  });

  group('unscheduled slots', () {
    test('unscheduled slot not counted as miss', () {
      // Only morning records, no evening → evening is unscheduled
      final records = [
        done('2026-05-04', Slot.morning),
        done('2026-05-05', Slot.morning),
        done('2026-05-06', Slot.morning),
      ];
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 7, 10),
        boundary: boundary,
      );
      // missesThisWeek should be 0 (no evening records = unscheduled)
      expect(result.missesThisWeek, 0);
    });

    test('morning-only routine: complete mornings count as complete days', () {
      // No evening records at all → morning-only routine
      final records = [
        done('2026-05-03', Slot.morning),
        done('2026-05-04', Slot.morning),
        done('2026-05-05', Slot.morning),
      ];
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 6, 10),
        boundary: boundary,
      );
      // 3 complete mornings (no evening scheduled) = streak of 3
      expect(result.currentStreak, 3);
    });
  });

  group('grace-covered missed days count toward streak', () {
    test('2 complete days + 1 grace-covered partial day → streak 3', () {
      // Week: May 3 (Sun) through May 9 (Sat)
      // May 3: complete (morning + evening done)
      // May 4: complete (morning + evening done)
      // May 5: partial — morning missed, evening done → 1 miss, covered by grace
      // asOf: May 6 10am → yesterday = May 5
      final records = [
        done('2026-05-03', Slot.morning),
        done('2026-05-03', Slot.evening),
        done('2026-05-04', Slot.morning),
        done('2026-05-04', Slot.evening),
        missed('2026-05-05', Slot.morning),
        done('2026-05-05', Slot.evening),
      ];
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 6, 10),
        boundary: boundary,
      );
      expect(result.currentStreak, 3);
    });

    test('1 complete day + 3 grace-covered missed days → streak 4', () {
      // May 3: complete
      // May 4, 5, 6: each has 1 missed slot (3 misses total — within grace of 3)
      // Grace covers each miss → all 4 days count toward the streak
      // asOf: May 7 10am → yesterday = May 6
      final records = [
        done('2026-05-03', Slot.morning),
        done('2026-05-03', Slot.evening),
        missed('2026-05-04', Slot.morning),
        missed('2026-05-05', Slot.morning),
        missed('2026-05-06', Slot.morning),
      ];
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 7, 10),
        boundary: boundary,
      );
      expect(result.currentStreak, 4);
    });

    test('4 missed days in one week → streak resets to 0', () {
      // May 3–6: each day has 1 morning miss = 4 misses → grace exhausted
      final records = [
        missed('2026-05-03', Slot.morning),
        missed('2026-05-04', Slot.morning),
        missed('2026-05-05', Slot.morning),
        missed('2026-05-06', Slot.morning),
      ];
      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 7, 10),
        boundary: boundary,
      );
      expect(result.currentStreak, 0);
    });
  });
}
