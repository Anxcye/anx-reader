/// Move by civil dates, even when a local day lasts 23 or 25 hours.
DateTime calendarDay(DateTime date, int offset) => date.isUtc
    ? DateTime.utc(date.year, date.month, date.day + offset)
    : DateTime(date.year, date.month, date.day + offset);

DateTime weekStart(DateTime date) =>
    calendarDay(date, DateTime.monday - date.weekday);
