import test from 'node:test';
import assert from 'node:assert/strict';
import { capsuleIsDue, localDateTimeIso, localDateTimeValue } from '../src/capsule-time.mjs';

test('a capsule unlocks at the exact configured instant', () => {
  const unlockAt = '2030-04-05T12:34:00.000Z';
  const unlockMs = Date.parse(unlockAt);
  assert.equal(capsuleIsDue({ unlock_at: unlockAt }, unlockMs - 1), false);
  assert.equal(capsuleIsDue({ unlock_at: unlockAt }, unlockMs), true);
  assert.equal(capsuleIsDue({ unlock_at: unlockAt }, unlockMs + 1), true);
});

test('missing or invalid unlock timestamps remain sealed', () => {
  assert.equal(capsuleIsDue(null), false);
  assert.equal(capsuleIsDue({}), false);
  assert.equal(capsuleIsDue({ unlock_at: 'not-a-date' }), false);
});

test('local date-time input round-trips through UTC storage', () => {
  const input = '2030-04-05T12:34';
  const storedUtc = localDateTimeIso(input);
  assert.equal(storedUtc, new Date(input).toISOString());
  assert.equal(localDateTimeValue(storedUtc), input);
});

test('invalid date-time input is rejected', () => {
  assert.throws(() => localDateTimeIso(''), /valid unlock date and time/i);
  assert.throws(() => localDateTimeIso('not-a-date'), /valid unlock date and time/i);
});

test('missing display values render as an empty date-time field', () => {
  assert.equal(localDateTimeValue(null), '');
  assert.equal(localDateTimeValue('invalid'), '');
});
