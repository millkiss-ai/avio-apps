import { computeRank, rankTier } from '../src/discovery/rank';

describe('Discovery rank', () => {
  it('gives a bare profile the base score of 20 and Newcomer tier', () => {
    const rank = computeRank({});
    expect(rank).toBe(20);
    expect(rankTier(rank)).toBe('Newcomer');
  });

  it('reaches 100 for a complete, verified profile', () => {
    const rank = computeRank({
      isVerified: true,
      avatarUrl: 'data:image/png;base64,abc',
      biography: 'A long enough biography that comfortably passes forty characters.',
      interests: ['Music', 'Travel', 'Coffee', 'Fitness', 'Food', 'Movies'],
      age: 28,
      location: 'Lagos',
      relationshipIntent: 'Long-term partner',
    });
    expect(rank).toBe(100);
    expect(rankTier(rank)).toBe('Diamond');
  });

  it('caps interest credit at five interests', () => {
    const five = computeRank({ interests: ['a', 'b', 'c', 'd', 'e'] });
    const nine = computeRank({ interests: ['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i'] });
    expect(five).toBe(45);
    expect(nine).toBe(five);
  });

  it('does not reward short biographies', () => {
    expect(computeRank({ biography: 'Hi there' })).toBe(computeRank({ biography: '' }));
  });

  it('maps rank boundaries to tiers', () => {
    expect(rankTier(0)).toBe('Newcomer');
    expect(rankTier(39)).toBe('Newcomer');
    expect(rankTier(40)).toBe('Bronze');
    expect(rankTier(60)).toBe('Silver');
    expect(rankTier(75)).toBe('Gold');
    expect(rankTier(85)).toBe('Platinum');
    expect(rankTier(95)).toBe('Diamond');
  });
});
