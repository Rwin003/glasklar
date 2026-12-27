/// Pure date, streak, and duration formatting helpers.
abstract final class AppDateUtils {
  /// Formats a [DateTime] into an ISO-8601 calendar date key (`YYYY-MM-DD`).
  static String formatIsoDate(DateTime dateTime) {
    final year = dateTime.year.toString().padLeft(4, '0');
    final month = dateTime.month.toString().padLeft(2, '0');
    final day = dateTime.day.toString().padLeft(2, '0');
    return '$year-$month-$day';
  }

  /// Parses an ISO calendar date key (`YYYY-MM-DD`) into a local midnight [DateTime].
  static DateTime parseIsoDate(String isoDate) {
    final parts = isoDate.split('-');
    if (parts.length != 3) {
      throw FormatException('Expected YYYY-MM-DD date string, got "$isoDate".');
    }
    final year = int.parse(parts[0]);
    final month = int.parse(parts[1]);
    final day = int.parse(parts[2]);
    return DateTime(year, month, day);
  }

  /// Computes the active consecutive-day study streak ending at [today].
  ///
  /// If the user has not yet logged a session on [today], the streak remains
  /// active as long as they studied on the previous calendar day (`yesterday`).
  static int calculateStudyStreak({
    required Set<String> studyDateKeys,
    required DateTime today,
  }) {
    if (studyDateKeys.isEmpty) {
      return 0;
    }

    var cursor = DateTime(today.year, today.month, today.day);
    final todayKey = formatIsoDate(cursor);

    if (!studyDateKeys.contains(todayKey)) {
      cursor = cursor.subtract(const Duration(days: 1));
      if (!studyDateKeys.contains(formatIsoDate(cursor))) {
        return 0;
      }
    }

    var streak = 0;
    while (studyDateKeys.contains(formatIsoDate(cursor))) {
      streak++;
      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }
    return streak;
  }

  /// Formats [totalSeconds] as `MM:SS` (or `HH:MM:SS` when at least one hour).
  static String formatDurationClock(int totalSeconds) {
    final safeSeconds = totalSeconds < 0 ? 0 : totalSeconds;
    final hours = safeSeconds ~/ 3600;
    final minutes = (safeSeconds % 3600) ~/ 60;
    final seconds = safeSeconds % 60;

    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      final hh = hours.toString().padLeft(2, '0');
      return '$hh:$mm:$ss';
    }
    return '$mm:$ss';
  }

  /// Formats [totalSeconds] into a compact summary such as `1h 15m` or `25m`.
  static String formatMinutesShort(int totalSeconds) {
    final safeSeconds = totalSeconds < 0 ? 0 : totalSeconds;
    final totalMinutes = safeSeconds ~/ 60;
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    if (hours > 0 && minutes > 0) {
      return '${hours}h ${minutes}m';
    }
    if (hours > 0) {
      return '${hours}h';
    }
    return '${totalMinutes}m';
  }

  /// Returns a German time-of-day greeting for [now].
  static String germanGreeting(DateTime now) {
    final hour = now.hour;
    if (hour < 11) {
      return 'Guten Morgen';
    }
    if (hour < 18) {
      return 'Guten Tag';
    }
    return 'Guten Abend';
  }
}
