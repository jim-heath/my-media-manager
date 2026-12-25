import { parseCsv } from '../../src/api/album/validation';

describe('parseCsv', () => {
  it('parses simple rows and trims unquoted fields', () => {
    expect(parseCsv('upc,artist,title\n123, The Beatles ,Abbey Road\n')).toEqual([
      ['upc', 'artist', 'title'],
      ['123', 'The Beatles', 'Abbey Road'],
    ]);
  });

  it('keeps commas inside quoted fields', () => {
    expect(parseCsv('upc,artist,title\n123,"Simon, Garfunkel",Bookends')).toEqual([
      ['upc', 'artist', 'title'],
      ['123', 'Simon, Garfunkel', 'Bookends'],
    ]);
  });

  it('unescapes doubled quotes inside quoted fields', () => {
    expect(parseCsv('artist,title\n"He said ""hi""",Greetings')).toEqual([
      ['artist', 'title'],
      ['He said "hi"', 'Greetings'],
    ]);
  });

  it('supports newlines inside quoted fields', () => {
    expect(parseCsv('artist,title\n"Line1\nLine2",Song\nNext,Row')).toEqual([
      ['artist', 'title'],
      ['Line1\nLine2', 'Song'],
      ['Next', 'Row'],
    ]);
  });

  it('handles CRLF line endings', () => {
    expect(parseCsv('a,b\r\n1,2\r\n3,4\r\n')).toEqual([
      ['a', 'b'],
      ['1', '2'],
      ['3', '4'],
    ]);
  });

  it('strips a leading UTF-8 BOM', () => {
    expect(parseCsv('﻿a,b\n1,2')).toEqual([
      ['a', 'b'],
      ['1', '2'],
    ]);
  });

  it('skips blank lines', () => {
    expect(parseCsv('a,b\n\n   \n1,2\n')).toEqual([
      ['a', 'b'],
      ['1', '2'],
    ]);
  });

  it('does not require a trailing newline on the last record', () => {
    expect(parseCsv('a,b\n1,2')).toEqual([
      ['a', 'b'],
      ['1', '2'],
    ]);
  });

  it('preserves interior spaces in quoted fields', () => {
    expect(parseCsv('artist,title\n"  spaced  ",t')).toEqual([
      ['artist', 'title'],
      ['  spaced  ', 't'],
    ]);
  });
});
