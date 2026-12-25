import { clientErrorMessage } from '../../src/utils/errors';

describe('clientErrorMessage', () => {
  it('appends the message for Strapi ValidationError', () => {
    const err = new Error('This attribute must be unique');
    err.name = 'ValidationError';
    expect(clientErrorMessage('Failed to create album', err))
      .toBe('Failed to create album: This attribute must be unique');
  });

  it('returns only the prefix for other errors', () => {
    expect(clientErrorMessage('Failed to create album', new Error('secret internals')))
      .toBe('Failed to create album');
  });

  it('returns only the prefix for non-Error values', () => {
    expect(clientErrorMessage('Failed', null)).toBe('Failed');
    expect(clientErrorMessage('Failed', 'oops')).toBe('Failed');
    expect(clientErrorMessage('Failed', { name: 'ValidationError', message: 'm' }))
      .toBe('Failed: m');
  });
});
