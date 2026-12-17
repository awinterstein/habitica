import moment from 'moment';
import nconf from 'nconf';

// Returns the date before which completed todos are deleted by cron.
//
// Can be configured with COMPLETED_TODOS_RETENTION_DAYS: a positive number of days for all
// users, or 0 / "never" to keep completed todos forever (the epoch is returned as cutoff, which
// matches no todo). If unset or invalid, the default applies: 30 days for free users and
// 90 days for subscribers.
export default function completedTodosCutoff (user, now) {
  const setting = String(nconf.get('COMPLETED_TODOS_RETENTION_DAYS') ?? '').trim().toLowerCase();
  let days = user.isSubscribed() ? 90 : 30;

  if (setting === 'never') {
    days = 0;
  } else if (/^\d+$/.test(setting)) {
    days = Number(setting);
  }

  return days === 0 ? new Date(0) : moment(now).subtract(days, 'days').toDate();
}
