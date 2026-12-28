import { BadRequestException } from '@nestjs/common';
import {
  ageFromBirthday,
  birthdayToInput,
  countryName,
  isOnlineAt,
  normalizeCountry,
  normalizeGender,
  normalizeIntent,
  normalizeStatus,
  normalizeVisibility,
  parseBirthday,
  validateGalleryMedia,
  validateImageUrl,
} from '../src/profile/profile.utils';
import { CONTINENTS, COUNTRIES } from '../src/profile/profile.constants';

const TINY_PNG =
  'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
const TINY_MP4 = 'data:video/mp4;base64,AAAAIGZ0eXBpc29tAAACAGlzb21pc28yYXZjMW1wNDE=';

describe('Relationship option normalisation', () => {
  it('accepts every canonical status and is case-insensitive', () => {
    for (const status of ['Single', 'Dating', 'In a Relationship', 'Engaged', 'Married', 'Prefer Not to Say']) {
      expect(normalizeStatus(status)).toBe(status);
      expect(normalizeStatus(status.toUpperCase())).toBe(status);
    }
  });

  it('maps legacy status values onto the canonical list', () => {
    expect(normalizeStatus('In a relationship')).toBe('In a Relationship');
    expect(normalizeStatus('Prefer not to say')).toBe('Prefer Not to Say');
    expect(normalizeStatus('Divorced')).toBe('Single');
    expect(normalizeStatus('Complicated')).toBeNull();
    expect(normalizeStatus(null)).toBeNull();
  });

  it('accepts every canonical intention and maps legacy values', () => {
    const intents = [
      'Looking for Love',
      'Looking for Friendship',
      'Looking for a Serious Relationship',
      'Looking for Marriage',
      'Not Looking for a Relationship',
    ];
    for (const intent of intents) expect(normalizeIntent(intent)).toBe(intent);
    expect(normalizeIntent('Long-term relationship')).toBe('Looking for a Serious Relationship');
    expect(normalizeIntent('Long-term partner')).toBe('Looking for a Serious Relationship');
    expect(normalizeIntent('New friends')).toBe('Looking for Friendship');
    expect(normalizeIntent('Short-term, open to long')).toBe('Looking for Love');
    expect(normalizeIntent('Still figuring it out')).toBe('Not Looking for a Relationship');
    expect(normalizeIntent('Friends with benefits')).toBeNull();
  });

  it('normalises gender values', () => {
    expect(normalizeGender('Woman')).toBe('Woman');
    expect(normalizeGender('female')).toBe('Woman');
    expect(normalizeGender('MAN')).toBe('Man');
    expect(normalizeGender('nonbinary')).toBe('Non-binary');
    expect(normalizeGender('robot')).toBeNull();
  });

  it('normalises country codes and full names', () => {
    expect(normalizeCountry('NG')).toBe('NG');
    expect(normalizeCountry('nigeria')).toBe('NG');
    expect(normalizeCountry('United States')).toBe('US');
    expect(normalizeCountry('United Kingdom')).toBe('GB');
    expect(normalizeCountry('Atlantis')).toBeNull();
    expect(countryName('NG')).toBe('Nigeria');
    expect(countryName('XX')).toBe('XX');
    expect(countryName(null)).toBeNull();
  });

  it('lists every country worldwide grouped across all six continents', () => {
    expect(COUNTRIES).toHaveLength(195);
    expect(new Set(COUNTRIES.map((c) => c.code)).size).toBe(195);
    expect(new Set(COUNTRIES.map((c) => c.name)).size).toBe(195);
    const byContinent = COUNTRIES.reduce<Record<string, number>>((acc, country) => {
      acc[country.continent] = (acc[country.continent] ?? 0) + 1;
      return acc;
    }, {});
    expect(Object.keys(byContinent).sort()).toEqual([...CONTINENTS].sort());
    expect(byContinent).toEqual({
      Africa: 54,
      Asia: 48,
      Europe: 44,
      'North America': 23,
      'South America': 12,
      Oceania: 14,
    });
    // Countries beyond the original launch list now work in profiles too.
    expect(normalizeCountry('Japan')).toBe('JP');
    expect(normalizeCountry('br')).toBe('BR');
    expect(normalizeCountry('fiji')).toBe('FJ');
    expect(countryName('JP')).toBe('Japan');
    expect(COUNTRIES.find((c) => c.code === 'VA')?.continent).toBe('Europe');
    expect(COUNTRIES.find((c) => c.code === 'PS')?.continent).toBe('Asia');
    expect(COUNTRIES.find((c) => c.code === 'BR')?.continent).toBe('South America');
    expect(COUNTRIES.find((c) => c.code === 'FJ')?.continent).toBe('Oceania');
  });

  it('normalises gallery privacy values', () => {
    expect(normalizeVisibility('public')).toBe('PUBLIC');
    expect(normalizeVisibility('FOLLOWERS')).toBe('FOLLOWERS');
    expect(normalizeVisibility('private')).toBe('PRIVATE');
    expect(normalizeVisibility('friends')).toBeNull();
  });
});

describe('Birthday & age', () => {
  it('derives age before and after the birthday', () => {
    const birthday = new Date(Date.UTC(1999, 3, 12)); // 12 Apr 1999
    expect(ageFromBirthday(birthday, new Date(Date.UTC(2026, 3, 11)))).toBe(26);
    expect(ageFromBirthday(birthday, new Date(Date.UTC(2026, 3, 12)))).toBe(27);
    expect(ageFromBirthday(birthday, new Date(Date.UTC(2026, 11, 21)))).toBe(27);
  });

  it('parses YYYY-MM-DD and ISO dates, rejecting impossible dates', () => {
    expect(birthdayToInput(parseBirthday('1999-04-12')!)).toBe('1999-04-12');
    expect(birthdayToInput(parseBirthday('1999-04-12T00:00:00.000Z')!)).toBe('1999-04-12');
    expect(parseBirthday('2001-02-30')).toBeNull();
    expect(parseBirthday('2001-13-01')).toBeNull();
    expect(parseBirthday('12/04/1999')).toBeNull();
    expect(parseBirthday('')).toBeNull();
    expect(parseBirthday(null)).toBeNull();
  });

  it('round-trips leap days', () => {
    expect(birthdayToInput(parseBirthday('2000-02-29')!)).toBe('2000-02-29');
    expect(parseBirthday('2001-02-29')).toBeNull();
  });
});

describe('Presence', () => {
  const now = new Date('2026-12-21T12:00:00.000Z');
  it('treats activity within the window as online', () => {
    expect(isOnlineAt(new Date('2026-12-21T11:56:00.000Z'), 5 * 60_000, now)).toBe(true);
    expect(isOnlineAt(new Date('2026-12-21T11:54:59.000Z'), 5 * 60_000, now)).toBe(false);
    expect(isOnlineAt(null, 5 * 60_000, now)).toBe(false);
  });
});

describe('Media validation', () => {
  it('accepts a valid photo data URL and keeps https URLs', () => {
    expect(validateImageUrl(TINY_PNG, 'Profile picture')).toBe(TINY_PNG);
    expect(validateImageUrl('  ' + TINY_PNG + '  ', 'Profile picture')).toBe(TINY_PNG);
    expect(validateImageUrl('https://cdn.example.com/a.jpg', 'Profile picture')).toBe(
      'https://cdn.example.com/a.jpg',
    );
  });

  it('rejects non-image, malformed or oversized avatars', () => {
    expect(() => validateImageUrl('data:text/html;base64,AAAA', 'Profile picture')).toThrow(BadRequestException);
    expect(() => validateImageUrl('javascript:alert(1)', 'Profile picture')).toThrow(BadRequestException);
    const oversized = 'data:image/png;base64,' + 'A'.repeat(7 * 1024 * 1024);
    expect(() => validateImageUrl(oversized, 'Profile picture')).toThrow(BadRequestException);
    expect(() => validateImageUrl(TINY_PNG, 'Profile picture', 10)).toThrow(BadRequestException);
  });

  it('validates gallery photos and videos', () => {
    expect(validateGalleryMedia(TINY_PNG, 'PHOTO')).toBeGreaterThan(0);
    expect(validateGalleryMedia(TINY_MP4, 'VIDEO')).toBeGreaterThan(0);
    expect(() => validateGalleryMedia(TINY_MP4, 'PHOTO')).toThrow(BadRequestException);
    expect(() => validateGalleryMedia(TINY_PNG, 'VIDEO')).toThrow(BadRequestException);
    expect(() => validateGalleryMedia('', 'PHOTO')).toThrow(BadRequestException);
    expect(() => validateGalleryMedia(null, 'VIDEO')).toThrow(BadRequestException);
    const bigVideo = 'data:video/mp4;base64,' + 'A'.repeat(17 * 1024 * 1024);
    expect(() => validateGalleryMedia(bigVideo, 'VIDEO')).toThrow(BadRequestException);
  });

  it('uses decoded bytes (not base64 length) for size limits', () => {
    // 6 MB of base64 text decodes to ~4.5 MB, which is inside the 5 MB limit.
    const under = 'data:image/png;base64,' + 'A'.repeat(6 * 1024 * 1024);
    expect(() => validateImageUrl(under, 'Profile picture')).not.toThrow();
  });
});
