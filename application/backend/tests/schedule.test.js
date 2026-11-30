'use strict';

const { windowState, capDeadline } = require('../src/schedule');

const now = new Date('2026-06-01T10:00:00Z');

describe('schedule window', () => {
  it('is open when no bounds are set', () => {
    expect(windowState({}, now)).toBe('open');
  });
  it('is upcoming before the start and closed after the end', () => {
    expect(windowState({ starts_at: '2026-06-01T11:00:00Z' }, now)).toBe('upcoming');
    expect(windowState({ ends_at: '2026-06-01T09:00:00Z' }, now)).toBe('closed');
    expect(windowState({ starts_at: '2026-06-01T09:00:00Z', ends_at: '2026-06-01T11:00:00Z' }, now)).toBe('open');
  });
  it('caps the deadline at the end of the window only when it is earlier', () => {
    const deadline = new Date('2026-06-01T10:30:00Z');
    expect(capDeadline(deadline, '2026-06-01T10:10:00Z').toISOString()).toBe('2026-06-01T10:10:00.000Z');
    expect(capDeadline(deadline, '2026-06-01T12:00:00Z')).toBe(deadline);
    expect(capDeadline(deadline, null)).toBe(deadline);
  });
});
