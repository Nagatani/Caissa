const HEADER_BYTES = 44;
const BYTES_PER_SAMPLE = 2;

/**
 * 16 bit PCM の WAV を作る。
 * 0 dBFS を超える波形は、クリップで歪ませずに全体の音量を下げて収める。
 */
export function encodeWav(channels: readonly Float32Array[], sampleRate: number): ArrayBuffer {
  const [first] = channels;
  if (!first) throw new RangeError('encodeWav: チャンネルが 1 つ以上必要です');
  if (channels.some((c) => c.length !== first.length)) {
    throw new RangeError('encodeWav: 全チャンネルの長さを揃えてください');
  }
  if (!Number.isInteger(sampleRate) || sampleRate <= 0) {
    throw new RangeError('encodeWav: sampleRate は正の整数にしてください');
  }

  const blockAlign = channels.length * BYTES_PER_SAMPLE;
  const dataBytes = first.length * blockAlign;
  const buffer = new ArrayBuffer(HEADER_BYTES + dataBytes);
  const view = new DataView(buffer);
  const ascii = (offset: number, text: string) => {
    for (let i = 0; i < text.length; i++) view.setUint8(offset + i, text.charCodeAt(i));
  };

  ascii(0, 'RIFF');
  view.setUint32(4, HEADER_BYTES - 8 + dataBytes, true);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  view.setUint32(16, 16, true); // fmt チャンクのサイズ
  view.setUint16(20, 1, true); // リニア PCM
  view.setUint16(22, channels.length, true);
  view.setUint32(24, sampleRate, true);
  view.setUint32(28, sampleRate * blockAlign, true);
  view.setUint16(32, blockAlign, true);
  view.setUint16(34, BYTES_PER_SAMPLE * 8, true);
  ascii(36, 'data');
  view.setUint32(40, dataBytes, true);

  let peak = 1;
  for (const channel of channels) for (const sample of channel) peak = Math.max(peak, Math.abs(sample));

  let offset = HEADER_BYTES;
  for (let i = 0; i < first.length; i++) {
    for (const channel of channels) {
      view.setInt16(offset, Math.round((channel[i]! / peak) * 0x7fff), true);
      offset += BYTES_PER_SAMPLE;
    }
  }
  return buffer;
}
