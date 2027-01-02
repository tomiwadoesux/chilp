import { leavingWord } from '../leaving';

test('a leaving word on its own, not inside a sentence', () => {
  expect(leavingWord('Stop.')).toBe('stop');
  expect(leavingWord(' that’s all ')).toBe('that\'s all');
  expect(leavingWord('Bye!')).toBe('bye');
  expect(leavingWord('stop the car')).toBeNull();
  expect(leavingWord('I am done with this')).toBeNull();
  expect(leavingWord('')).toBeNull();
});
