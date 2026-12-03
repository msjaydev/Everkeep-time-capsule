export function localDateTimeValue(value) {
  if (!value) return '';
  const date = new Date(value);
  if (!Number.isFinite(date.getTime())) return '';
  const pad = n => String(n).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}T${pad(date.getHours())}:${pad(date.getMinutes())}`;
}

export function localDateTimeIso(value) {
  const date = new Date(value);
  if (!value || !Number.isFinite(date.getTime())) {
    throw new Error('Choose a valid unlock date and time.');
  }
  return date.toISOString();
}

export function capsuleIsDue(capsule, now = Date.now()) {
  if (!capsule?.unlock_at) return false;
  const unlockTime = Date.parse(capsule.unlock_at);
  return Number.isFinite(unlockTime) && unlockTime <= now;
}
