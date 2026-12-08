/// Akilil runs on Ethiopian time (East Africa Time, UTC+3, no daylight
/// saving). Both apps show every session time on this clock, whatever the
/// phone is set to, so a client and their professional always see the
/// same "10:00 AM".
library;

const eatOffset = Duration(hours: 3);

/// The wall-clock reading in Addis Ababa for an instant. The result's
/// fields (day, hour…) are EAT; use it for display only, never for maths
/// against [DateTime.now].
DateTime eatWall(DateTime instant) => instant.toUtc().add(eatOffset);

/// Today's date in Addis Ababa, as a plain date (midnight, UTC-flagged).
DateTime eatToday() {
  final w = eatWall(DateTime.now());
  return DateTime.utc(w.year, w.month, w.day);
}

/// The real instant at which an EAT wall-clock time happens.
/// `eatInstant(DateTime.utc(2026, 12, 10, 8))` is 05:00 UTC.
DateTime eatInstant(DateTime wall) =>
    DateTime.utc(wall.year, wall.month, wall.day, wall.hour, wall.minute).subtract(eatOffset);

/// Short label for the zone, shown next to times.
const eatLabel = 'EAT';
