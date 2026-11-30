'use strict';

/** 'upcoming' before starts_at, 'closed' after ends_at, otherwise 'open'. Null bounds mean no limit. */
function windowState(a, now = new Date()) {
  if (a.starts_at && now < new Date(a.starts_at)) return 'upcoming';
  if (a.ends_at && now > new Date(a.ends_at)) return 'closed';
  return 'open';
}

/** An attempt can never run past the end of the window. */
function capDeadline(deadline, endsAt) {
  if (!endsAt) return deadline;
  const end = new Date(endsAt);
  return end < deadline ? end : deadline;
}

module.exports = { windowState, capDeadline };
