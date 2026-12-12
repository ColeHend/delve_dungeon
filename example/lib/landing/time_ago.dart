/// How long ago a saved dungeon was edited, as the landing's cards show it
/// (Landing.dc.html, Phone-Landing.dc.html: "Edited 2 h ago", "Edited
/// yesterday", "Edited 3 days ago", "Edited Dec 2").
///
/// [now] is passed in (the library's clock), so tests get fixed text.
///
/// * under a minute (or in the future, a clock that moved back): "just now";
/// * under an hour: "5 min ago";
/// * earlier the same day: "2 h ago";
/// * the calendar day before: "yesterday";
/// * up to 6 days back: "3 days ago";
/// * older: "Dec 2" in the same year, else "Dec 2, 2025".
String timeAgo(DateTime then, DateTime now) => _describe(then, now, false);

/// [timeAgo] as a screen reader should say it: words instead of
/// abbreviations ("2 hours ago", "5 minutes ago", "December 2").
String timeAgoSpoken(DateTime then, DateTime now) => _describe(then, now, true);

const _monthsShort = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const _monthsLong = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

String _describe(DateTime then, DateTime now, bool spoken) {
  final t = then.toLocal();
  final n = now.toLocal();
  final diff = n.difference(t);
  if (diff < const Duration(minutes: 1)) return 'just now';
  if (diff < const Duration(hours: 1)) {
    final m = diff.inMinutes;
    return spoken ? '$m ${m == 1 ? 'minute' : 'minutes'} ago' : '$m min ago';
  }
  // Whole calendar days between the two dates (DST-proof: UTC dates).
  final days = DateTime.utc(n.year, n.month, n.day)
      .difference(DateTime.utc(t.year, t.month, t.day))
      .inDays;
  if (days <= 0) {
    final h = diff.inHours;
    return spoken ? '$h ${h == 1 ? 'hour' : 'hours'} ago' : '$h h ago';
  }
  if (days == 1) return 'yesterday';
  if (days < 7) return '$days days ago';
  final month = (spoken ? _monthsLong : _monthsShort)[t.month - 1];
  return t.year == n.year ? '$month ${t.day}' : '$month ${t.day}, ${t.year}';
}
