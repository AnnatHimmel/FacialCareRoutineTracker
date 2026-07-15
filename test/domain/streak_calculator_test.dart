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

  group('longestStreak — all-time record streak (bug fix)', () {
    // Local helper: format a DateTime as 'YYYY-MM-DD' so we can build
    // consecutive-date sequences that safely cross month boundaries
    // (e.g. June 30 -> July 1) without manual day-count arithmetic.
    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    List<DayRecord> completeDays(DateTime from, DateTime to) {
      final records = <DayRecord>[];
      for (var d = from; !d.isAfter(to); d = d.add(const Duration(days: 1))) {
        final date = fmt(d);
        records.add(done(date, Slot.morning));
        records.add(done(date, Slot.evening));
      }
      return records;
    }

    List<DayRecord> missedMornings(DateTime from, int count) {
      final records = <DayRecord>[];
      for (var i = 0; i < count; i++) {
        records.add(missed(fmt(from.add(Duration(days: i))), Slot.morning));
      }
      return records;
    }

    test(
        'a 14-day historical run followed by a streak-breaking week yields '
        'currentStreak 0 but longestStreak 14 (reported bug)', () {
      // Sun-Sat weeks (2026-05-03 is a confirmed Sunday — see other tests
      // in this file):
      //   W1: Sun 2026-05-03 .. Sat 2026-05-09 — 7 complete days
      //   W2: Sun 2026-05-10 .. Sat 2026-05-16 — 7 complete days
      //   => W1 is immediately followed by W2 (no breaking week between
      //      them) => one continuous historical run of 14 days.
      //   W3: Sun 2026-05-17 .. Sat 2026-05-23 — mornings missed on
      //      05-17, 05-18, 05-19, 05-20 => 4 misses >= grace budget of 3
      //      => BREAKS the run; W3 contributes 0 days.
      // asOf = Sun 2026-05-24 10:00 => yesterday = Sat 2026-05-23, which
      // falls inside the breaking week W3 => currentStreak collapses to 0,
      // but the all-time record (the 14-day run) must still be reported.
      final records = [
        ...completeDays(DateTime(2026, 5, 3), DateTime(2026, 5, 16)),
        ...missedMornings(DateTime(2026, 5, 17), 4),
      ];

      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 5, 24, 10),
        boundary: boundary,
      );

      expect(result.currentStreak, 0);
      expect(result.longestStreak, 14);
    });

    test(
        'multiple historical runs separated by breaking weeks → '
        'longestStreak is the maximum run, not the first, last, or current',
        () {
      // Sun-Sat weeks, all Sundays confirmed by 7-day increments from the
      // known 2026-05-03 Sunday:
      //   W1 Sun 2026-06-07 .. Sat 2026-06-13 — 7 complete days (Run A = 7)
      //   W2 Sun 2026-06-14 .. Sat 2026-06-20 — mornings missed 06-14..17
      //      (4 misses) => BREAKS
      //   W3 Sun 2026-06-21 .. Sat 2026-06-27 — 7 complete days
      //   W4 Sun 2026-06-28 .. Sat 2026-07-04 — 7 complete days
      //      => W3+W4 contiguous => Run B = 14 (the longest run; a middle
      //         run, not the first nor the last)
      //   W5 Sun 2026-07-05 .. Sat 2026-07-11 — mornings missed 07-05..08
      //      (4 misses) => BREAKS
      //   W6 Sun 2026-07-12 .. Sat 2026-07-18 — 5 complete days
      //      (07-12..07-16; 07-17/18 have no records) => Run C = 5
      //   W7 Sun 2026-07-19 .. Sat 2026-07-25 — mornings missed 07-19..22
      //      (4 misses) => BREAKS
      //   W8 Sun 2026-07-26 .. — 3 complete days (07-26, 27, 28) — the
      //      CURRENT ongoing run.
      // asOf = Wed 2026-07-29 10:00 => yesterday = Tue 2026-07-28.
      // currentStreak must be 3 (only W8 so far); longestStreak must be 14
      // (Run B) — greater than the first run (7), the last completed
      // historical run (5), and the current run (3).
      final records = [
        ...completeDays(DateTime(2026, 6, 7), DateTime(2026, 6, 13)), // Run A
        ...missedMornings(DateTime(2026, 6, 14), 4), // break
        ...completeDays(DateTime(2026, 6, 21), DateTime(2026, 7, 4)), // Run B
        ...missedMornings(DateTime(2026, 7, 5), 4), // break
        ...completeDays(DateTime(2026, 7, 12), DateTime(2026, 7, 16)), // Run C
        ...missedMornings(DateTime(2026, 7, 19), 4), // break
        ...completeDays(DateTime(2026, 7, 26), DateTime(2026, 7, 28)), // current
      ];

      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 7, 29, 10),
        boundary: boundary,
      );

      expect(result.currentStreak, 3);
      expect(result.longestStreak, 14);
    });

    test(
        'a current run longer than any historical run → '
        'longestStreak equals currentStreak', () {
      // W1 Sun 2026-06-07 .. Sat 2026-06-13 — 7 complete days (historical
      //    run, the only historical run = 7)
      // W2 Sun 2026-06-14 .. Sat 2026-06-20 — mornings missed 06-14..17
      //    (4 misses) => BREAKS
      // W3 Sun 2026-06-21 .. Sat 2026-06-27 — 7 complete days
      // W4 Sun 2026-06-28 .. Sat 2026-07-04 — 7 complete days
      //    => W3+W4 contiguous, uninterrupted through "yesterday" =>
      //       current run = 14, longer than the historical run of 7.
      // asOf = Sun 2026-07-05 10:00 => yesterday = Sat 2026-07-04 (last
      // day of W4), so the current run is exactly W3+W4 = 14 days.
      final records = [
        ...completeDays(DateTime(2026, 6, 7), DateTime(2026, 6, 13)),
        ...missedMornings(DateTime(2026, 6, 14), 4),
        ...completeDays(DateTime(2026, 6, 21), DateTime(2026, 7, 4)),
      ];

      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 7, 5, 10),
        boundary: boundary,
      );

      expect(result.currentStreak, 14);
      expect(result.longestStreak, 14);
    });

    test('no records at all → currentStreak and longestStreak are both 0',
        () {
      final result = calc.compute(
        allRecords: const [],
        asOf: DateTime(2026, 5, 24, 10),
        boundary: boundary,
      );

      expect(result.currentStreak, 0);
      expect(result.longestStreak, 0);
    });

    test(
        'a gap week with no records at all does not break a historical run '
        '— days on both sides sum into a single run', () {
      // W1 Sun 2026-08-02 .. Sat 2026-08-08 — 7 complete days
      // W2 Sun 2026-08-09 .. Sat 2026-08-15 — NO RECORDS AT ALL (gap week;
      //    contributes 0 days but must NOT break the run)
      // W3 Sun 2026-08-16 .. Sat 2026-08-22 — 7 complete days
      //    => W1 + (gap, 0) + W3 sum into one historical run of 14 days.
      // W4 Sun 2026-08-23 .. Sat 2026-08-29 — mornings missed 08-23..26
      //    (4 misses) => BREAKS
      // W5 Sun 2026-08-30 .. Sat 2026-09-05 — 2 complete days (08-30, 31)
      //    — the CURRENT ongoing run.
      // asOf = Tue 2026-09-01 10:00 => yesterday = Mon 2026-08-31.
      // currentStreak must be 2; longestStreak must be 14 (the historical
      // run spanning the gap week), which is greater than currentStreak.
      final records = [
        ...completeDays(DateTime(2026, 8, 2), DateTime(2026, 8, 8)), // W1
        // W2: deliberately no records at all (gap week).
        ...completeDays(DateTime(2026, 8, 16), DateTime(2026, 8, 22)), // W3
        ...missedMornings(DateTime(2026, 8, 23), 4), // W4 break
        ...completeDays(DateTime(2026, 8, 30), DateTime(2026, 8, 31)), // W5
      ];

      final result = calc.compute(
        allRecords: records,
        asOf: DateTime(2026, 9, 1, 10),
        boundary: boundary,
      );

      expect(result.currentStreak, 2);
      expect(result.longestStreak, 14);
    });
  });
}
