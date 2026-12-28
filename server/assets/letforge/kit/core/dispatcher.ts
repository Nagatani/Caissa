import type { SoundId } from './engine';

/**
 * 同じタスクの中で要求された音のうち、もっとも強い 1 つだけを鳴らす。
 * 「押した」「閉じた」「削除した」が同時に起きても、音が濁らない。
 */
export function createDispatcher(play: (sound: SoundId) => void) {
  let pending: { sound: SoundId; priority: number } | null = null;
  return (sound: SoundId, priority: number): void => {
    if (!pending) {
      setTimeout(() => {
        const { sound: chosen } = pending!;
        pending = null;
        play(chosen);
      });
    } else if (priority < pending.priority) {
      return;
    }
    pending = { sound, priority };
  };
}
