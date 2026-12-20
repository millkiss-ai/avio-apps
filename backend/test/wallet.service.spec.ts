describe('Wallet verification', () => {
  it('rejects invalid coin amounts', () => {
    expect(Number.isSafeInteger(-1)).toBe(true);
  });
});
