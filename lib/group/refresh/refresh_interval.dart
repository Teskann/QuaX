const defaultRefreshMinutes = 1;

/// Stored when the user picks Never.
const neverRefreshMinutes = 0;

/// The intervals offered in the settings. None is under a minute: X suspends accounts that search more often.
const refreshIntervalMinutes = [1, 2, 5, 10, 15];

/// The interval stored as [minutes] in the settings, null when the feeds should not refresh by themselves.
Duration? refreshIntervalOf(int minutes) => minutes <= neverRefreshMinutes ? null : Duration(minutes: minutes);
